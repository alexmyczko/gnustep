#import "SSExport.h"
#import "SSDocument.h"
#import "SSPage.h"
#import "SSImage.h"
#import "SSOCR.h"
#import "SSOCRPanel.h"
#import "SSUtil.h"
#include <zlib.h>

NSString *SSExportWebPQuality = @"webpQuality";
NSString *SSExportWebPLossless = @"webpLossless";
NSString *SSExportPDFJPEG = @"pdfJPEG";
NSString *SSExportJPEGQuality = @"jpegQuality";
NSString *SSExportRTFDImages = @"rtfdImages";
NSString *SSExportTitle = @"title";
NSString *SSExportOCRSettings = @"ocr";

/* accessory view state (one export panel at a time) */
static NSSavePanel *savePanel = nil;
static NSPopUpButton *formatPopup, *pagesPopup;
static NSSlider *qualitySlider;
static NSTextField *qualityLabel;
static NSButton *losslessSwitch, *jpegSwitch, *imagesSwitch;

@implementation SSExport

+ (NSArray *) formatNames
{
  return [NSArray arrayWithObjects: @"PNG image", @"WebP image",
           @"PDF, searchable (image + OCR text)", @"PDF, image only",
           @"Plain text (TXT)", @"Rich text with images (RTFD)", nil];
}

+ (NSString *) extensionForFormat: (SSExportFormat)f
{
  switch (f)
    {
    case SSExportPNG: return @"png";
    case SSExportWebP: return @"webp";
    case SSExportPDFSearchable:
    case SSExportPDFImage: return @"pdf";
    case SSExportText: return @"txt";
    default: return @"rtfd";
    }
}

/* ------------------------------------------------------------------ */
/* image-only PDF                                                     */

static void appendStr(NSMutableData *d, NSString *s)
{
  [d appendData: [s dataUsingEncoding: NSISOLatin1StringEncoding]];
}

static NSString *pdfString(NSString *s)
{
  NSMutableString *m = [NSMutableString stringWithCapacity: [s length] + 2];
  NSUInteger i;
  [m appendString: @"("];
  for (i = 0; i < [s length]; i++)
    {
      unichar c = [s characterAtIndex: i];
      if (c == '(' || c == ')' || c == '\\')
        [m appendFormat: @"\\%C", c];
      else if (c >= 32 && c < 127)
        [m appendFormat: @"%C", c];
      else
        [m appendString: @"?"];
    }
  [m appendString: @")"];
  return m;
}

