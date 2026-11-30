{ config, lib, osConfig, pkgs, ... }:

let
  dmsPackage = osConfig.programs.dux-shell.package;
  dms = lib.getExe dmsPackage;
  stockBinds = pkgs.runCommand "dms-niri-stock-binds.kdl" {
    template = "${dmsPackage.src}/core/internal/config/embedded/niri-binds.kdl";
  } ''
    # The media dashboard is on Super+C in the existing DMS setup.
    sed -E \
      -e 's/\{\{TERMINAL_COMMAND\}\}/alacritty/g' \
      -e '/^[[:space:]]*Mod\+M[[:space:]].*}[[:space:]]*$/d' \
      -e '/^[[:space:]]*Mod\+M[[:space:]]/,/^[[:space:]]*}/d' \
      "$template" > "$out"
  '';
  dmsCommand = args: { spawn = [ dms ] ++ args; };
  ipc = args: dmsCommand ([ "ipc" "call" ] ++ args);
in
{
  # DMS writes version-specific binds when this directory exists at startup.
  home.activation.dmsNiriDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg "${config.xdg.configHome}/niri/dms"}
  '';

  wayland.windowManager.niri = {
    enable = true;
    package = osConfig.programs.niri.package;
    systemd.enable = false;
    portalPackage = null;

    extraConfig = lib.mkMerge [
      (lib.mkBefore ''
        include optional=true "dms/binds-next.kdl"
        include "${stockBinds}"
        include optional=true "dms/outputs.kdl"
      '')
      ''
        include optional=true "dms/colors.kdl"
        include optional=true "dms/windowrules.kdl"
        include optional=true "dms/binds.kdl"
      ''
    ];

    settings = {
      input = {
        keyboard.xkb = {
          layout = "us,ru";
          options = "grp:ctrl_space_toggle";
        };
        touchpad = { tap = { }; natural-scroll = { }; };
      };
      layout.gaps = 10;
      _children = lib.optional (osConfig.networking.hostName == "desktop") {
        output = { _args = [ "DP-1" ]; scale = 2; };
      };

      binds = {
        "Alt+A".focus-column-left = { };
        "Alt+D".focus-column-right = { };
        "Alt+W".focus-workspace-up = { };
        "Alt+S".focus-workspace-down = { };
        "Alt+Shift+A".move-column-left = { };
        "Alt+Shift+D".move-column-right = { };
        "Alt+Shift+S" = ipc [ "quickCapture" "recordStart" "screen" ];

        "Mod+E".spawn = [ "dolphin" ];
        "Mod+X".spawn = [ "vivaldi" ];
        "Mod+Space" = ipc [ "launcher" "toggle" ];
        "Mod+D" = ipc [ "dash" "toggle" "overview" ];
        "Mod+O" = ipc [ "control-center" "toggle" ];
        "Mod+K" = ipc [ "lock" "lock" ];
        "Mod+Shift+Escape" = ipc [ "powermenu" "toggle" ];
        "Mod+C" = ipc [ "dash" "toggle" "media" ];
        "Mod+Shift+W" = ipc [ "dash" "toggle" "wallpaper" ];
        "Mod+Alt+W" = ipc [ "window-rules" "toggle" ];
        "Print" = dmsCommand [ "screenshot" "region" ];
        "Ctrl+Print" = dmsCommand [ "screenshot" "full" "--no-file" ];
        "Alt+Print" = dmsCommand [ "screenshot" "window" "--no-file" ];

        "Mod+F".fullscreen-window = { };
        "Mod+Shift+D".maximize-column = { };
        "Mod+Shift+Space".toggle-window-floating = { };
        "Mod+0".focus-workspace = 10;
        "Mod+Shift+0".move-column-to-workspace = 10;
      };
    };
  };
}
