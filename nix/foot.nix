{ lib, pkgs, ... }:

{
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    programs.foot = {
      enable = true;

      settings = {
        main = {
          font = "JetBrainsMono Nerd Font:size=14";
          font-size-adjustment = 1;
          dpi-aware = "no";
          pad = "20x20";
        };

        cursor = {
          style = "block";
          blink = "no";
        };

        csd.preferred = "none";

        # Miami Nights, matching linux/ghostty/themes/miami-nights.
        colors-dark = {
          background = "18181a";
          foreground = "d5d5d5";
          # Text first, cursor background second. Nearly identical colors hide
          # the character visually without triggering foot's equal-color fallback.
          cursor = "47bac1 47bac0";
          selection-background = "ffffff";
          selection-foreground = "000000";

          regular0 = "212121";
          regular1 = "e4609b";
          regular2 = "ffffff";
          regular3 = "949494";
          regular4 = "949494";
          regular5 = "e4609b";
          regular6 = "949494";
          regular7 = "949494";

          bright0 = "949494";
          bright1 = "e4609b";
          bright2 = "ffffff";
          bright3 = "949494";
          bright4 = "949494";
          bright5 = "e4609b";
          bright6 = "949494";
          bright7 = "ffffff";
        };

        key-bindings = {
          fullscreen = "Mod4+Shift+f";
          font-decrease = "Mod4+Shift+y";
          font-increase = "Mod4+Shift+i";
          font-reset = "Mod4+Shift+u";
        };
      };
    };
  };
}