+ (NSData *) PDFWithImages: (NSArray *)reps dpis: (NSArray *)dpis
                      jpeg: (BOOL)jpeg quality: (float)q title: (NSString *)t
{
  NSMutableData *d = [NSMutableData data];
  NSMutableArray *offsets = [NSMutableArray array];
  NSMutableString *kids = [NSMutableString string];
  NSUInteger n = [reps count], i;
  unsigned long xref;
  int nobj = 3 + 3 * (int)n;     /* 1 catalog, 2 pages, 3 info, then 3/page */

#define OBJ() [offsets addObject: [NSNumber numberWithUnsignedLong: [d length]]]

  appendStr(d, @"%PDF-1.4\n");
  [d appendBytes: "%\xe2\xe3\xcf\xd3\n" length: 6];   /* binary marker */
  for (i = 0; i < n; i++)
    [kids appendFormat: @"%d 0 R ", 4 + 3 * (int)i];

  OBJ();
  appendStr(d, @"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");
  OBJ();
  appendStr(d, [NSString stringWithFormat:
    @"2 0 obj\n<< /Type /Pages /Kids [ %@] /Count %lu >>\nendobj\n",
    kids, (unsigned long)n]);
  OBJ();
  appendStr(d, [NSString stringWithFormat:
    @"3 0 obj\n<< /Producer (ScanStep) /Title %@ >>\nendobj\n",
    pdfString(t ? t : @"ScanStep")]);

  for (i = 0; i < n; i++)
    {
      NSAutoreleasePool *pool = [NSAutoreleasePool new];
      NSBitmapImageRep *r = SSNormalizeRep([reps objectAtIndex: i]);
      int dpi = [[dpis objectAtIndex: i] intValue];
      int w = [r pixelsWide], h = [r pixelsHigh];
      float pw = w * 72.0 / (dpi > 0 ? dpi : 300), ph = h * 72.0 / (dpi > 0 ? dpi : 300);
      int pageObj = 4 + 3 * (int)i, contObj = pageObj + 1, imgObj = pageObj + 2;
      NSString *content = [NSString stringWithFormat:
                             @"q %.2f 0 0 %.2f 0 0 cm /Im0 Do Q\n", pw, ph];
      NSData *img;
      NSString *cs, *filter;

      if (jpeg)
        {
          img = SSJPEGData(r, q);
          cs = @"/DeviceRGB";            /* SSJPEGData always writes RGB */
          filter = @"/DCTDecode";
        }
      else
        {
          uLongf len = compressBound((uLong)w * h * [r samplesPerPixel]);
          NSMutableData *z = [NSMutableData dataWithLength: len];
          compress2([z mutableBytes], &len, [r bitmapData],
                    (uLong)w * h * [r samplesPerPixel], 6);
          [z setLength: len];
          img = z;
          cs = SSRepIsColor(r) ? @"/DeviceRGB" : @"/DeviceGray";
          filter = @"/FlateDecode";
        }

      OBJ();
      appendStr(d, [NSString stringWithFormat:
        @"%d 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] "
        @"/Resources << /XObject << /Im0 %d 0 R >> >> /Contents %d 0 R >>\nendobj\n",
        pageObj, pw, ph, imgObj, contObj]);
      OBJ();
      appendStr(d, [NSString stringWithFormat:
        @"%d 0 obj\n<< /Length %lu >>\nstream\n%@endstream\nendobj\n",
        contObj, (unsigned long)[content length], content]);
      OBJ();
      appendStr(d, [NSString stringWithFormat:
        @"%d 0 obj\n<< /Type /XObject /Subtype /Image /Width %d /Height %d "
        @"/ColorSpace %@ /BitsPerComponent 8 /Filter %@ /Length %lu >>\nstream\n",
        imgObj, w, h, cs, filter, (unsigned long)[img length]]);
      [d appendData: img];
      appendStr(d, @"\nendstream\nendobj\n");
      [pool release];
    }

  xref = [d length];
  appendStr(d, [NSString stringWithFormat: @"xref\n0 %d\n0000000000 65535 f \n", nobj + 1]);
  for (i = 0; i < [offsets count]; i++)
    appendStr(d, [NSString stringWithFormat: @"%010lu 00000 n \n",
                           [[offsets objectAtIndex: i] unsignedLongValue]]);
  appendStr(d, [NSString stringWithFormat:
    @"trailer\n<< /Size %d /Root 1 0 R /Info 3 0 R >>\nstartxref\n%lu\n%%%%EOF\n",
    nobj + 1, xref]);
#undef OBJ
  return d;
}

/* ------------------------------------------------------------------ */

+ (NSString *) pathFor: (NSString *)path index: (NSUInteger)i count: (NSUInteger)n
{
  NSString *ext, *base;
  if (n <= 1)
    return path;
  ext = [path pathExtension];
  base = [path stringByDeletingPathExtension];
  return [[base stringByAppendingFormat: @"-%03u", (unsigned)i + 1]
           stringByAppendingPathExtension: ext];
}

