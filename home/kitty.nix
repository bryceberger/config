{
  pkgs,
  hostname,
  ...
}: {
  programs.kitty = {
    enable = true;

    package =
      if hostname == "mimas"
      then pkgs.hello
      else pkgs.kitty;

    settings = {
      window_padding_width = 5;
      font_size =
        if hostname == "luna"
        then 10
        else 12;
      font_family = "Maple Mono NF";

      tab_bar_style = "powerline";
      tab_title_max_length = 30;
      active_tab_font_style = "normal";
    };

    # yes "==" and "!=" ligatures
    # no "<=" and ">=" ligatures
    extraConfig = ''
      font_features MapleMono-NF-Regular -ss01 +ss02
      font_features MapleMono-NF-Italic -ss01 +ss02
      font_features MapleMono-NF-SemiBold -ss01 +ss02
      font_features MapleMono-NF-SemiBoldItalic -ss01 +ss02

      cursor_trail 10
      cursor_trail_decay 0.1 0.3

      auto_reload_config -1
    '';

    keybindings = {
      "f3" = "launch --cwd=current --type=os-window";
      "ctrl+shift+t" = "launch --cwd=current --type=tab";
      "ctrl+alt+plus" = "change_font_size current 12.0";
      "ctrl+shift+p>c" = "kitten hints --program - --type regex --regex [zyxwvutsrqponmlk]{8,32}";
    };

    themeFile = "Catppuccin-Mocha";
  };

  xdg.configFile = {
    "kitty/diff.conf".source = ./kitty/diff.conf;
  };
}
