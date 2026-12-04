{ config, lib, pkgs, ... }:

let
  mod = "Mod4";
  primary = "LG Electronics LG HDR 4K 110NTCZD8779";
  secondary = "Acer Technologies KA272 E 84120E1083W01";
  fonts = {
    names = [ "JetBrainsMono Nerd Font" ];
    size = 10.0;
  };

  # The compositor and screen locker come from the host OS. In particular,
  # swaylock needs the host's PAM configuration to authenticate correctly.
  hostPath = lib.concatStringsSep ":" [
    "${config.home.profileDirectory}/bin"
    "/run/current-system/sw/bin"
    "/usr/local/bin"
    "/usr/bin"
    "/bin"
  ];
  lockScreen = pkgs.writeShellScript "sway-lock-screen" ''
    export PATH=${lib.escapeShellArg hostPath}
    exec swaylock -f -c 000000
  '';
  swaymsg = "${pkgs.sway}/bin/swaymsg";
  screenOn = "${swaymsg} 'output * power on'";
  screenOff = "${swaymsg} 'output * power off'";

  volume = pkgs.writeShellApplication {
    name = "sway-volume";
    runtimeInputs = [ pkgs.pulseaudio pkgs.libnotify ];
    text = ''
      export LC_ALL=C
      sink=@DEFAULT_SINK@
      current_volume() {
        local reading
        reading=$(pactl get-sink-volume "$sink")
        reading="''${reading%%%*}"
        printf '%s\n' "''${reading##* }"
      }

      case "''${1:-show}" in
        up|down)
          level=$(current_volume)
          if [[ "$1" == up ]]; then
            level=$((level + 5))
          else
            level=$((level - 5))
          fi
          if ((level > 100)); then level=100; fi
          if ((level < 0)); then level=0; fi
          pactl set-sink-volume "$sink" "$level%"
          ;;
        mute) pactl set-sink-mute "$sink" toggle ;;
        mic) pactl set-source-mute @DEFAULT_SOURCE@ toggle; exit 0 ;;
        show) ;;
        *) printf 'Usage: sway-volume {up|down|mute|mic|show}\n' >&2; exit 2 ;;
      esac

      level=$(current_volume)
      message="Volume: $level%"
      if [[ $(pactl get-sink-mute "$sink") == *yes ]]; then
        level=0
        message="Volume: muted"
      fi
      notify-send --app-name sway --expire-time 800 --transient \
        --hint string:x-canonical-private-synchronous:volume \
        --hint "int:value:$level" "$message"
    '';
  };

  brightness = pkgs.writeShellApplication {
    name = "sway-brightness";
    runtimeInputs = [ pkgs.brightnessctl pkgs.libnotify ];
    text = ''
      case "''${1:-}" in
        up) brightnessctl -q set +5% ;;
        down) brightnessctl -q set 5%- ;;
        *) printf 'Usage: sway-brightness {up|down}\n' >&2; exit 2 ;;
      esac
      value=$(brightnessctl --percentage get)
      notify-send --expire-time 800 --transient \
        --hint string:x-canonical-private-synchronous:brightness \
        --hint "int:value:$value" "Brightness: $value%"
    '';
  };

  status = pkgs.writeShellApplication {
    name = "sway-status";
    runtimeInputs = [ pkgs.coreutils pkgs.pamixer ];
    text = ''
      while true; do
        battery=""
        if [[ -r /sys/class/power_supply/macsmc-battery/capacity ]]; then
          battery="$(cat /sys/class/power_supply/macsmc-battery/capacity)% 🔋 "
        fi
        volume=$(pamixer --get-volume-human || printf '?')
        printf '%s 🔊 %s%s\n' "$volume" "$battery" "$(date '+%a %F %H:%M')"
        sleep 1
      done
    '';
  };

  screenshot = pkgs.writeShellApplication {
    name = "sway-copy-screenshot";
    runtimeInputs = [ pkgs.slurp pkgs.grim pkgs.wl-clipboard ];
    text = ''
      # Cancelling the selection must not take a screenshot of the whole output.
      region=$(slurp) || exit 0
      grim -g "$region" - | wl-copy
    '';
  };

  # Give tray applications the same opportunity to find a tray as on Fedora.
  # A missing tray must not prevent other desktop applications from starting.
  autostart = pkgs.writeShellApplication {
    name = "sway-desktop-autostart";
    runtimeInputs = [ pkgs.glib pkgs.coreutils pkgs.systemd ];
    text = ''
      for ((attempt = 0; attempt < 50; attempt++)); do
        if reply=$(gdbus call --session \
          --dest org.kde.StatusNotifierWatcher \
          --object-path /StatusNotifierWatcher \
          --method org.freedesktop.DBus.Properties.Get \
          org.kde.StatusNotifierWatcher IsStatusNotifierHostRegistered 2>/dev/null) \
          && [[ "$reply" == *true* ]]; then
          break
        fi
        sleep 0.5
      done
      systemctl --user start sway-desktop-apps.target
    '';
  };

  # These are Linux services, deliberately tied to the lifetime of Sway.
  sessionUnit = {
    After = [ "sway-session.target" ];
    PartOf = [ "sway-session.target" ];
    ConditionEnvironment = "WAYLAND_DISPLAY";
  };
