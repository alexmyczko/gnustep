# Painter.app

A pixel art and raster paint program for GNUstep. Palette work, grabbed
brushes, a magnifier split, dithered gradients, mirror drawing and the
classic PCX/GIF/BMP formats come from the GrafX2 school. Layers with blend
modes, selections, floating paste and filters come from GIMP. The panels
follow the NeXTSTEP inspector style: a slim Tool Palette, a Tool
Inspector and a Filter Inspector.

## Build & run

    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    make
    openapp ./Painter.app [images...]

`make selftest=yes` adds a scripted self-test (`Painter -PTSelfTest YES`).
It sends real mouse events to a canvas and covers every tool, undo/redo,
layers, floating selections, filters, the inspectors and all file formats
(73 checks).

## Windows

* **Image window**: a strip of buttons along the top (info, pixel grid,
  tile grid, magnifier split, layers) with the image description, the
  canvas, and the zoom popup and status line (position, colour under the
  cursor, selection) along the bottom. Zoom runs from 12.5% to 6400%.
  The pixel grid appears at 400% and up. The tile grid has a
  configurable size. **Magnifier Split** puts a second, independently
  zoomed view beside the main one. Its area is outlined in red, and `m`
  centres it on the cursor.
* **Tool Palette**: 14 tools plus the foreground/background well. The
  well's corners swap colours or reset them to black and white.
* **Tool Inspector**: a live preview of the brush or shape at pixel
  scale, plus Size, Fade (soft edge), Opacity, Density and Tolerance.
  Also shape (round, square, grabbed brush) and the common attributes
  (filled objects, contiguous fill, sample all layers, dithered or radial
  gradient, mirror X/Y). Controls that don't apply to the current tool
  are greyed out.
* **Palette**: up to 256 entries. Left click sets the foreground, right
  click the background, double-click edits an entry. Includes presets
  (Painter 256, EGA, greyscale, web-safe, RGB 3-3-2, green LCD, B&W).
  **Spread** makes a ramp between two entries (click one, shift-click the
  other). Also Add, Remove, Set to FG and Sort, and GIMP `.gpl` load/save
  (plain hex lists load too).
* **Layers**: visibility, name, opacity, blend mode (Normal, Multiply,
  Screen, Add, Darken, Lighten, Difference, Overlay), new, duplicate,
  delete, raise, lower and merge.
* **Filter Inspector**: one thumbnail button per filter, showing it
  applied to a sample swatch. Parameters, **Preview** on the real image,
  Reset and Apply. Covers invert, desaturate, brightness/contrast,
  hue/saturation, posterize, threshold, blur, sharpen, pixelate, outline,
  noise, reduce to palette (none, Floyd-Steinberg or Bayer dithering) and
  replace FG with BG. Filters act on the selection, or on the whole
  active layer when nothing is selected.

## Tools and keys

`n` pencil, `b` brush, `e` eraser, `a` airbrush, `l` line, `r` rectangle,
`o` ellipse, `f` fill, `g` gradient, `i` picker, `s` select, `v` move,
`h` hand, `z` zoom.

* Left button paints with the foreground colour, right button with the
  background colour.
* Ctrl-click picks a colour. Shift-click continues a line from the last
  point. Shift constrains lines to 45° and shapes to squares and circles.
* `[` `]` change the brush size, `x` swaps colours, `d` resets colours.
* `+` `-` zoom, `1` shows 100%, `0` fits the image. Ctrl+wheel zooms at
  the cursor. Space-drag or middle-drag pans.
* Arrow keys nudge the selection (shift moves 10 px), Return anchors a
  floating selection, Esc deselects and Delete clears.

A stroke paints each pixel at most once, so semi-transparent and soft
brushes don't build up where the stroke crosses itself. Painting is
clipped to the selection.

## Editing

Undo/redo snapshots the whole image (40 levels by default, set in
Preferences). Cut, copy and paste go through a floating selection: drag
it with Move, nudge it with the arrow keys, Return anchors it. Copy also
puts a TIFF on the pasteboard, and pasting from other apps works. Paste
as New Layer and Paste as New Image are also available.

Also included: Grab Brush (the selection becomes the brush; it can be
painted in its own colours or in FG), Crop to Selection, Crop to Content,
Canvas Size (with anchor), Scale (nearest or smooth), flips and
rotations, Flatten, Layer from Selection, Palette from Image (median
cut), and Image Info (colour count).

## Files

| Format   | Read | Write | Notes                                          |
|----------|------|-------|------------------------------------------------|
| .painter | yes  | yes   | native: layers, names, opacity, modes          |
| PNG      | yes  | yes   | RGBA                                           |
| GIF      | yes  | yes   | own LZW codec; 1-bit transparency; median cut over 256 colours; first frame |
| PCX      | yes  | yes   | own codec; 8-bit indexed (1/4/8/24-bit read)   |
| BMP      | yes  | yes   | own codec; 24/32-bit write; 1-32 bit and RLE8 read |
| WebP     | yes  | yes   | libwebp; lossless write, full alpha            |
| HEIC/HEIF| yes  | yes   | libheif, HEVC; lossy (q90), alpha kept         |
| AVIF     | yes  | yes   | libheif, AV1; lossy (q90), alpha kept          |
| TIFF     | yes  | yes   | RGBA                                           |
| JPEG     | yes  | yes   | flattened over white                           |

Saving to anything other than `.painter` writes the flattened image but
keeps the layers in the open window. **Export...** writes a flat copy
without changing the document's file.

## GNUstep notes

* GNUstep 0.32 can't write GIF or BMP and crashes encoding RGBA JPEG,
  hence the built-in codecs and the RGB conversion.
* The canvas renders the zoomed view itself (nearest neighbour), so
  pixels stay sharp whatever the backend's image interpolation does.
