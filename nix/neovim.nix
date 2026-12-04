{ neovimPackage, ... }:

{
	programs.neovim = {
		enable = true;
		package = neovimPackage;
	};

	xdg.configFile = {
		"nvim/init.lua".source = ../shared/nvim/init.lua;
		"nvim/lua".source = ../shared/nvim/lua;
		"nvim/queries".source = ../shared/nvim/queries;
	};
}
