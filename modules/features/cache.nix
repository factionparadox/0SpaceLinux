# The ship's own cache: what 0-Space compiles itself (the liberated systemd,
# the carousel), built once on GitHub and downloaded by every ship, so a
# rebuild at home never compiles them.
#
# The cache lives in the repository's "cache" release (see
# .github/workflows/ship.yml). It's asked only after cache.nixos.org, so it
# serves just the few paths nixpkgs doesn't have.
#
# It is unsigned: GitHub Actions has no signing key without a repository
# secret. It is marked trusted instead, which trusts it exactly as far as
# this flake is already trusted: only this repository's own workflows can
# upload to it, and the flake they build from already runs as root on every
# rebuild.
{ config, ... }:
let
  cacheUrl = "https://github.com/factionparadox/0SpaceLinux/releases/download/cache";
in
{
  flake.modules.nixos.cache = {
    nix.settings.extra-substituters = [ "${cacheUrl}?trusted=1&priority=45" ];
  };

  # Everything the cache holds, as one package, so the workflow builds
  # exactly the ship's own work: `nix build .#own-builds`.
  perSystem = { pkgs, ... }: {
    packages.own-builds =
      let
        ship = config.flake.nixosConfigurations.dome-ship.config;
        own = map (r: r.newDependency) ship.system.replaceDependencies.replacements
          ++ [ ship.boot.initrd.systemd.package ]
          ++ ship.zerospace.ownBuilds;
      in
      pkgs.linkFarmFromDrvs "0space-own-builds" own;

    # The ship's unfree packages (Discord, say), by name. nixpkgs doesn't
    # cache them because their licences don't allow it, and neither does
    # ours: tools/publish-cache leaves out anything named after one of these.
    packages.unfree-names =
      let
        ship = config.flake.nixosConfigurations.dome-ship.config;
        home = builtins.concatMap (u: u.home.packages) (builtins.attrValues ship.home-manager.users);
        unfree = builtins.filter (p: p.meta.unfree or false) (ship.environment.systemPackages ++ home);
      in
      pkgs.writeText "0space-unfree-names" (builtins.toJSON (map (p: p.pname or (builtins.parseDrvName p.name).name) unfree));
  };
}
