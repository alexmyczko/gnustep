# DotStep — a Graphviz IDE for GNUstep

DotStep is a document-based GNUstep application for writing Graphviz DOT
graphs with a live, interactive preview.

## Build & run

    make                      # needs gnustep-make, libgnustep-gui-dev, graphviz
    ./DotStep.app/DotStep [file.gv ...]

The Graphviz *programs* are used (no -dev headers needed). `dot -Tjson`
output (xdot 1.7 drawing ops) is drawn natively by `GVGraph`.

## Features

* Syntax-highlighted DOT editor with undo, find panel, go-to-line, reindent,
  error-line highlighting, cursor position, external-change reload.
* Live rendering (debounced, background `NSTask`, cancellable) with every
  layout engine reported by `dot -K?` (dot, neato, fdp, sfdp, twopi, circo,
  osage, patchwork, nop, nop2) and an extra-arguments field.
* Native vector renderer for all xdot ops: ellipses, polygons, polylines,
  béziers, text with alignment/fonts, HTML font flags (bold, italic,
  underline, strike, sub/superscript, overline), linear & radial gradients,
  dashed/dotted/bold/setlinewidth/invis styles, images.
  Optional bitmap mode using Graphviz' own cairo PNG renderer.
* Zoom (buttons, field, Ctrl-wheel, fit, 1:1), panning, grid.
* Click to select nodes/edges/clusters, double-click jumps to source,
  "Show in Graph" for the identifier under the cursor, find node by
  name/label, tooltips, Alt-click opens URL/href.
* Graph editing from the view: double-click to add a node, Shift-drag to
  connect, drag to pin nodes in neato/fdp/nop (writes `pos="x,y!"`),
  Freeze Layout, Delete key, context menu with shapes/styles/colours/
  arrowheads/labels/rankdir/splines.
* Inspector: list of all objects and all their attributes (including
  layout output); edit any attribute — DotStep rewrites the DOT source.
* Attribute reference (all Graphviz attributes with types, defaults,
  descriptions, allowed values), galleries for node shapes, arrowheads,
  styles and X11 colours (click to insert), colour picker insertion,
  snippet templates (cluster, record, HTML table, rank=same, ...).
* Tools: tred, unflatten, acyclic, nop pretty-print, canonical form,
  ccomps/sccmap/bcomps (new document), gvpack, gc statistics, gvpr programs.
* Export to every `dot -T?` format, Copy Image / Copy SVG, Print.
* 15 bundled examples (Document ▸ New from Example).

## Source layout

| File | Purpose |
|------|---------|
| `GVGraph.[hm]`      | JSON/xdot model, colour & font mapping, native renderer, hit testing |
| `GVGraphView.[hm]`  | zoomable interactive view |
| `GVRenderer.[hm]`   | async/sync Graphviz tool runner |
| `GVSyntax.[hm]`     | DOT lexer: highlighting and source edits |
| `GVDocument.[hm]`   | document window, rendering, editing, tools, export |
| `GVPanels.[hm]`     | inspector, galleries, preferences |
| `GVAttributes.[hm]` | attribute reference data and panel |
| `AppController.[hm]`| menus, examples, about/help |
