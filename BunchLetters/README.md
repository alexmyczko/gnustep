# BunchLetters.app

A page-oriented word processor for GNUstep, modelled on NeXTSTEP's
OpenWrite (with a Cedar Word-style menu structure).

## Build & run

    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    make
    openapp ./BunchLetters.app          # or ./BunchLetters.app/BunchLetters [file]

`make selftest=yes` adds a scripted self-test (`BunchLetters -BLSelfTest YES`)
that exercises styles, tool box objects, page breaks, page-number fields,
header/footer, RTFD save/reopen, panels, Go to and Display toggles;
`BunchLetters -BLFormatTest YES` round-trips Markdown, ODT, DOCX, ASCII,
RTF and DOC through /tmp/bltest/fmt.

## Features

* Document windows show real pages (text flows from page to page), a
  formatting bar (style, font family, size, alignment, line spacing,
  B/I/U, sub/superscript, markers), ruler, "Page n of m" navigation and zoom.
* Named paragraph styles (Normal, Title, Heading 1-3, Body Indent, Bullet,
  Quotation, Code, Caption); Format > Change Style... redefines a style from
  the selection and restyles every paragraph using it.
* Insert: page breaks, date/time (several formats), live page-number fields
  (1/a/A/i/I; current/first/last page, page count), images, tab tables,
  symbols; Tool Box with gradient banner, random-colour stripe and rule
  objects (in the spirit of OpenWrite's PostScript objects).
* Display: ruler, formatting bar, header & footer (#p #n #d #t, not on first
  page, odd/even mirroring), crop/page-break markers, statistics.
* Go to: start/end of text, start of page, next page, page..., paragraph,
  line and word movement.
* Inspector: Paragraph (alignment, spacing, indents in pt/cm/in),
  Character (family, size, traits, baseline, colours), Tabs, Statistics.
* Document Layout: paper size/orientation, margins, units.
* Preferences: Launch, Misc, Undo/Redo, Fonts, Autosave.
* Files: RTFD (native, keeps graphics, fields and header/footer), RTF,
  plain text (page breaks as form feeds). Printing prints page by page.
* Markdown (.md, read & write, built in): headings (setext `===` = Title,
  `#`..`###` = Heading 1-3), bold/italic/strike, `code`, fenced/indented
  code (Code style), bullet & numbered lists, block quotes, links,
  `<u>`/`<sub>`/`<sup>`, page breaks as
  `<div style="page-break-after: always;"></div>` (`\newpage` also read).
  Images, fonts and header/footer are not stored.
* Plain text is read as UTF-8/UTF-16 (BOM) or Windows-1252, any line
  endings; "ASCII Text" saves 7-bit ASCII, transliterating quotes, dashes,
  accents etc.
* Word (.docx, .doc), OpenDocument / LibreOffice Writer (.odt), read &
  write; OpenOffice.org 1.x (.sxw) and WordPerfect (.wpd) read only.
  These go through LibreOffice (`soffice --headless`, own profile in
  ~/GNUstep/Library/BunchLetters/LibreOffice). Without LibreOffice,
  pandoc handles .docx/.odt (via Markdown, so styles map onto
  BunchLetters styles) and antiword/catdoc extract text from .doc.

## GNUstep notes

* GNUstep's RTF writer emits `\ri` and attachment attributes incorrectly;
  BunchLetters works around both when saving and repairs affected files
  when loading.
* GNUstep's RTF reader ignores `\ucN` (Unicode characters from Word or
  LibreOffice came out doubled) and `\page`; BunchLetters fixes such RTF
  before reading it, so page breaks survive too.
* `+[NSPrintInfo sizeForPaperName:]` can take seconds; paper sizes are
  cached.
* GNUstep 0.32's typesetter ignores paragraph "space before/after"; the
  values are kept and saved, so other RTF readers show them.
