{ config, osConfig, lib, pkgs, ... }:

let
  target = osConfig.programs.dux-shell.systemd.target;
  dms = lib.getExe osConfig.programs.dux-shell.package;
  lua = lib.generators.mkLuaInline;
  bind = key: action: { _args = [ key (lua action) ]; };
  exec = command: "hl.dsp.exec_cmd(${builtins.toJSON command})";
  ipc = command: exec "${dms} ipc call ${command}";
  # Give existing Home Manager bindings priority, including the desktop's RobCo wheel.
  stockBinds = pkgs.runCommand "dms-hyprland-binds.lua" {
    nativeBuildInputs = [ pkgs.python3 ];
    template = "${osConfig.programs.dux-shell.package.src}/core/internal/config/embedded/hypr-binds.lua";
    customKeys = builtins.toJSON (map (binding: builtins.head binding._args)
      config.wayland.windowManager.hyprland.settings.bind);
  } ''
    python3 - <<'PYTHON'
    import json
    import os
    import re
    from pathlib import Path

    def normalize(key):
        *modifiers, key = (part.strip().lower() for part in key.split("+"))
        return tuple(sorted(modifiers)), key

    custom_keys = {normalize(key) for key in json.loads(os.environ["customKeys"])}
    source = Path(os.environ["template"]).read_text().replace("{{TERMINAL_COMMAND}}", "alacritty")
    binding = re.compile(r'^hl\.bind\("([^"]+)",')
    with Path(os.environ["out"]).open("w") as output:
        for line in source.splitlines(keepends=True):
            match = binding.match(line)
            if match and normalize(match[1]) in custom_keys:
                continue
            output.write(line)
    PYTHON
  '';
  dmsHyprlandDir = "${config.xdg.configHome}/hypr/dms";
  dmsHyprlandFragments = [ "colors" "outputs" "layout" "cursor" "input" "binds-user" "windowrules" ];
  settingsPath = lib.escapeShellArg "${config.xdg.configHome}/dms/settings.json";
  defaults = pkgs.writeText "dms-settings.json" (builtins.toJSON {
    currentThemeName = "dynamic";
    matugenTemplateHyprland = false;
    matugenTemplateNiri = false;
    lockBeforeSuspend = true;
    acLockTimeout = 240;
    acMonitorTimeout = 300;
    acSuspendTimeout = 900;
    batteryLockTimeout = 240;
    batteryMonitorTimeout = 300;
    batterySuspendTimeout = 900;
  });