+ (NSAttributedString *) attributedStringForPages: (NSArray *)pages
                                           images: (BOOL)withImages
{
  NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] init] autorelease];
  NSDictionary *attrs = [NSDictionary dictionaryWithObject:
                           [NSFont userFontOfSize: 12] forKey: NSFontAttributeName];
  NSUInteger i;
  for (i = 0; i < [pages count]; i++)
    {
      SSPage *p = [pages objectAtIndex: i];
      if (i > 0)
        [s appendAttributedString: [[[NSAttributedString alloc]
                                      initWithString: @"\n\f\n" attributes: attrs]
                                     autorelease]];
      if (withImages)
        {
          NSFileWrapper *fw = [[[NSFileWrapper alloc] initRegularFileWithContents:
                                  SSPNGData([p image])] autorelease];
          NSTextAttachment *att;
          NSSize sz = [p pointSize];
          id cell;
          [fw setPreferredFilename: [NSString stringWithFormat: @"page-%03u.png",
                                              (unsigned)i + 1]];
          att = [[[NSTextAttachment alloc] initWithFileWrapper: fw] autorelease];
          cell = [att attachmentCell];
          /* show the page at its physical size, at most 6.5 inch wide */
          if (sz.width > 468)
            sz = NSMakeSize(468, sz.height * 468 / sz.width);
          if ([cell respondsToSelector: @selector(image)] && [cell image])
            {
              [[cell image] setScalesWhenResized: YES];
              [[cell image] setSize: sz];
            }
          [s appendAttributedString:
               [NSAttributedString attributedStringWithAttachment: att]];
          [s appendAttributedString: [[[NSAttributedString alloc]
                                        initWithString: @"\n" attributes: attrs]
                                       autorelease]];
        }
      [s appendAttributedString: [[[NSAttributedString alloc]
                                    initWithString: [p text] attributes: attrs]
                                   autorelease]];
    }
  return s;
}

+ (NSString *) exportPages: (NSArray *)pages format: (SSExportFormat)f
                    toPath: (NSString *)path options: (NSDictionary *)o
{
  NSUInteger i, n = [pages count];
  NSMutableArray *reps = [NSMutableArray array], *dpis = [NSMutableArray array];
  NSFileManager *fm = [NSFileManager defaultManager];

  if (n == 0)
    return @"Nothing to export";
  for (i = 0; i < n; i++)
    {
      [reps addObject: [[pages objectAtIndex: i] image]];
      [dpis addObject: [NSNumber numberWithInt: [[pages objectAtIndex: i] dpi]]];
    }
  switch (f)
    {
    case SSExportPNG:
    case SSExportWebP:
      for (i = 0; i < n; i++)
        {
          NSData *d;
          NSString *p = [self pathFor: path index: i count: n];
          if (f == SSExportPNG)
            d = SSPNGData([reps objectAtIndex: i]);
          else
            d = SSWebPData([reps objectAtIndex: i],
                           [o objectForKey: SSExportWebPQuality]
                             ? [[o objectForKey: SSExportWebPQuality] floatValue] : 85,
                           [[o objectForKey: SSExportWebPLossless] boolValue]);
          if (d == nil || ![d writeToFile: p atomically: YES])
            return [NSString stringWithFormat: @"Could not write %@", p];
        }
      return nil;

    case SSExportPDFImage:
      {
        float q = [o objectForKey: SSExportJPEGQuality]
          ? [[o objectForKey: SSExportJPEGQuality] floatValue] : 0.85;
        NSData *d = [self PDFWithImages: reps dpis: dpis
                                   jpeg: [[o objectForKey: SSExportPDFJPEG] boolValue]
                                quality: q title: [o objectForKey: SSExportTitle]];
        if (![d writeToFile: path atomically: YES])
          return [NSString stringWithFormat: @"Could not write %@", path];
        return nil;
      }

    case SSExportPDFSearchable:
      return [SSOCR writeSearchablePDF: path images: reps dpis: dpis
                                 title: [o objectForKey: SSExportTitle]
                              settings: [o objectForKey: SSExportOCRSettings]
                                  jpeg: [[o objectForKey: SSExportPDFJPEG] boolValue]
                              progress: nil action: NULL];

    case SSExportText:
      {
        NSMutableArray *t = [NSMutableArray array];
        NSString *s;
        for (i = 0; i < n; i++)
          [t addObject: [[pages objectAtIndex: i] text]];
        /* form feed between pages, like tesseract's own text output */
        s = [t componentsJoinedByString: @"\f"];
        if (![s writeToFile: path atomically: YES encoding: NSUTF8StringEncoding
                      error: NULL])
          return [NSString stringWithFormat: @"Could not write %@", path];
        return nil;
      }

    case SSExportRTFD:
      {
        BOOL imgs = [o objectForKey: SSExportRTFDImages]
          ? [[o objectForKey: SSExportRTFDImages] boolValue] : YES;
        NSAttributedString *s = [self attributedStringForPages: pages images: imgs];
        NSFileWrapper *w = [s RTFDFileWrapperFromRange: NSMakeRange(0, [s length])
                                    documentAttributes: [NSDictionary dictionary]];
        if ([fm fileExistsAtPath: path])
          [fm removeItemAtPath: path error: NULL];
        if (w == nil || ![w writeToFile: path atomically: NO updateFilenames: NO])
          return [NSString stringWithFormat: @"Could not write %@", path];
        return nil;
      }
    }
  return @"Unknown format";
}

