# ScanStep.app

A GNUstep scanner application in the spirit of NeXTSTEP's ScanOmatic.
It scans through **SANE**, cleans up pages with **unpaper** (every
option is available), and recognises text with **Tesseract**. Documents
have several pages. You can export them as PNG, WebP, searchable or
image-only PDF, plain text, or RTFD (text with the page images).

## Requirements

    apt install gnustep-devel libsane-dev libtesseract-dev libleptonica-dev \
                libwebp-dev zlib1g-dev unpaper tesseract-ocr-eng

You can add more OCR languages later. The OCR panel lists every
`tesseract-ocr-*` package Debian has, and shows the `apt install` line
for any that are missing. ScanStep never installs anything itself.

## Build & run

    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    make
    openapp ./ScanStep.app [documents.scanstep...]

`make icons` redraws `ScanStep.tiff` and `ScanStepDoc.tiff`. The artwork
is drawn in code, in `SSIcons.m`.

`make selftest=yes` adds a scripted self-test. It runs against the SANE
`test` backend, so you don't need a real scanner:

    mkdir -p /tmp/ss-sane && echo test > /tmp/ss-sane/dll.conf
    SANE_CONFIG_DIR=/tmp/ss-sane ./ScanStep.app/ScanStep -SSSelfTest YES

It covers device discovery, all SANE option types, preview, scan and
feeder batches, every unpaper option against the real binary, OCR, all
export formats, save/reopen and undo. Add `-SSSelfTestStay YES` to keep
the windows open afterwards. Set `SS_TRACE=1` to get a backtrace on a
crash.

## Windows

* **Scanner** (Scan > Scanner Window, `Cmd-1`). It holds:
  * the device list (*Refresh* searches again);
  * a preview bed with cm/mm/inch rulers, where you drag to select the
    scan area;
  * *Info* (estimated data size, preview resolution);
  * *Size & Position* (unit, paper presets, X/Y/width/height);
  * Mode, Depth, Resolution (list, or type any value) and Source;
  * *Preview*, and *Scan* (which turns into *Stop* while scanning).

  *Scan into* chooses the front document or a new one. *All pages from
  the feeder* keeps scanning until the ADF is empty.
* **Scanner Options** (`Cmd-O`). This panel shows **every option the
  backend reports**, built at runtime from the SANE option descriptors.
  There is one tab per option group. The control depends on the option
  type and constraint: switch, slider and field, popup, text field,
  button, or comma-separated arrays. Inactive options are greyed out.
  *Show advanced options* reveals `SANE_CAP_ADVANCED` ones. Options the
  backend can set itself get an *Auto* button. When the backend asks for
  a reload, the panel is rebuilt. Settings are remembered per device.
* **Document**. On the left is a strip of page thumbnails: click to
  select, drag to reorder. `•` marks a processed page, `T` a page with
  text. In the middle is the page (*Fit width* or 25-200 %). On the
  right is the editable OCR text of the page.
* **Filter** (Tools > Filter, `Cmd-F`). This is unpaper. The icon tabs
  are Sheet, Pre, Post, Black filter, Noise/Blur/Gray, Mask, Deskew and
  Border/Wipe. They hold **all 89 options of unpaper 7**, each with its
  format and default shown and the man page text as a tooltip. Popups
  start at *(default)*; empty fields are left out. Fields that may
  repeat take several values separated by `;`, e.g.
  `0,0,10,10; 20,20,30,30`. Each `--no-…` switch takes an optional
  sheet range. The panel also has:
  * the resulting command line, which you can copy;
  * unpaper's log;
  * presets: built-in, or save your own;
  * *Preview* (shows the result on the current page without keeping it),
    *Apply* and *Apply to All*;
  * *Run on every new scan*.

  unpaper runs on the original scan, so you can try settings again and
  again. *Page > Revert to Original* drops the result. *Apply to All*
  runs one batch, so sheet ranges, `--layout double --output-pages 2`
  (splitting a book scan into two pages) and `--input-pages 2` behave as
  they do on the command line.
