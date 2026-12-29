#!/usr/bin/env python3
"""Export data/steptone.csv to common palette formats (stdlib only).

usage: export.py steptone.csv OUTDIR VERSION
"""
import csv, json, os, sys
from xml.sax.saxutils import quoteattr

src, out, version = sys.argv[1], sys.argv[2], sys.argv[3]
rows = list(csv.DictReader(open(src, encoding="utf-8")))
os.makedirs(out, exist_ok=True)


def rgb(hx):
    return tuple(int(hx[i:i + 2], 16) for i in (1, 3, 5))


def label(r):
    return "STEPTONE %s %s" % (r["code"], r["name"])


def write(name, text):
    with open(os.path.join(out, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


header = "Steptone %s - %d colours - CC0-1.0" % (version, len(rows))

# GIMP / Inkscape / Krita / Scribus
write("steptone.gpl", "GIMP Palette\nName: Steptone\nColumns: 6\n# %s\n" % header +
      "".join("%3d %3d %3d\t%s\n" % (rgb(r["hex"]) + (label(r),)) for r in rows))

# LibreOffice / OpenOffice
write("steptone.soc",
      '<?xml version="1.0" encoding="UTF-8"?>\n<!-- %s -->\n' % header +
      '<ooo:color-table xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
      'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
      'xmlns:xlink="http://www.w3.org/1999/xlink" '
      'xmlns:svg="http://www.w3.org/2000/svg" '
      'xmlns:ooo="http://openoffice.org/2004/office">\n' +
      "".join('  <draw:color draw:name=%s draw:color="%s"/>\n'
              % (quoteattr(label(r)), r["hex"].lower()) for r in rows) +
      "</ooo:color-table>\n")

# Web
write("steptone.css", "/* %s */\n:root {\n" % header +
      "".join("  --steptone-%s: %s; /* %s */\n" % (r["code"], r["hex"].lower(), r["name"])
              for r in rows) + "}\n")

write("steptone.json", json.dumps({
    "name": "Steptone", "version": version, "license": "CC0-1.0",
    "colors": [{"code": r["code"], "name": r["name"], "hex": r["hex"],
                "rgb": list(rgb(r["hex"])),
                "oklch": [float(r["oklch_l"]), float(r["oklch_c"]), float(r["oklch_h"])]}
               for r in rows]}, indent=1, ensure_ascii=False) + "\n")

# X11 rgb.txt style
write("steptone.txt", "! %s\n" % header +
      "".join("%3d %3d %3d\t\t%s\n" % (rgb(r["hex"]) + (label(r),)) for r in rows))

print("exported %d colours to %s" % (len(rows), out))
