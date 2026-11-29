# The installer stick. It boots, through its own themed menu, straight into
# the installer window: the Dome behind, a glass panel in front
# (installer/ui). The text installer is on the second console, for when the
# window can't help (Ctrl+Alt+F2, then 0space-install).
#
# It carries the ship's whole design and every package the ship needs; only
# the parts made for the machine's own hardware are downloaded while
# installing.
{ inputs, config, lib, ... }:
let
  ship = config.flake.nixosConfigurations.dome-ship;
  design = lib.cleanSource ../..;
in
{
  flake.nixosConfigurations.installer = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
      config.flake.modules.nixos.branding
      ../../lib/installer-session.nix
      ({ pkgs, lib, ... }: {
        nixpkgs.hostPlatform = "x86_64-linux";
        boot.kernelPackages = pkgs.linuxPackages_latest;
        boot.supportedFilesystems.zfs = lib.mkForce false;   # 0-Space does not use ZFS, and it lags new kernels
        hardware.enableRedistributableFirmware = true;
        nix.settings.experimental-features = [ "nix-command" "flakes" ];

        image.baseName = lib.mkForce "0space-linux";
        isoImage.volumeID = "0SPACE";
        isoImage.storeContents = [
          ship.config.system.build.toplevel
          inputs.nixpkgs.outPath
          inputs.flake-parts.outPath
          inputs.import-tree.outPath
          inputs.nixos-hardware.outPath
          inputs.home-manager.outPath
        ];
        environment.etc."0space-flake".source = design;
      })
    ];
  };

  perSystem = { system, ... }: {
    packages.iso = config.flake.nixosConfigurations.installer.config.system.build.isoImage;
  };
}
