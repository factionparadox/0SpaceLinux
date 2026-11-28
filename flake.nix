{
  description = "0-Space Linux: an Andalite Dome ship, on NixOS";

  inputs = {
    nixpkgs.url = "git+https://github.com/NixOS/nixpkgs?ref=nixos-unstable&shallow=1";
    flake-parts.url = "git+https://github.com/hercules-ci/flake-parts?shallow=1";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
    import-tree.url = "git+https://github.com/vic/import-tree?shallow=1";
    # Hardware fixes and tuning per laptop model (the installer picks one).
    nixos-hardware.url = "git+https://github.com/NixOS/nixos-hardware?shallow=1";
    nixos-hardware.inputs.nixpkgs.follows = "nixpkgs";
    # The aristh's own files, declared like the rest of the ship.
    home-manager.url = "git+https://github.com/nix-community/home-manager?shallow=1";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  # Dendritic: every file under modules/ is a flake-parts module, picked up
  # automatically. Each feature lives in one file and declares the NixOS
  # module it contributes under flake.modules.nixos.<feature>.
  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
