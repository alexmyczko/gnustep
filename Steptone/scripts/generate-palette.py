#!/usr/bin/env python3
"""Maintainer tool: (re)generate data/steptone.csv, the canonical Steptone list.

Steptone is a *standard*: once released, a code must never change colour.
The committed CSV is the source of truth; this script documents how the
original 2000 colours were derived and is only re-run deliberately.

Code scheme (STEPTONE HHLC):
  HH  hue 01..36   OKLCH hue = (HH-1)*10 degrees
  L   lightness 1..9   OKLab L = 0.22 + (L-1)*0.09  (dark -> light)
  C   chroma 1..6      evenly spaced from c1 to Cmax, where Cmax = 0.985 * the
                       max sRGB chroma at that hue+lightness and
                       c1 = min(max(Cmax/6, 0.025), Cmax/2)
  00NN  neutral greys, evenly spaced in CIE L*, NN ~ lightness percent
  90NN  heritage series (fixed, hand-picked sRGB values)
"""
import csv, math, sys

TOTAL = 2000

HUES = ["Cerise", "Raspberry", "Crimson", "Scarlet", "Vermilion", "Tangerine",
        "Mandarin", "Amber", "Marigold", "Saffron", "Lemon", "Citron",
        "Chartreuse", "Lime", "Clover", "Emerald", "Jade", "Mint",
        "Aquamarine", "Turquoise", "Cyan", "Lagoon", "Sky", "Azure",
        "Cerulean", "Cobalt", "Sapphire", "Ultramarine", "Indigo", "Iris",
        "Violet", "Amethyst", "Orchid", "Magenta", "Fuchsia", "Peony"]

# rows: lightness 1 (dark) .. 9 (light); columns: chroma 1 (greyish) .. 6 (vivid)
MODIFIERS = [
    ["Soot",    "Shadow",    "Midnight", "Nocturne", "Abyssal",  "Velvet"],
    ["Slate",   "Smoked",    "Dusk",     "Deep",     "Regal",    "Jewel"],
    ["Iron",    "Weathered", "Antique",  "Rich",     "Royal",    "Imperial"],
    ["Pewter",  "Dusty",     "Muted",    "Classic",  "Bold",     "Intense"],
    ["Stone",   "Faded",     "Mellow",   "True",     "Vivid",    "Electric"],
    ["Fog",     "Heather",   "Soft",     "Clear",    "Bright",   "Brilliant"],
    ["Mist",    "Powder",    "Gentle",   "Fresh",    "Radiant",  "Luminous"],
    ["Haze",    "Chalk",     "Pastel",   "Light",    "Sunlit",   "Glowing"],
    ["Whisper", "Frost",     "Pale",     "Airy",     "Gleam",    "Neon"],
]

# Heritage series: (name, hex). Official/brand values as published by the
# respective projects; names refer to them descriptively (nominative use).
HERITAGE = [
    ("Debian Pink",            "#D70A53"),  # Debian swirl logo colour
    ("Debian Ruby",            "#A80030"),  # debian.org web red
    ("Ubuntu Orange",          "#E95420"),  # Ubuntu/Canonical brand orange
    ("Ubuntu Aubergine",       "#772953"),  # Canonical aubergine
    ("Ubuntu Light Aubergine", "#77216F"),
    ("Ubuntu Mid Aubergine",   "#5E2750"),
    ("Ubuntu Dark Aubergine",  "#2C001E"),
    ("Ubuntu Warm Grey",       "#AEA79F"),
    ("Ubuntu Cool Grey",       "#333333"),
    ("Step Light Grey",        "#AAAAAA"),  # NeXT 2-bit greyscale UI
    ("Step Dark Grey",         "#555555"),
    ("Phosphor Green",         "#33FF33"),
    ("Phosphor Amber",         "#FFB000"),
    ("Blueprint Blue",         "#1F4E8C"),
    ("Paper White",            "#F4F1EA"),
    ("Terminal Black",         "#0C0C0C"),
]