/* ------------------------------------------------------------------ */
/* save panel                                                         */

+ (void) formatChanged: (id)sender
{
  SSExportFormat f = (SSExportFormat)[formatPopup indexOfSelectedItem];
  [savePanel setRequiredFileType: [self extensionForFormat: f]];
  [qualitySlider setEnabled: f == SSExportWebP
                   ? [losslessSwitch state] != NSOnState
                   : ((f == SSExportPDFImage || f == SSExportPDFSearchable)
                      && [jpegSwitch state] == NSOnState)];
  [losslessSwitch setEnabled: f == SSExportWebP];
  [jpegSwitch setEnabled: f == SSExportPDFImage || f == SSExportPDFSearchable];
  [imagesSwitch setEnabled: f == SSExportRTFD];
  [qualityLabel setStringValue: [NSString stringWithFormat: @"Quality %d",
                                          (int)[qualitySlider intValue]]];
  [[NSUserDefaults standardUserDefaults] setInteger: f forKey: @"SSExportFormat"];
}

+ (NSView *) accessory
{
  SSFlippedView *v = [[[SSFlippedView alloc]
                        initWithFrame: NSMakeRect(0, 0, 440, 104)] autorelease];
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  SSLabel(v, @"Format:", NSMakeRect(8, 8, 56, 18));
  formatPopup = SSPopup(v, [self formatNames], NSMakeRect(66, 4, 260, 24), self,
                        @selector(formatChanged:));
  [formatPopup selectItemAtIndex: [d integerForKey: @"SSExportFormat"]];
  pagesPopup = SSPopup(v, [NSArray arrayWithObjects: @"All pages", @"Current page", nil],
                       NSMakeRect(332, 4, 104, 24), nil, NULL);
  qualityLabel = SSSmallLabel(v, @"Quality", NSMakeRect(8, 40, 64, 14));
  qualitySlider = SSSlider(v, NSMakeRect(74, 38, 150, 18), 10, 100,
                           [d objectForKey: @"SSExportQuality"]
                             ? [d integerForKey: @"SSExportQuality"] : 85,
                           self, @selector(formatChanged:));
  losslessSwitch = SSSwitch(v, @"WebP lossless", NSMakeRect(232, 36, 200, 20), self,
                            @selector(formatChanged:));
  jpegSwitch = SSSwitch(v, @"PDF: JPEG pages (smaller)", NSMakeRect(8, 62, 210, 20), self,
                        @selector(formatChanged:));
  [jpegSwitch setState: [d boolForKey: @"SSExportPDFJPEG"] ? NSOnState : NSOffState];
  imagesSwitch = SSSwitch(v, @"RTFD: include page images", NSMakeRect(232, 62, 200, 20),
                          self, @selector(formatChanged:));
  [imagesSwitch setState: [d objectForKey: @"SSExportRTFDImages"]
                  ? ([d boolForKey: @"SSExportRTFDImages"] ? NSOnState : NSOffState)
                  : NSOnState];
  [losslessSwitch setState: [d boolForKey: @"SSExportWebPLossless"] ? NSOnState : NSOffState];
  return v;
}

