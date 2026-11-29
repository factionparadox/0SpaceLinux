# What the installer stick runs: greetd starts Wayfire with the installer
# window, the consoles speak 0-Space rather than NixOS, and the boot menu
# wears the ship's theme. Used by the stick (modules/flake/installer.nix) and
# by its VM test (modules/flake/checks.nix).
#
# (Outside modules/ so import-tree doesn't load it into every ship.)
{ pkgs, lib, ... }:
let
  made = import ./art.nix pkgs;

  core = pkgs.writeShellApplication {
    name = "0space-install-core";
    runtimeInputs = with pkgs; [ util-linux parted dosfstools e2fsprogs nixos-install-tools systemd coreutils gnused gnugrep ];
    text = builtins.readFile ../installer/0space-install-core;
  };
  text = pkgs.writeShellApplication {
    name = "0space-install";
    runtimeInputs = with pkgs; [ gum util-linux networkmanager curl coreutils gnused ncurses core ];
    text = builtins.readFile ../installer/0space-install;
  };

  wayfireIni = pkgs.writeText "0space-installer-wayfire.ini" ''
    [core]
    plugins = autostart
    xwayland = false

    [input]
    xkb_layout = gb,ru
    xkb_options = grp:alt_shift_toggle
    cursor_theme = Bibata-Modern-Ice
    cursor_size = 24

    [autostart]
    autostart_wf_shell = false
    installer = ${pkgs.quickshell}/bin/quickshell -p ${made.installerUi}/installer.qml
  '';

  session = pkgs.writeShellScript "0space-installer-session" ''
    export XDG_CURRENT_DESKTOP=0space XCURSOR_THEME=Bibata-Modern-Ice XCURSOR_SIZE=24
    export ZEROSPACE_DOME=/etc/0space-installer/dome.png
    export ZEROSPACE_INSTALL_CORE=${core}/bin/0space-install-core
    # Draw in software where there's no GPU driver (a VM, or nomodeset).
    # wlroots still uses the GPU wherever there is one.
    export WLR_RENDERER_ALLOW_SOFTWARE=1
    exec ${pkgs.wayfire}/bin/wayfire -c ${wayfireIni}
  '';
in
{
  # --- the installer window ----------------------------------------------------------
  hardware.graphics.enable = true;
  networking.networkmanager.enable = true;
  # Not networking.wireless: NetworkManager switches it on itself to run
  # wpa_supplicant, which it needs to drive the Wi-Fi card.

  # Wayfire won't run as root, so the window runs as "installer", who may
  # run the installing itself (0space-install-core) as root through sudo,
  # without a password. That's all this user is for.
  users.users.installer = {
    isNormalUser = true;
    extraGroups = [ "networkmanager" "video" "input" ];
  };
  security.sudo.extraRules = [{
    users = [ "installer" ];
    commands = [{ command = "${core}/bin/0space-install-core"; options = [ "NOPASSWD" "SETENV" ]; }];
  }];
  services.greetd = {
    enable = true;
    settings = {
      initial_session = { user = "installer"; command = "${session}"; };
      default_session = { user = "installer"; command = "${session}"; };
    };
  };

  environment.systemPackages = [ core text pkgs.quickshell pkgs.wayfire pkgs.curl pkgs.git pkgs.bibata-cursors ];
  environment.etc."0space-installer/dome.png".source = "${made.art}/dome.png";

  fonts.fontconfig.enable = lib.mkForce true;
  fonts.packages = [ pkgs.noto-fonts pkgs.maple-mono.NF (import ./script-font.nix pkgs) ];

  # --- the consoles: 0-Space's words, not NixOS's -----------------------------------------
  console.keyMap = "uk";
  services.getty.autologinUser = lib.mkForce "root";
  services.getty.helpLine = lib.mkForce ''

    The installer window is on the first screen (Ctrl+Alt+F1).
    For the text installer, type:  0space-install
  '';
  documentation.nixos.enable = lib.mkForce false;
  documentation.man.enable = lib.mkForce false;
  documentation.info.enable = lib.mkForce false;
  documentation.doc.enable = lib.mkForce false;
  # Quiet start-up: no wall of kernel and service messages before the window.
  boot.kernelParams = [ "quiet" "udev.log_level=3" ];
  boot.consoleLogLevel = lib.mkDefault 3;

  # --- the boot menu ---------------------------------------------------------------------
  isoImage = {
    grubTheme = import ./grub-theme.nix pkgs;
    splashImage = "${import ./grub-theme.nix pkgs}/background.png";
    efiSplashImage = "${import ./grub-theme.nix pkgs}/background.png";
    appendToMenuLabel = "";
  };
  # The menu's entry reads "0-Space Linux 26.05" rather than a long build
  # number.
  system.nixos.label = lib.mkForce "26.05";
}
