# The battery ship: a second entry in the boot menu, built from the same
# design, that trades the Dome's glass for hours away from a charger.
#
#   - no frosted blur behind windows (the Dome's biggest power cost)
#   - the CPU on the power-saver profile from boot
#
# Pick "battery" under the newest generation in the boot menu. It's the same
# system otherwise: same files, same packages, same aristh.
{
  flake.modules.nixos.battery = { config, lib, pkgs, ... }: {
    options.zerospace.dome.lowPower = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Run the Dome for battery life: no blur, power-saver profile.";
    };

    config = lib.mkMerge [
      {
        specialisation.battery.configuration = {
          system.nixos.tags = [ "battery" ];
          zerospace.dome.lowPower = true;
        };
      }

      (lib.mkIf config.zerospace.dome.lowPower {
        systemd.services.zerospace-power-saver = {
          description = "Put the CPU on the power-saver profile";
          wantedBy = [ "multi-user.target" ];
          after = [ "power-profiles-daemon.service" ];
          requires = [ "power-profiles-daemon.service" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${lib.getExe' pkgs.power-profiles-daemon "powerprofilesctl"} set power-saver";
          };
        };
      })
    ];
  };
}
