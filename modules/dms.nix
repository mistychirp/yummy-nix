{ config, lib, pkgs, ... }:

let
  dmsTarget = config.programs.dux-shell.systemd.target;
  session = (pkgs.writeTextDir "share/wayland-sessions/dms.desktop" ''
    [Desktop Entry]
    Name=DMS (Hyprland)
    Comment=Dux Modular Shell on Hyprland
    Exec=${config.programs.uwsm.package}/bin/uwsm start -e -D Hyprland hyprland.desktop
    Type=Application
    DesktopNames=Hyprland
  '') // { providedSessions = [ "dms" ]; };
in
{
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  programs.niri = {
    enable = true;
    useNautilus = false;
  };
  systemd.user.services.niri.wants = [ dmsTarget ];

  # Niri's NixOS defaults enable GNOME Keyring, but this setup uses KWallet.
  services.gnome.gnome-keyring.enable = false;
  xdg.portal.config.niri."org.freedesktop.impl.portal.Secret" = lib.mkForce "none";

  programs.dux-shell = {
    enable = true;
    systemd.target = "dms-session.target";
  };
  systemd.user.services.dms.partOf = [ dmsTarget ];

  services.displayManager.sessionPackages = [ session ];
  environment.systemPackages = [
    session
    pkgs.adw-gtk3
    pkgs.wf-recorder # DMS Quick Capture video backend
  ];
  services.upower.enable = true;
  hardware.bluetooth.enable = true;
  services.blueman.enable = true;
  security.pam.services.dankshell.fprintAuth = false;

  home-manager.users.misty.imports = [
    ../home/misty/dms.nix
    ../home/misty/niri.nix
  ];
}
