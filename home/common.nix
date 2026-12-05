{pkgs, ...}: {
  imports = [
    ./helix.nix
    ./vcs.nix
    ./shell.nix
    ./utils.nix
    ./xdg.nix
  ];

  home.sessionVariables = {
    EDITOR = "hx";
    NINJA_STATUS = "[%r/%u/%t] %w (%W) > ";
  };
  home.packages = with pkgs; [
    dix
    iets
    rom
    streampager
  ];
  programs.nh.enable = true;
  xdg.configFile = {
    "user-dirs.conf" = {
      enable = true;
      text = ''
        enabled=false
      '';
    };
    "user-dirs.dirs" = {
      enable = true;
      text = ''
        XDG_DOWNLOAD_DIR="$HOME/downloads"
        XDG_DOCUMENTS_DIR="$HOME/documents"
      '';
    };
  };
}