* **OCR** (`Cmd-T`). It holds:
  * the languages: all installed traineddata, plus every language and
    script package Debian has (from `apt-cache search`), with a filter
    field. Several can be ticked, e.g. `eng+deu`. Ticked languages that
    aren't installed are skipped, and the panel shows the
    `apt install tesseract-ocr-…` command to copy;
  * page segmentation mode and engine mode;
  * free Tesseract variables (`name value` per line);
  * *OCR every new page automatically*.

## Menus and keys

| Menu | Items |
|------|-------|
| Document | New `n`, Open `o`, Save `s`, Save As `S`, Import Images `i`, Export `e`, Revert, Close `w` |
| Scan | Scanner Window `1`, Scanner Options `O`, Preview `p`, Scan `r`, Scan All from Feeder `R`, Stop `.`, Find Scanners |
| Page | Previous `[`, Next `]`, Move Up `{`, Move Down `}`, Rotate Left `l` / Right `L`, Resolution, Revert to Original, Delete Page |
| Tools | Filter `F`, Clean Up Page `u`, Clean Up All `U`, Preview Clean Up, End Preview, OCR Settings `T`, OCR Page `t`, OCR All Pages `k` |

Page operations can be undone. Copy puts the page image (TIFF) and its
text on the pasteboard. Paste adds a pasteboard image as a new page.

## Files

| Format | Notes |
|--------|-------|
| `.scanstep` | Native document: a directory with `Info.plist`, plus `page-NNN-orig.png`, `-proc.png`, `.txt` and `.hocr` for each page |
| PNG / WebP | One file per page (`name-001.png`, ...). WebP can be lossy (with a quality setting) or lossless |
| PDF, searchable | Tesseract's PDF renderer: the page image with an invisible text layer. Pages are lossless, or JPEG if you choose |
| PDF, image only | ScanStep's own small PDF writer. Pages are Flate (lossless) or JPEG, sized from the page dpi |
| TXT | The text of all pages, separated by form feeds (as `tesseract` does) |
| RTFD | Each page's image (scaled to its physical size) followed by its text. Opens in TextEdit/Ink |

Import Images reads PNG, JPEG, TIFF (including multi-page), WebP,
PNM/PBM/PGM/PPM, BMP and GIF.

## GNUstep notes

* GCC Objective-C treats `out` as a keyword; don't use it as a variable
  name.
* leptonica's `allheaders.h` defines a type called `SEL`, and
  tesseract's `capi.h` defines a `BOOL` macro. `SSOCR.m` declares the
  three leptonica functions it needs itself, and wraps the `capi.h`
  include in `#define BOOL int` / `#undef BOOL`.
* `NSTabView` keeps a stale pointer when you remove the selected item.
  The options panel therefore replaces the whole tab view when it
  rebuilds.
* NSBox content views are not flipped. The scanner window gives its
  boxes flipped content views.
* SANE option values are read and written on the main thread only.
  Scanning runs on a worker thread, and so does Tesseract (one handle
  per job).

## Source layout

| File | Purpose |
|------|---------|
| `SSSane` | SANE wrapper: devices, option descriptors, get/set, threaded scan (1/8/16 bit, gray/RGB/three-pass, ADF) |
| `SSScanWindow`, `SSOptionsPanel` | Scanner window and the generated options panel |
| `SSDocument`, `SSPage`, `SSPageViews` | Multi-page document, page model, thumbnail strip and page view |
| `SSUnpaper`, `SSFilterPanel` | unpaper option table, argv builder, batch runner; Filter panel |
| `SSOCR`, `SSLanguages`, `SSOCRPanel` | Tesseract C API, language discovery, OCR panel |
| `SSExport` | Export formats and the export panel |
| `SSImage` | Bitmap helpers: normalise, PNM, PNG/JPEG/WebP, rotate, thumbnails |
| `SSTask`, `SSUtil`, `SSDialog`, `SSIcons` | Process runner, UI builders, artwork |