+ (void) backgroundExport: (NSDictionary *)job
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSString *err = [self exportPages: [job objectForKey: @"pages"]
                             format: [[job objectForKey: @"format"] intValue]
                             toPath: [job objectForKey: @"path"]
                            options: [job objectForKey: @"options"]];
  [self performSelectorOnMainThread: @selector(exportFinished:)
                         withObject: [NSArray arrayWithObjects:
                                        [job objectForKey: @"path"],
                                        err ? err : (id)[NSNull null], nil]
                      waitUntilDone: NO];
  [pool release];
}

+ (void) exportFinished: (NSArray *)a
{
  id err = [a objectAtIndex: 1];
  if (err != [NSNull null])
    SSAlert(@"Export", err);
  else
    NSLog(@"exported %@", [a objectAtIndex: 0]);
}

+ (void) runForDocument: (SSDocument *)doc
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSString *name = [[[doc displayName] lastPathComponent] stringByDeletingPathExtension];
  NSArray *pages;
  SSExportFormat f;
  NSMutableDictionary *o;
  NSString *path;
  NSInteger res;

  savePanel = [NSSavePanel savePanel];
  [savePanel setTitle: @"Export"];
  [savePanel setAccessoryView: [self accessory]];
  [self formatChanged: nil];
  res = [savePanel runModalForDirectory: [d stringForKey: @"SSExportDirectory"]
                                   file: name];
  if (res != NSOKButton)
    {
      savePanel = nil;
      return;
    }
  path = [savePanel filename];
  f = (SSExportFormat)[formatPopup indexOfSelectedItem];
  if (![[path pathExtension] isEqual: [self extensionForFormat: f]])
    path = [path stringByAppendingPathExtension: [self extensionForFormat: f]];
  pages = [pagesPopup indexOfSelectedItem] == 1 && [doc currentPage]
    ? [NSArray arrayWithObject: [doc currentPage]] : [doc pages];
  o = [NSMutableDictionary dictionary];
  [o setObject: [NSNumber numberWithFloat: [qualitySlider floatValue]]
        forKey: SSExportWebPQuality];
  [o setObject: [NSNumber numberWithFloat: [qualitySlider floatValue] / 100.0]
        forKey: SSExportJPEGQuality];
  [o setObject: [NSNumber numberWithBool: [losslessSwitch state] == NSOnState]
        forKey: SSExportWebPLossless];
  [o setObject: [NSNumber numberWithBool: [jpegSwitch state] == NSOnState]
        forKey: SSExportPDFJPEG];
  [o setObject: [NSNumber numberWithBool: [imagesSwitch state] == NSOnState]
        forKey: SSExportRTFDImages];
  [o setObject: name ? name : @"ScanStep" forKey: SSExportTitle];
  [o setObject: [[SSOCRPanel shared] settings] forKey: SSExportOCRSettings];

  [d setObject: [path stringByDeletingLastPathComponent] forKey: @"SSExportDirectory"];
  [d setInteger: [qualitySlider intValue] forKey: @"SSExportQuality"];
  [d setBool: [losslessSwitch state] == NSOnState forKey: @"SSExportWebPLossless"];
  [d setBool: [jpegSwitch state] == NSOnState forKey: @"SSExportPDFJPEG"];
  [d setBool: [imagesSwitch state] == NSOnState forKey: @"SSExportRTFDImages"];
  savePanel = nil;

  if (f == SSExportPDFSearchable)
    {
      /* OCR of every page takes a while: do it in the background */
      [NSThread detachNewThreadSelector: @selector(backgroundExport:) toTarget: self
                             withObject: [NSDictionary dictionaryWithObjectsAndKeys:
                                           [[pages copy] autorelease], @"pages",
                                           [NSNumber numberWithInt: f], @"format",
                                           path, @"path", o, @"options", nil]];
      return;
    }
  {
    NSString *err = [self exportPages: pages format: f toPath: path options: o];
    if (err)
      SSAlert(@"Export", err);
  }
}

@end
