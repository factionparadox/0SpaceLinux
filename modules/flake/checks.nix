# The Dome, tested: boot a ship in a VM, let greetd bring the aristh straight
# into the session, open five Mirrorwave windows, spin the carousel, and take
# screenshots of each step. Runs in `nix flake check` and on GitHub
# (.github/workflows/ship.yml), which keeps the screenshots from every run.
#
# The VM has no GPU, so wlroots draws with Mesa's software GL (llvmpipe).
# That still runs the real 3D path, so the carousel is drawn as on a laptop,
# only slower.
{ config, ... }:
let
  features = builtins.attrValues config.flake.modules.nixos;
in
{
  perSystem = { pkgs, lib, ... }: {
    checks.dome = pkgs.testers.runNixOSTest {
      name = "0space-dome";
      extraPythonPackages = p: [ p.pillow ];
      # The ship sets its own nixpkgs options (allowUnfree), as on a laptop.
      node.pkgsReadOnly = false;

      nodes.ship = { lib, ... }: {
        imports = features;
        zerospace.user = "aristh";
        system.stateVersion = "26.05";
        # The test driver reads the kernel log; the quiet boot would hide it.
        boot.consoleLogLevel = lib.mkForce 7;

        virtualisation = {
          memorySize = 4096;
          cores = 4;
          # virtio-gpu gives wlroots a display to drive; Mesa's kms_swrast
          # renders on it in software.
          qemu.options = [ "-vga none" "-device virtio-gpu-pci,xres=1440,yres=960" ];
        };

        # wlroots refuses a software GL renderer unless told it's wanted.
        services.greetd.settings.initial_session.command = lib.mkForce
          "env WLR_RENDERER=gles2 WLR_RENDERER_ALLOW_SOFTWARE=1 LIBGL_ALWAYS_SOFTWARE=1 0space-session";

        # Screenshots from inside the session, whatever QEMU can see.
        environment.systemPackages = [ pkgs.grim ];
      };

      testScript = ''
        import json
        import time
        from PIL import Image, ImageStat

        uid = "1000"
        run = f"/run/user/{uid}"

        def as_aristh(cmd):
            return ship.succeed(
                f"su aristh -c 'export XDG_RUNTIME_DIR={run} WAYLAND_DISPLAY=$(basename $(ls {run}/wayland-? | head -1)); {cmd}'"
            )

        def shot(name):
            as_aristh(f"grim /tmp/{name}.png")
            ship.copy_from_machine(f"/tmp/{name}.png")
            img = Image.open(f"{ship.out_dir}/{name}.png").convert("RGB")
            spread = max(ImageStat.Stat(img).stddev)
            print(f"{name}: {img.size}, colour spread {spread:.1f}")
            assert spread > 4, f"{name} is blank"

        ship.wait_for_unit("greetd.service")
        ship.wait_until_succeeds(f"ls {run}/wayland-?", timeout=180)
        # The shell is up when it has published the ring's state.
        ship.wait_until_succeeds(f"ls {run}/0space-ring-*.json", timeout=120)
        ship.sleep(8)

        renderer = ship.succeed("journalctl -b --no-pager | grep -Eio 'creating (gles2|pixman|vulkan) renderer' | tail -1 || true").strip()
        print("renderer:", renderer or "unknown")

        ship.succeed("pgrep -f 'quickshell -p'")
        shot("01-empty-dome")

        for i in range(5):
            as_aristh("mirrorwave >/dev/null 2>&1 &")
            ship.sleep(4)
        ship.wait_until_succeeds(
            f"test $(grep -o '\"name\"' {run}/0space-ring-*.json | wc -l) -ge 5", timeout=60
        )
        ship.sleep(3)
        shot("02-carousel")

        ring = json.loads(ship.succeed(f"cat {run}/0space-ring-*.json"))
        print("ring:", ring["orbit"], len(ring["tiles"]), "tiles")

        ship.send_key("meta_l-right")
        time.sleep(0.15)   # mid-spin (the spin takes 320 ms)
        shot("03-spinning")
        ship.sleep(2)
        shot("04-turned")

        ship.send_key("meta_l-tab")
        ship.sleep(2)
        shot("05-overview")
        ship.send_key("meta_l-tab")

        # The compositor and the shell must both still be running (a QML
        # error, such as a bad palette, stops the shell).
        ship.succeed("pgrep -f wayfire")   # (Nix wraps it as .wayfire-wrapped)
        ship.succeed("pgrep -f 'quickshell -p'")
      '';
    };
  };
}
