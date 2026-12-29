# GMTMap.app

A GNUstep front-end for the [Generic Mapping Tools](https://www.generic-mapping-tools.org/)
(GMT 6). You design a map in a tabbed inspector, GMTMap writes a GMT
modern-mode shell script, runs it in the background and shows the result in
a live preview.

## Requirements

* GNUstep (base + gui + make)
* GMT 6 with coastline/border data: `sudo apt install gmt gmt-gshhg gmt-dcw`
* Internet access the first time you use Earth relief or imagery. GMT
  downloads these remote datasets and caches them in `~/.gmt`.

## Build & run

    make
    openapp ./GMTMap.app            # or: openapp ./GMTMap.app mymap.gmtmap

## Features

* **Map** tab: region presets (World, globes, Europe, Japan, polar caps, ...),
  W/E/S/N, 19 projections (Mercator, Robinson, Winkel Tripel, orthographic,
  Lambert conic, Albers, stereographic, ...), width, frame style, title.
* **Coast** tab: GSHHG coastlines with resolution and minimum area,
  land/ocean/lake fills, shoreline pen, national and state borders, rivers.
* **Relief** tab: `@earth_relief` topography with any built-in CPT, hill
  shading and colour bar; `@earth_day` (Blue Marble) and `@earth_night`
  imagery; or your own grid file.
* **Data** tab: plot lon/lat table files as symbols, lines or polygons,
  with fill, outline and legend entries.
* **Labels** tab: an editable table of text labels with optional markers.
* **Decor** tab: scale bar, compass rose, preview resolution.
* Changes re-render automatically after a short pause. "Render
  automatically" can be switched off, and Stop cancels a running job.
* **Script** panel (⌘2): the generated script. Edit it by hand and
  press *Run This Script*; *Regenerate* returns to the inspector's version.
* **Console** panel (⌘3): GMT's messages; it opens by itself on errors.
* **Export** (⌘E) to PDF, EPS, PNG, JPEG or TIFF (300 dpi), and *Save
  Script...* gives you a standalone `.sh` that reproduces the map.
* Maps are saved as `.gmtmap` property lists (⌘S / ⌘O).

## Source layout

| File | Purpose |
|------|---------|
| `MapScript.m` | settings dictionary → GMT script; projection/preset tables |
| `GMTRunner.m` | runs scripts asynchronously with `/bin/sh`, streams output, cancels |
| `AppController.m` | window, menus, preview, documents, export, Script/Console panels |
| `AppController+Inspector.m` | the six inspector tabs and their bindings |
| `UIUtil.m` | small view-building helpers |

## Notes

On tiling Wayland compositors such as Hyprland, GNUstep windows get tiled
like any other window. The preview copes with this (it is laid out by hand),
but the fixed-width inspector needs about 800×640 px. A float rule helps:

    windowrulev2 = float, class:^(GNUstep)$
