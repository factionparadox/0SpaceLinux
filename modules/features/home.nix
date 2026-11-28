# The aristh's home, declared: Home Manager puts the ship's files in place
# in ~ (and keeps them there) instead of the session doing it by hand at
# every login.
#
# Your own home settings go in your ship's folder, hosts/<ship>/home.nix:
# programs, dotfiles, anything Home Manager can manage. It's picked up
# automatically if it's there (modules/flake/hosts.nix).
{ inputs, ... }:
{
  flake.modules.nixos.home = { config, ... }: {
    imports = [ inputs.home-manager.nixosModules.home-manager ];

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      # A file of yours already where the ship wants to put one is kept,
      # renamed, rather than stopping the switch.
      backupFileExtension = "before-0space";

      users.${config.zerospace.user} = {
        home.stateVersion = config.system.stateVersion;

        # GTK 4 (libadwaita) only reads ~/.config/gtk-4.0/gtk.css, so the
        # ship's theme for it is linked there and follows every update.
        # (GTK 3 takes the theme system-wide.)
        xdg.configFile."gtk-4.0/gtk.css".source = config.environment.etc."0space/gtk4.css".source;
      };
    };
  };
}
