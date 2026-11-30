{ config, lib, pkgs, ... }:

let
  qt5ct = pkgs.libsForQt5.qt5ct;
  # The KDE patch lets Dolphin and other Frameworks apps consume .colors files.
  qt6ct = pkgs.qt6Packages.qt6ct.overrideAttrs (old: {
    buildInputs = old.buildInputs ++ [
      pkgs.qt6Packages.qtdeclarative
      pkgs.kdePackages.kconfig
      pkgs.kdePackages.kcolorscheme
      pkgs.kdePackages.kiconthemes
    ];
    patches = (old.patches or [ ]) ++ [
      (pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/ilya-fedin/nur-repository/f9ff5abb0b314b4cffbfdaaffdeb32c1aa7df530/pkgs/qt6ct/qt6ct-shenanigans.patch";
        hash = "sha256-uqsrcUrUkN46Eu3V1OwPYiPt7QNNZqaUmJ50a4bR9CA=";
      })
    ];
  });
  qt5Plugins = "${qt5ct}/${pkgs.qt5.qtbase.qtPluginPrefix}";
  qt6Plugins = "${qt6ct}/${pkgs.qt6.qtbase.qtPluginPrefix}";
  qtenginePlugins = "${pkgs.qtengine}/${pkgs.qt6.qtbase.qtPluginPrefix}";
  configFile = palette: pkgs.writeText "qtct-dark.conf" ''
    [Appearance]
    color_scheme_path=${palette}
    custom_palette=true
    icon_theme=breeze
    style=Fusion
  '';
  defaults = {
    qt5ct = configFile "${config.home.profileDirectory}/share/qt5ct/colors/darker.conf";
    qt6ct = configFile "/run/current-system/sw/share/color-schemes/BreezeDark.colors";
  };
in
{
  home.packages = [ qt5ct qt6ct pkgs.qtengine ];

  # UWSM reads this before launching Hyprland and passes it to the session's apps.
  xdg.configFile."uwsm/env-hyprland".text = ''
    export QT_QPA_PLATFORMTHEME=qtengine:qt5ct
    export QT_QPA_PLATFORMTHEME_QT6=qtengine
    export QT_PLUGIN_PATH="${qtenginePlugins}:${qt6Plugins}:${qt5Plugins}''${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
  '';

  # Keep these controls editable in qt5ct/qt6ct after the first activation.
  home.activation.qtctDefaults = lib.hm.dag.entryAfter [ "writeBoundary" ] (
    lib.concatStringsSep "\n" (lib.mapAttrsToList (tool: source: let
      destination = lib.escapeShellArg "${config.xdg.configHome}/${tool}/${tool}.conf";
    in ''
      if [ ! -e ${destination} ]; then
        run install -Dm600 ${source} ${destination}
      fi
    '') defaults)
  );
}
