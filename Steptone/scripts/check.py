#!/usr/bin/env python3
"""Sanity checks for the canonical list (run by `make check`)."""
import csv, re, sys
rows = list(csv.DictReader(open(sys.argv[1], encoding="utf-8")))
err = []
if len(rows) != 2000:
    err.append("expected 2000 colours, got %d" % len(rows))
for key in ("code", "name", "hex"):
    vals = [r[key] for r in rows]
    dup = sorted({v for v in vals if vals.count(v) > 1})
    if dup:
        err.append("duplicate %s: %s" % (key, ", ".join(dup[:10])))
for r in rows:
    if not re.fullmatch(r"\d{4}", r["code"]):
        err.append("bad code %r" % r["code"])
    if not re.fullmatch(r"#[0-9A-F]{6}", r["hex"]):
        err.append("bad hex %r" % r["hex"])
    if "," in r["name"] or not r["name"].strip():
        err.append("bad name %r" % r["name"])
must = {"Debian Pink": "#D70A53", "Ubuntu Orange": "#E95420"}
byname = {r["name"]: r["hex"] for r in rows}
for n, hx in must.items():
    if byname.get(n) != hx:
        err.append("%s must be %s, is %s" % (n, hx, byname.get(n)))
print("\n".join(err) or "OK: %d colours, unique codes/names/values" % len(rows))
sys.exit(1 if err else 0)