in
{
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    home.packages = [
      pkgs.pamixer
      pkgs.playerctl
      pkgs.brightnessctl
      pkgs.grim
      pkgs.slurp
      pkgs.wl-clipboard
      pkgs.sway-contrib.grimshot
    ];

    home.sessionVariables._JAVA_AWT_WM_NONREPARENTING = "1";

    wayland.windowManager.sway = {
      enable = true;
      # Fedora installs Sway now; the NixOS system module can install it later.
      package = null;
      checkConfig = false;

      systemd = {
        enable = true;
        dbusImplementation = "dbus";
        # Use explicit values even when Sway was started from a TTY.
        variables = [
          "DISPLAY"
          "WAYLAND_DISPLAY"
          "SWAYSOCK"
          "XDG_CURRENT_DESKTOP=sway"
          "XDG_SESSION_DESKTOP=sway"
          "XDG_SESSION_TYPE=wayland"
          "XDG_SESSION_ID"
          "XCURSOR_THEME"
          "XCURSOR_SIZE"
        ];
        # The service below starts XDG autostart after waiting for the tray.
        xdgAutostart = false;
        extraCommands = [
          "systemctl --user reset-failed"
          "systemctl --user start sway-session.target"
          "${swaymsg} -mt subscribe '[]' || true"
          "systemctl --user stop sway-session.target"
          "systemctl --user unset-environment DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE"
        ];
      };

      config = {
        modifier = mod;
        terminal = "ghostty";
        menu = "rofi -terminal ghostty -show combi -combi-modes drun";
        inherit fonts;

        input."*".natural_scroll = "enabled";
        output = {
          "*" = {
            adaptive_sync = "on";
            bg = "${config.home.homeDirectory}/Pictures/wallpapers/halo/6i4df7rrun521.png fill";
          };
          "${primary}" = {
            resolution = "3840x2160@59.997hz";
            scale = "2";
          };
          "${secondary}" = {
            resolution = "1920x1080@100Hz";
            transform = "270";
            position = "0,0";
          };
        };

        workspaceOutputAssign = [
          { workspace = "1"; output = primary; }
          { workspace = "2"; output = secondary; }
        ];

        gaps = { inner = 10; outer = 10; };
        # Match Sway's defaults rather than changing them during migration.
        focus.wrapping = "yes";
        floating.modifier = "none";

        # Explicit bindings avoid adding Home Manager's default shortcuts.
        keybindings = {
          "${mod}+Return" = "exec ghostty";
          "${mod}+Shift+q" = "kill";
          "${mod}+d" = "exec rofi -terminal ghostty -show combi -combi-modes drun";
          "${mod}+Shift+c" = "reload";
          "${mod}+Shift+e" = "exec swaynag -t warning -m 'You pressed the exit shortcut. Do you really want to exit sway? This will end your Wayland session.' -B 'Yes, exit sway' 'swaymsg exit'";

          "${mod}+h" = "focus left";
          "${mod}+j" = "focus down";
          "${mod}+k" = "focus up";
          "${mod}+l" = "focus right";
          "${mod}+Shift+h" = "move left";
          "${mod}+Shift+j" = "move down";
          "${mod}+Shift+k" = "move up";
          "${mod}+Shift+l" = "move right";

          "${mod}+1" = "workspace number 1";
          "${mod}+2" = "workspace number 2";
          "${mod}+3" = "workspace number 3";
          "${mod}+4" = "workspace number 4";
          "${mod}+5" = "workspace number 5";
          "${mod}+6" = "workspace number 6";
          "${mod}+7" = "workspace number 7";
          "${mod}+8" = "workspace number 8";
          "${mod}+9" = "workspace number 9";
          "${mod}+0" = "workspace number 10";
          "${mod}+Shift+1" = "move container to workspace number 1";
          "${mod}+Shift+2" = "move container to workspace number 2";
          "${mod}+Shift+3" = "move container to workspace number 3";
          "${mod}+Shift+4" = "move container to workspace number 4";
          "${mod}+Shift+5" = "move container to workspace number 5";
          "${mod}+Shift+6" = "move container to workspace number 6";
          "${mod}+Shift+7" = "move container to workspace number 7";
          "${mod}+Shift+8" = "move container to workspace number 8";
          "${mod}+Shift+9" = "move container to workspace number 9";
          "${mod}+Shift+0" = "move container to workspace number 10";

          "${mod}+b" = "splith";
          "${mod}+v" = "splitv";
          "${mod}+f" = "fullscreen toggle";
          "${mod}+Shift+space" = "floating toggle";
          "${mod}+space" = "focus mode_toggle";
          "${mod}+r" = "mode resize";
          "${mod}+Pause" = "mode passthrough";
          "${mod}+Shift+p" = "exec ${lib.getExe screenshot}";

          "Print" = "exec ${pkgs.sway-contrib.grimshot}/bin/grimshot save output";
          "Mod1+Print" = "exec ${pkgs.sway-contrib.grimshot}/bin/grimshot save active";
          "Control+Print" = "exec ${pkgs.sway-contrib.grimshot}/bin/grimshot save area";
          "XF86MonBrightnessDown" = "exec ${lib.getExe brightness} down";
          "XF86MonBrightnessUp" = "exec ${lib.getExe brightness} up";
          "XF86AudioForward" = "exec ${pkgs.playerctl}/bin/playerctl position +10";
          "XF86AudioNext" = "exec ${pkgs.playerctl}/bin/playerctl next";
          "XF86AudioPause" = "exec ${pkgs.playerctl}/bin/playerctl pause";
          "XF86AudioPrev" = "exec ${pkgs.playerctl}/bin/playerctl previous";
          "XF86AudioRewind" = "exec ${pkgs.playerctl}/bin/playerctl position -10";
        };

        modes = {
          resize = {
            h = "resize shrink width 10 px";
            j = "resize grow height 10 px";
            k = "resize shrink height 10 px";
            l = "resize grow width 10 px";
            Return = "mode default";
            Escape = "mode default";
          };
          passthrough."${mod}+Pause" = "mode default";
        };

        floating.criteria = [
          { window_role = "pop-up"; }
          { window_role = "task_dialog"; }
          { app_id = "crew"; }
          { app_id = "pavucontrol"; }
          { app_id = "pavucontrol-qt"; }
          { app_id = "lxqt-policykit-agent"; }
          { app_id = "firefox"; title = "Firefox — Sharing Indicator"; }
        ];
        window.commands = [
          { criteria.class = ".*"; command = "border pixel 0"; }
          { criteria.app_id = "crew"; command = "move position center"; }
          { criteria.app_id = "pavucontrol"; command = "move position center"; }
          { criteria.app_id = "pavucontrol-qt"; command = "move position center"; }
          { criteria.app_id = "lxqt-policykit-agent"; command = "move position center"; }
          { criteria.class = "^(Chromium-browser|Brave-browser|firefox)$"; command = "inhibit_idle fullscreen"; }
          { criteria.app_id = "^(Chromium-browser|brave-browser|firefox)$"; command = "inhibit_idle fullscreen"; }
        ];

        bars = [{
          position = "bottom";
          command = "swaybar";
          inherit fonts;
          statusCommand = lib.getExe status;
          colors = {
            statusline = "#ffffff";
            background = "#323232";
            inactiveWorkspace = {
              border = "#323232";
              background = "#323232";
              text = "#5c5c5c";
            };
          };
        }];

        startup = [{
          command = "${pkgs.xdg-user-dirs}/bin/xdg-user-dirs-update";
        }];
      };

      # Locked bindings need a flag not exposed by config.keybindings.
      extraConfig = ''
        focus output "${primary}"
        workspace 1

        bindsym --locked XF86AudioRaiseVolume exec ${lib.getExe volume} up
        bindsym --locked XF86AudioLowerVolume exec ${lib.getExe volume} down
        bindsym --locked XF86AudioMute exec ${lib.getExe volume} mute
        bindsym --locked XF86AudioMicMute exec ${lib.getExe volume} mic
        bindsym --locked XF86AudioPlay exec ${pkgs.playerctl}/bin/playerctl play-pause
        bindsym --locked XF86AudioStop exec ${pkgs.playerctl}/bin/playerctl stop
      '';
    };

    services.swayidle = {
      enable = true;
      systemdTargets = [ "sway-session.target" ];
      timeouts = [
        { timeout = 300; command = toString lockScreen; }
        { timeout = 360; command = screenOff; resumeCommand = screenOn; }
        {
          timeout = 60;
          command = "${pkgs.procps}/bin/pgrep -xu \"$USER\" swaylock >/dev/null && ${screenOff}";
          resumeCommand = screenOn;
        }
      ];
      events = {
        before-sleep = toString lockScreen;
        lock = toString lockScreen;
        unlock = "${pkgs.procps}/bin/pkill -xu \"$USER\" -SIGUSR1 swaylock";
      };
    };

    # XDG autostart refuses direct starts; pull it in through this target.
    systemd.user.targets.sway-desktop-apps = {
      Unit = {
        Description = "Desktop applications for Sway";
        BindsTo = [ "xdg-desktop-autostart.target" ];
        PartOf = [ "sway-session.target" ];
        After = [ "sway-session.target" ];
      };
    };

    systemd.user.services = {
      sway-polkit-agent = {
        Unit = sessionUnit // { Description = "Sway PolicyKit authentication agent"; };
        Service = {
          ExecStart = lib.getExe pkgs.lxqt.lxqt-policykit;
          Restart = "on-failure";
        };
        Install.WantedBy = [ "sway-session.target" ];
      };
      sway-assign-cgroups = {
        Unit = sessionUnit // { Description = "Place Sway applications in systemd scopes"; };
        Service = {
          ExecStart = lib.getExe pkgs.sway-assign-cgroups;
          Restart = "on-failure";
        };
        Install.WantedBy = [ "sway-session.target" ];
      };
      sway-desktop-autostart = {
        Unit = sessionUnit // { Description = "Start desktop applications after the Sway tray is ready"; };
        Service = {
          Type = "oneshot";
          ExecStart = lib.getExe autostart;
          RemainAfterExit = true;
        };
        Install.WantedBy = [ "sway-session.target" ];
      };
    };
  };
}
