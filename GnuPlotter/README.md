# GnuPlotter.app (GNUstep)

A graphical front-end for **gnuplot**. You build plots with panels and
see a live preview, and you can still type any gnuplot command yourself.

    make && openapp ./GnuPlotter.app [files...]

Needs gnustep-gui and a `gnuplot` binary (`apt install gnuplot`, or
`gnuplot-nox`). Set a different binary in Preferences if needed. Files
can be GnuPlotter documents (`.gpproj`), gnuplot scripts (`.gp .plt
.gnuplot .gpi`) or data files (`.dat .csv .tsv`, any text table).

Each document window runs its own persistent gnuplot session. The GUI
generates a script from your settings (Script... shows it) and renders it
with `pngcairo` at the size of the preview.

## Window

* **Toolbar**: Plot (Ctrl-R), Auto replot, panel chooser (+ / - / Rename),
  Multiplot on/off and Layout..., Unzoom, Keep Zoom, Export..., Script...
* **Preview**: shows the mouse position in data coordinates (x/y, plus
  x2/y2 when they differ). Drag a rectangle to zoom, use the wheel to zoom,
  right-click to unzoom. Double-click drops a text label at that spot. On
  3D plots, drag to rotate the view; right-click resets it.
* **Console**: talks to the same gnuplot session (history with up/down).
  Output and errors (in red) from every plot appear here. `help topic`
  opens the help browser. `pause` is ignored.

## Tabs

* **Plot**: `plot` or `splot`, global ranges, and a list of plot elements:
  functions, data files, or datablocks. Each element can be switched on or
  off, duplicated, or reordered. Per element you can set iteration
  (`for [i=1:3]`), sampling range, `index`, `every`, `skip`, `using`,
  `smooth` (all modes), `matrix`/`nonuniform`/`sparse`, `binary` options,
  title (auto/custom/notitle/columnheader), `axes`, the plot style (every
  2D and 3D style: lines, points, error bars, boxes, candlesticks,
  filledcurves, histograms, image/rgbimage, labels, vectors, circles,
  ellipses, polygons, parallelaxes, spiderplot, pm3d, zerrorfill,
  isosurface, contourfill, ...), colour (rgb picker, palette, variable,
  linetype), linewidth, dashtype, point type/size/interval, linestyle,
  fill style, and free extra options. **Stats** runs `stats` on the
  selected data element.
* **Axes**: settings for x, y, z, x2, y2, cb and r/t/u/v ranges. Each
  axis has min/max, reverse, noextend, log base, time/date data, label
  (font, offset, rotation, colour), tics (on/off, mirror, in/out,
  increments, custom list, format, rotation, offset, font, scale,
  colour), minor tics, major and minor grid, zero axis, x2/y2 linking
  (`set link ... via ... inverse ...`), and an extra command field.
* **Style**: title; key (position, outside, box, horizontal, Left,
  reverse, opaque, title, font, max columns, samplen, spacing); grid layer
  and style, polar grid; border bits, colour and width; size
  ratio/square, size and origin, margins, background colour; default data
  and function styles, fill style, boxwidth, histogram style and gap,
  bars, point size, offsets, clip; polar, parametric and degrees modes;
  samples and isosamples; datafile separator, missing value, comment
  characters, column headers, timefmt, locale decimal sign; a block for
  line styles and line types; free extra commands.
* **3D**: view rotation (sliders or by dragging in the preview), scale,
  z scale, `view map`, `view equal xy/xyz`, xyplane, hidden3d, no
  surface, dgrid3d; pm3d (at, interpolate, implicit, extra); 13 palettes
  (gray, rainbow, ocean, hot, cubehelix, viridis, magma, inferno, jet,
  ...) plus negative and free palette options; colour box options;
  contours (base/surface/both, levels, smoothing, label format).
* **Objects**: labels, arrows (head styles), rectangles, circles (arc),
  ellipses (angle) and polygons, with colour, width, layer, fill, font,
  alignment and extra options.
* **Data**: inline datablocks (`$name << EOD`). You can create, import,
  rename, remove and export them, or "Plot it" in one click.
* **Fit**: model function, start values, data source, using, index, range,
  error mode (yerror/xyerror/zerror/errors), via, limit and max iterations.
  Run Fit shows each parameter with its error plus chi^2/ndf. "Add fitted
  curve" plots the model. The fit can be re-run on every plot so exported
  scripts are self-contained.
* **Script**: a preamble (variables, functions, macros, `set linetype`,
  ...) and an optional custom script that replaces the GUI-generated one.
  Opened `.gp` files land here. In custom scripts, `set terminal`,
  `set output` and `pause` lines are disabled; use Export instead.

## Multiplot

Every panel is a complete plot with its own settings. With Multiplot on,
all panels go on one page using `set multiplot layout rows,cols`. Layout
options are rows/columns, columnsfirst, upwards, scale, offset, margins,
spacing, title and font. "No layout" places panels by the origin and size
set on the Style tab.

## Output

* **Export...**: any terminal your gnuplot supports (the list comes from
  `GPVAL_TERMINALS`: pngcairo, pdfcairo, svg, epscairo, postscript, tikz,
  epslatex, cairolatex, gif (incl. `animate`), jpeg, webp, canvas, dumb,
  emf, ...), with size, font and free terminal options.
* **Save Generated Script...**: writes a standalone `.gp` file.
* **Print...**: prints a high-resolution render.
* **Open in gnuplot Window**: runs the plot in gnuplot's own interactive
  window (needs gnuplot-qt/x11/wx).
* **Plot > Interrupt / Restart gnuplot**: recovers a busy or stuck
  session. A warning appears if gnuplot hasn't answered for 20 s.

## Notes

* Console commands render into the preview at the preview size. The
  terminal is reset to the preview terminal before every command, so
  `set terminal dumb; plot sin(x)` only works on one line. Any GUI edit
  re-runs the generated script (which starts with `reset`).
* Relative data file names resolve against the directory of the opened
  project or script, or the working directory set in Preferences.
* `make SELFTEST=1` builds a development self-test; run it with
  `-GPSelfTest YES`.
