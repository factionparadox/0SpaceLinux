# The installer stick's boot menu: GRUB in the ship's colours, over the Dome,
# in place of NixOS's own theme. (The installed ship boots with Limine, themed
# in modules/features/theme.nix.)
#
# (Outside modules/ so import-tree doesn't load it as a module.)
pkgs:
let
  palette = (import ./palette.nix).c;
  art = (import ./art.nix pkgs).art;
  python = pkgs.python3.withPackages (p: [ p.pillow ]);
  noto = "${pkgs.noto-fonts}/share/fonts/noto/NotoSans.ttf";
  maple = "${pkgs.maple-mono.NF}/share/fonts/truetype/MapleMono-NF-Regular.ttf";
in
pkgs.runCommand "0space-grub-theme" { nativeBuildInputs = [ pkgs.grub2 python ]; } ''
  mkdir -p $out

  # Fonts, named so the theme can ask for them exactly.
  grub-mkfont -s 44 -n "Noto Sans 44" -o $out/title.pf2 ${noto}
  grub-mkfont -s 22 -n "Noto Sans 22" -o $out/item.pf2 ${noto}
  grub-mkfont -s 16 -n "Noto Sans 16" -o $out/small.pf2 ${noto}
  grub-mkfont -s 16 -n "Maple Mono 16" -o $out/mono.pf2 ${maple}

  # The Dome, darkened towards the middle so the menu reads over it, and the
  # highlight behind the chosen entry: fur blue, rounded.
  python3 - <<EOF
  from PIL import Image, ImageDraw, ImageFilter
  dome = Image.open("${art}/dome.png").convert("RGB").resize((1920, 1280), Image.LANCZOS)
  veil = Image.new("L", dome.size, 0)
  d = ImageDraw.Draw(veil)
  d.rounded_rectangle((520, 360, 1400, 1060), radius=48, fill=150)
  veil = veil.filter(ImageFilter.GaussianBlur(60))
  night = Image.new("RGB", dome.size, "#${palette.void}")
  Image.composite(night, dome, veil).save("$out/background.png", optimize=True)

  def hexc(h): return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
  fur = hexc("${palette.fur}")
  # GRUB's styled box: a centre and eight edges. Rounded ends come from the
  # west and east pieces.
  h = 48
  pill = Image.new("RGBA", (h, h), (0, 0, 0, 0))
  ImageDraw.Draw(pill).rounded_rectangle((0, 0, h - 1, h - 1), radius=h // 2, fill=fur + (235,))
  pill.crop((0, 0, h // 2, h)).save("$out/select_w.png")
  pill.crop((h // 2, 0, h, h)).save("$out/select_e.png")
  Image.new("RGBA", (8, h), fur + (235,)).save("$out/select_c.png")
  EOF

  cat > $out/theme.txt <<'EOF'
  title-text: ""
  desktop-image: "background.png"
  desktop-color: "#${palette.void}"
  terminal-font: "Maple Mono 16"

  + label {
      left = 0
      top = 26%
      width = 100%
      height = 60
      align = "center"
      text = "0-Space Linux"
      font = "Noto Sans 44"
      color = "#${palette.tan}"
  }
  + label {
      left = 0
      top = 34%
      width = 100%
      height = 30
      align = "center"
      text = "An Andalite Dome ship, ready to install"
      font = "Noto Sans 16"
      color = "#${palette.glass}"
  }
  + boot_menu {
      left = 32%
      top = 42%
      width = 36%
      height = 34%
      item_font = "Noto Sans 22"
      item_color = "#${palette.text}"
      selected_item_font = "Noto Sans 22"
      selected_item_color = "#${palette.void}"
      selected_item_pixmap_style = "select_*.png"
      item_height = 48
      item_padding = 20
      item_spacing = 10
      icon_width = 0
      icon_height = 0
      item_icon_space = 0
      scrollbar = false
  }
  + label {
      id = "__timeout__"
      left = 0
      top = 82%
      width = 100%
      height = 24
      align = "center"
      text = "Starting in %d seconds"
      font = "Noto Sans 16"
      color = "#${palette.fur}"
  }
  EOF
  sed -i 's/^  //' $out/theme.txt
''
