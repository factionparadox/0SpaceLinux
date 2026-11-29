# The ship's art and shell, made from the palette at build time.
#
#   art     art/, plus the Dome (dome.png) rendered by tools/render-dome.py,
#           its frosted copy and the shell's glow, all in the palette's
#           colours
#   shell   shell/, plus Colours.qml: the palette as a Quickshell singleton
#           (not "Palette": QtQuick has a type of that name, which would win)
#   installerUi  installer/ui, the installer window, with the same Colours.qml
#
# (Outside modules/ so import-tree doesn't load it as a module.)
pkgs:
let
  inherit (pkgs) lib;
  palette = import ./palette.nix;
  colours = palette.c // palette.dome;
  paletteJson = pkgs.writeText "0space-palette.json" (builtins.toJSON colours);
  python = pkgs.python3.withPackages (p: [ p.numpy p.scipy p.pillow ]);

  # QML can't name a property "void".
  qmlName = n: if n == "void" then "night" else n;
  paletteQml = pkgs.writeText "Colours.qml" ''
    // Generated from lib/palette.nix when the ship is built. Edit that file.
    pragma Singleton
    import QtQuick
    import Quickshell

    Singleton {
    ${lib.concatStrings (lib.mapAttrsToList (n: v: "    readonly property color ${qmlName n}: \"#${v}\"\n") colours)}}
  '';
in
{
  art = pkgs.runCommand "0space-art" {
    nativeBuildInputs = [ python ];
    ZEROSPACE_PALETTE = paletteJson;
  } ''
    mkdir -p $out
    cp -r ${../art}/. $out/
    chmod -R u+w $out
    python3 ${../tools/render-dome.py} $out/dome.png
    python3 ${../tools/render-glass.py} $out/dome.png $out
  '';

  shell = pkgs.runCommand "0space-shell" { } ''
    mkdir -p $out
    cp -r ${../shell}/. $out/
    chmod -R u+w $out
    cp ${paletteQml} $out/Colours.qml
  '';

  # The installer window (installer/ui), with the same Colours.qml.
  installerUi = pkgs.runCommand "0space-installer-ui" { } ''
    mkdir -p $out
    cp -r ${../installer/ui}/. $out/
    chmod -R u+w $out
    cp ${paletteQml} $out/Colours.qml
  '';

  inherit paletteJson;
}