NEUTRALS = ["Pure Black", "Jet", "Onyx", "Ink Black", "Carbon", "Raven",
            "Coal", "Anthracite", "Graphite", "Basalt", "Gunmetal",
            "Iron Grey", "Lead Grey", "Charcoal", "Slate Grey", "Flint",
            "Steel Grey", "Granite", "Pewter Grey", "Battleship", "Concrete",
            "Cement", "Ash Grey", "Stone Grey", "Pebble", "Dove Grey",
            "Nickel", "Silver", "Aluminium", "Platinum", "Cloud Grey",
            "Fog Grey", "Mist Grey", "Pearl Grey", "Chalk White", "Porcelain",
            "Cotton", "Snow", "Ghost White", "Pure White"]


def oklch_to_linear(L, C, h):
    a, b = C * math.cos(math.radians(h)), C * math.sin(math.radians(h))
    l_ = L + 0.3963377774 * a + 0.2158037573 * b
    m_ = L - 0.1055613458 * a - 0.0638541728 * b
    s_ = L - 0.0894841775 * a - 1.2914855480 * b
    l, m, s = l_ ** 3, m_ ** 3, s_ ** 3
    return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)


def in_gamut(L, C, h):
    return all(-1e-7 <= x <= 1 + 1e-7 for x in oklch_to_linear(L, C, h))


def max_chroma(L, h):
    lo, hi = 0.0, 0.5
    for _ in range(50):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if in_gamut(L, mid, h) else (lo, mid)
    return lo


def to_hex(rgb):
    def enc(c):
        c = min(1.0, max(0.0, c))
        c = 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
        return round(c * 255)
    return "#%02X%02X%02X" % tuple(enc(c) for c in rgb)


def hex_to_oklch(hx):
    def dec(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (dec(int(hx[i:i + 2], 16)) for i in (1, 3, 5))
    l = 0.4122214708 * r + 0.5363015620 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
    l, m, s = (math.copysign(abs(x) ** (1 / 3), x) for x in (l, m, s))
    L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    C = math.hypot(A, B)
    h = math.degrees(math.atan2(B, A)) % 360 if C > 1e-4 else 0.0
    return L, C, h


def main(out):
    rows = []
    n_neutral = TOTAL - 36 * 9 * 6 - len(HERITAGE)
    assert n_neutral == len(NEUTRALS), (n_neutral, len(NEUTRALS))
    for i, name in enumerate(NEUTRALS):
        # evenly spaced in CIE L* (OKLab L collapses near black)
        Ls = 100.0 * i / (n_neutral - 1)
        Y = ((Ls + 16) / 116) ** 3 if Ls > 8 else Ls / 903.3
        rows.append(("00%02d" % round(i * 99 / (n_neutral - 1)), name,
                     to_hex((Y, Y, Y))))
    used = {r[2] for r in rows} | {hx for _, hx in HERITAGE}
    for hi, hue in enumerate(HUES):
        h = hi * 10
        for li in range(9):
            L = 0.22 + li * 0.09
            cmax = max_chroma(L, h) * 0.985
            # C1 gets a floor so near-greys of neighbouring hues stay distinct
            c1 = min(max(cmax / 6, 0.025), cmax / 2)
            for ci in range(6):
                C = c1 + (cmax - c1) * ci / 5
                hx, nudge = to_hex(oklch_to_linear(L, C, h)), 0
                while hx in used:   # rare: nudge lightness until unique
                    nudge += 1
                    dL = 0.002 * ((nudge + 1) // 2) * (1 if nudge % 2 else -1)
                    hx = to_hex(oklch_to_linear(L + dL, C, h))
                used.add(hx)
                rows.append(("%02d%d%d" % (hi + 1, li + 1, ci + 1),
                             "%s %s" % (MODIFIERS[li][ci], hue), hx))
    for i, (name, hx) in enumerate(HERITAGE):
        rows.append(("90%02d" % (i + 1), name, hx))

    assert len(rows) == TOTAL
    for col in (0, 1, 2):
        seen = [r[col] for r in rows]
        dup = {x for x in seen if seen.count(x) > 1}
        assert not dup, dup
    with open(out, "w", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["code", "name", "hex", "oklch_l", "oklch_c", "oklch_h"])
        for code, name, hx in rows:
            L, C, h = hex_to_oklch(hx)
            w.writerow([code, name, hx, "%.4f" % L, "%.4f" % C, "%.1f" % h])
    print("wrote %d colours to %s" % (len(rows), out))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "data/steptone.csv")