in
{
  imports = [ ./qt-hyprland.nix ];
  home.packages = [ pkgs.pavucontrol ];

  # Seed a writable config so DMS can save changes from its Settings window.
  home.activation.dmsSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e ${settingsPath} ]; then
      run install -Dm600 ${defaults} ${settingsPath}
    fi
  '';

  # DMS needs writable files for the settings it edits and reloads.
  home.activation.dmsHyprlandFragments = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg dmsHyprlandDir}
    for fragment in ${lib.escapeShellArgs (map (name: "${dmsHyprlandDir}/${name}.lua") dmsHyprlandFragments)}; do
      if [ ! -e "$fragment" ]; then
        run touch "$fragment"
      fi
    done
  '';

  # Start the shell and Polkit agent only in the Hyprland and Niri sessions.
  systemd.user.targets.dms-session.Unit = {
    Description = "DMS desktop services";
    BindsTo = [ "graphical-session.target" ];
    After = [ "graphical-session.target" ];
  };

  systemd.user.services.dms-polkit = {
    Unit = { After = [ target ]; PartOf = [ target ]; };
    Service = {
      ExecStart = "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ target ];
  };

  wayland.windowManager.hyprland = {
    enable = true;
    package = null;
    portalPackage = null;
    configType = "lua";
    systemd.enable = false;
    extraLuaFiles."dms.binds".content = "${stockBinds}";
    extraConfig = lib.concatMapStrings (name: ''
      if package.searchpath("dms.${name}", package.path) then
        require("dms.${name}")
      end
    '') dmsHyprlandFragments;
    settings = {
      monitor = [
        { output = ""; mode = "preferred"; position = "auto"; scale = 1; }
      ] ++ lib.optional (osConfig.networking.hostName == "desktop") {
        output = "DP-1"; mode = "preferred"; position = "auto"; scale = 2;
      };
      config = {
        general = { layout = "dwindle"; gaps_in = 10; gaps_out = 10; border_size = 2; resize_on_border = true; };
        decoration = { rounding = 12; blur = { enabled = true; size = 5; passes = 2; }; };
        input = {
          kb_layout = "us,ru";
          kb_options = "grp:ctrl_space_toggle";
          follow_mouse = 1;
          touchpad.natural_scroll = true;
        };
        misc = { disable_hyprland_logo = true; disable_splash_rendering = true; allow_session_lock_restore = true; };
        dwindle.preserve_split = true;
        xwayland.force_zero_scaling = true;
      };
      curve = [
        { _args = [ "smoothOut" { type = "bezier"; points = [ [ 0.15 0.8 ] [ 0.25 1.0 ] ]; } ]; }
      ];
      # One timing and easing curve, with styles suited to each kind of surface.
      animation = map (transition: {
        enabled = true;
        speed = 2.4; # 240 ms
        bezier = "smoothOut";
      } // transition) [
        { leaf = "global"; }
        { leaf = "windows"; style = "popin 96%"; }
        { leaf = "layers"; style = "fade"; }
        { leaf = "workspaces"; style = "slidefadevert 12%"; }
      ];
      on = [ { _args = [ "hyprland.start" (lua ''
        function() hl.exec_cmd("${pkgs.systemd}/bin/systemctl --user start ${target}") end
      '') ]; } ];
      bind = [
        (bind "SUPER + Return" (exec "alacritty"))
        (bind "SUPER + E" (exec "dolphin"))
        (bind "SUPER + X" (exec "vivaldi"))
        (bind "SUPER + Space" (ipc "launcher toggle"))
        (bind "SUPER + D" (ipc "dash toggle overview"))
        (bind "SUPER + O" (ipc "control-center toggle"))
        (bind "SUPER + K" (ipc "lock lock"))
        (bind "SUPER + SHIFT + Escape" (ipc "powermenu toggle"))
        (bind "SUPER + V" (ipc "clipboard toggle"))
        (bind "SUPER + SHIFT + W" (ipc "dash toggle wallpaper"))
        (bind "SUPER + ALT + W" (ipc "window-rules toggle"))
        (bind "PRINT" (exec "${dms} screenshot region"))
        (bind "CTRL + PRINT" (exec "${dms} screenshot full --no-file"))
        (bind "ALT + PRINT" (exec "${dms} screenshot window --no-file"))
        (bind "SUPER + Q" "hl.dsp.window.close()")
        (bind "SUPER + SHIFT + D" ''hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })'')
        (bind "SUPER + F" ''hl.dsp.window.fullscreen({ mode = "fullscreen" })'')
        (bind "SUPER + SHIFT + Space" "hl.dsp.window.float()")
        (bind "ALT + W" ''hl.dsp.focus({ workspace = "-1" })'')
        (bind "ALT + S" ''hl.dsp.focus({ workspace = "+1" })'')
        (bind "ALT + A" ''hl.dsp.focus({ direction = "left" })'')
        (bind "ALT + D" ''hl.dsp.focus({ direction = "right" })'')
        (bind "ALT + SHIFT + A" ''hl.dsp.window.move({ direction = "l" })'')
        (bind "ALT + SHIFT + D" ''hl.dsp.window.move({ direction = "r" })'')
        (bind "SUPER + mouse_up" ''hl.dsp.focus({ workspace = "-1" })'')
        (bind "SUPER + mouse_down" ''hl.dsp.focus({ workspace = "+1" })'')
        { _args = [ "SUPER + mouse:272" (lua "hl.dsp.window.drag()") { mouse = true; } ]; }
        { _args = [ "SUPER + mouse:273" (lua "hl.dsp.window.resize()") { mouse = true; } ]; }
      ] ++ map (direction: bind "SUPER + ${direction}" ''hl.dsp.focus({ direction = "${direction}" })'')
        [ "left" "right" "up" "down" ]
      ++ lib.concatMap (number: let key = toString (lib.mod number 10); in [
        (bind "SUPER + ${key}" ''hl.dsp.focus({ workspace = "${toString number}" })'')
        (bind "SUPER + SHIFT + ${key}" ''hl.dsp.window.move({ workspace = "${toString number}" })'')
      ]) (lib.range 1 10)
      ++ map (pair: { _args = [ (builtins.elemAt pair 0) (lua (exec (builtins.elemAt pair 1))) { locked = true; repeating = true; } ]; }) [
        [ "XF86MonBrightnessUp" "${lib.getExe pkgs.brightnessctl} set +5%" ]
        [ "XF86MonBrightnessDown" "${lib.getExe pkgs.brightnessctl} set 5%-" ]
        [ "XF86AudioRaiseVolume" "${pkgs.wireplumber}/bin/wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+" ]
        [ "XF86AudioLowerVolume" "${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-" ]
        [ "XF86AudioMute" "${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" ]
        [ "XF86AudioMicMute" "${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle" ]
      ]
      ++ map (pair: { _args = [ (builtins.elemAt pair 0) (lua (exec (builtins.elemAt pair 1))) { locked = true; } ]; }) [
        [ "XF86AudioPlay" "${lib.getExe pkgs.playerctl} play-pause" ]
        [ "XF86AudioPause" "${lib.getExe pkgs.playerctl} pause" ]
        [ "XF86AudioNext" "${lib.getExe pkgs.playerctl} next" ]
        [ "XF86AudioPrev" "${lib.getExe pkgs.playerctl} previous" ]
      ];
    };
  };
}
