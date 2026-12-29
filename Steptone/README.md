# Steptone (gnustep-steptone)

**Steptone** is an open, named colour standard: **2000 colours**, each with a
stable code and a name, free for any use (CC0-1.0, public domain).

It's an open alternative to proprietary colour systems. It grew out of the
GNUstep world but works in any application.

    STEPTONE 2565  Bright Cerulean   #3E9EDA
    STEPTONE 9001  Debian Pink       #D70A53
    STEPTONE 9003  Ubuntu Orange     #E95420

## Code scheme

| Code   | Meaning |
|--------|---------|
| `HHLC` | `HH` hue family 01–36 (OKLCH hue = (HH−1)×10°), `L` lightness 1 (dark) – 9 (light), `C` chroma 1 (greyish) – 6 (most vivid sRGB allows) |
| `00NN` | 40 neutral greys, evenly spaced in CIE L\*, `NN` ≈ lightness % |
| `90NN` | Heritage series: fixed, hand-picked colours (Debian, Ubuntu, NeXT greys, phosphors …) |

36 hues × 9 lightness × 6 chroma = 1944 colours, plus 40 neutrals and
16 heritage colours, for 2000 in total. Every code, name and sRGB value is unique.

Hue families: Cerise, Raspberry, Crimson, Scarlet, Vermilion, Tangerine,
Mandarin, Amber, Marigold, Saffron, Lemon, Citron, Chartreuse, Lime, Clover,
Emerald, Jade, Mint, Aquamarine, Turquoise, Cyan, Lagoon, Sky, Azure,
Cerulean, Cobalt, Sapphire, Ultramarine, Indigo, Iris, Violet, Amethyst,
Orchid, Magenta, Fuchsia, Peony.

The name joins a lightness/chroma word ("Midnight", "Dusty", "Vivid",
"Pastel", "Neon" …) with the hue family, so the name tells you roughly where the
colour sits.

**Stability promise:** a released code never changes its colour. New colours
only ever get new codes.

## Files

| File | For |
|------|-----|
| `data/steptone.csv` | Canonical source: code, name, hex, OKLCH |
| `Steptone.clr` | GNUstep colour list (Colour panel → List picker → "Steptone") |
| `steptone.gpl` | GIMP, Inkscape, Krita, Scribus, MyPaint |
| `steptone.soc` | LibreOffice / OpenOffice |
| `steptone.css` | Web: `var(--steptone-2565)` |
| `steptone.json` | Everything else |
| `steptone.txt` | X11 `rgb.txt` style |

## Building and installing

    make                # python3 (stdlib only); .clr needs gnustep-make + gnustep-gui-dev
    make check
    sudo make install   # PREFIX=/usr/local by default

Variables: `PREFIX`, `DESTDIR`, `DATADIR`, `PALETTEDIR` (default
`$DATADIR/steptone`), `GNUSTEP_COLORS_DIR`, and `WITH_GNUSTEP=no` to build
without GNUstep.

By default the GNUstep list goes into the GNUstep LOCAL domain for
`/usr/local` and the SYSTEM domain otherwise (per `gnustep-config`). The `.gpl`
file is symlinked into the Inkscape, GIMP 2/3 and Krita palette directories.

**Packagers:** the upstream package name is `gnustep-steptone`. Use the release tarball
(`make dist` creates `gnustep-steptone-VERSION.tar.xz`). Typical invocation:

    make PREFIX=/usr GNUSTEP_COLORS_DIR=<distro GNUstep System Library>/Colors
    make install DESTDIR=$pkgdir PREFIX=/usr GNUSTEP_COLORS_DIR=...

Debian packaging lives in `debian/` and produces `steptone-colors` (palettes)
and `gnustep-steptone` (the GNUstep colour list).

## Regenerating

`scripts/generate-palette.py` documents how the original 2000 colours were
derived (OKLCH, sRGB gamut-mapped). It's a maintainer tool. Because of the
stability promise, the committed CSV is authoritative.

## Trademarks

Debian and Ubuntu are trademarks of their respective owners. The heritage
names only describe those projects' published brand colours. Steptone is
not affiliated with or endorsed by them.
