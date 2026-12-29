/* BLFormats - foreign file formats: Markdown (native), plain/ASCII text
 * decoding and encoding, and Word / OpenDocument via an external
 * converter (LibreOffice headless, falling back to pandoc / antiword). */
#import <AppKit/AppKit.h>

/* text files: BOM / UTF-8 / Windows-1252 detection, CRLF -> LF */
NSString *BLDecodeText(NSData *data);
/* 7-bit ASCII, transliterating typographic characters and accents */
NSData *BLASCIIData(NSString *s);

/* Markdown (CommonMark subset: headings, emphasis, code, lists, quotes,
 * links, rules, <u>/<sub>/<sup>, page breaks) <-> BunchLetters styles */
NSAttributedString *BLAttributedStringFromMarkdown(NSString *md);
NSString *BLMarkdownFromAttributedString(NSAttributedString *as);

/* Convert a document with an external program.  fromExt/toExt are file
 * extensions ("docx", "odt", "doc", "rtf", "md", "txt").  Returns nil and
 * a message in *why on failure. */
NSData *BLConvertDocument(NSData *data, NSString *fromExt, NSString *toExt,
                          NSString **why);
/* replace page-break attachments by a marker that BLRTFPageBreaks turns
 * into \page in the RTF the writer produced */
NSAttributedString *BLMarkPageBreaks(NSAttributedString *as);
NSData *BLRTFPageBreaks(NSData *rtf);

/* GNUstep's RTF reader ignores \ucN (so \u233\'e9 gives two characters)
 * and \page; make the RTF of other programs digestible: drop the
 * fallback characters and turn \page / \pagebb into form feeds */
NSData *BLFixRTFForReading(NSData *rtf);

/* Word / OpenDocument import and export.  Import tries LibreOffice
 * (via RTF), then pandoc (via Markdown), then text extractors. */
NSAttributedString *BLImportOfficeDocument(NSData *data, NSString *ext,
                                           NSDictionary **docAttrs,
                                           NSString **why);
NSData *BLExportOfficeDocument(NSData *rtf, NSString *markdown,
                               NSString *ext, NSString **why);
