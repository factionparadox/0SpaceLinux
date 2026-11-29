# The Andalite palette: the one place the ship's colours are set. The GTK
# theme, Mirrorwave, the boot menu, the shell (as a generated Colours.qml)
# and the Dome itself (rendered at build time) all take their colours from
# here. Change one and the whole ship follows.
# (Outside modules/ so import-tree doesn't load it as a module.)
rec {
  c = {
    void = "071226";    # deep night under the dome
    hull = "0b1630";    # window backgrounds
    panel = "13203a";   # raised surfaces
    line = "24365a";    # borders
    fur = "6aa2d8";     # Andalite blue: focus, selection, accents
    glass = "9fd4ff";   # the dome's glass: links, highlights
    tan = "d8c29a";     # fur tan: headings, the boot title
    text = "c8d3e6";
    pink = "d46fa0";    # the trees of home
    red = "b8434f";
    green = "4fb89a";
    teal = "2a9d9a";    # light through the dome glass, low down
    violet = "5a3fa8";  # light through the dome glass, high up
    ice = "cfe8ff";     # starlight and glints
  };

  # The Dome scene's own shades, as the shell draws them.
  dome = {
    skyHigh = c.void;
    skyLow = "2a1f4a";
    horizon = "7a4a7c";
    grassDark = "0c2a33";
    grassLight = "14454d";
    treeBlue = "4c7fd0";
  };

  # 16 terminal colours: normal, then bright.
  console = [
    c.void c.red c.green c.tan c.fur c.pink c.glass c.text
    "2a3a5a" "e06070" "6fd3b5" "f0dcb0" "8fbcf0" "f08ac0" "c6ebff" "ffffff"
  ];
}
