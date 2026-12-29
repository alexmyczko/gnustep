# Resound.app (GNUstep)

A from-scratch GNUstep recreation of Sean Luke's **Resound 2.5**, "A Modular
Sound Editor" for NeXTSTEP/OPENSTEP.

    make && openapp ./Resound.app [sound files...]

Needs gnustep-gui and ALSA (`libasound2-dev`).

* **Sound windows**: min/max or oscilloscopic waveform, one lane per channel,
  sample ruler (minor/major ticks), zero line, amplitude grid, zoom from the
  whole sound down to 32 pixels per sample. Click/drag to select, shift-click
  extends, double-click selects all. Keys: space = play/stop, `+`/`-`/`0` =
  zoom in/out/fit, arrows move the cursor (shift extends), Delete removes the
  selection.
* **Console**: level meter with peak hold, position (samples/seconds,
  editable), Record / Play / Stop / Pause.
* **Record Format**: data format, sampling rate (presets or user defined),
  left/right/both input gain, mono/stereo, microphone/line (best effort via
  the ALSA mixer), maximum recording length. Recordings open as new windows.
* **Sound Inspector**: format (changeable, used when saving), rate, channels,
  length; selection start/end/length, peak and RMS.
* **Preferences**: display defaults for new windows, zoom at open, tick
  spacing, amplitude spacing, action on open, auto-scroll while playing.
* **Edit**: undo/redo (20 levels), cut/copy/paste between sounds (channel
  count and rate are converted), delete, crop, select all/none.
* **Modules**: amplify, normalize, fade in/out, reverse, invert, silence,
  remove DC offset, echo, insert silence, generate tone, change sampling rate,
  mix to mono, make stereo, swap channels. They act on the selection, or on the
  whole sound when nothing is selected.
* **Files**: NeXT/Sun `.snd`/`.au`, WAVE and AIFF/AIFC; mu-law, A-law,
  8/16/24/32-bit linear, 32/64-bit float. Output type follows the extension.
