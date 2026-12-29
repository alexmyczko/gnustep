#import "SSOCR.h"
#import "SSImage.h"
#import "SSLanguages.h"
/* capi.h uses a BOOL macro (int); keep it from replacing Objective-C's */
#define BOOL int
#include <tesseract/capi.h>
#undef BOOL
/* leptonica's allheaders.h defines a type named SEL, which clashes with
   Objective-C; declare the three functions used here instead */
extern struct Pix *pixRead(const char *filename);
extern void pixDestroy(struct Pix **ppix);
extern int pixSetResolution(struct Pix *pix, int xres, int yres);
#include <unistd.h>

static volatile int cancelGeneration = 0;

@implementation SSOCR

+ (NSString *) languageString: (NSDictionary *)s
{
  NSArray *want = [s objectForKey: @"languages"];
  NSArray *inst = [SSLanguages installedCodes];
  NSMutableArray *use = [NSMutableArray array];
  NSEnumerator *e = [want objectEnumerator];
  NSString *c;
  while ((c = [e nextObject]) != nil)
    if ([inst containsObject: c])
      [use addObject: c];
  if ([use count] == 0)
    {
      if ([inst containsObject: @"eng"])
        [use addObject: @"eng"];
      else if ([inst count])
        [use addObject: [inst objectAtIndex: 0]];
    }
  return [use componentsJoinedByString: @"+"];
}

+ (NSString *) tesseractVersion
{
  return [NSString stringWithUTF8String: TessVersion()];
}

static void applyVariables(TessBaseAPI *api, NSDictionary *s)
{
  NSString *vars = [s objectForKey: @"variables"];
  NSEnumerator *e = [[vars componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]) != nil)
    {
      NSRange sp;
      line = [line stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceCharacterSet]];
      if ([line length] == 0 || [line hasPrefix: @"#"])
        continue;
      sp = [line rangeOfCharacterFromSet:
                   [NSCharacterSet characterSetWithCharactersInString: @" \t="]];
      if (sp.location == NSNotFound)
        continue;
      TessBaseAPISetVariable(api,
        [[line substringToIndex: sp.location] UTF8String],
        [[[line substringFromIndex: NSMaxRange(sp)]
           stringByTrimmingCharactersInSet:
             [NSCharacterSet whitespaceCharacterSet]] UTF8String]);
    }
}

static TessBaseAPI *newAPI(NSDictionary *s, NSString **err)
{
  TessBaseAPI *api;
  NSString *langs = [SSOCR languageString: s];
  NSNumber *oem = [s objectForKey: @"oem"];
  NSNumber *psm = [s objectForKey: @"psm"];
  if ([langs length] == 0)
    {
      if (err)
        *err = @"No Tesseract language data is installed.\n"
               @"Install one, e.g.: apt install tesseract-ocr-eng";
      return NULL;
    }
  api = TessBaseAPICreate();
  if (TessBaseAPIInit2(api, [[SSLanguages tessdataDir] fileSystemRepresentation],
                       [langs UTF8String],
                       oem ? (TessOcrEngineMode)[oem intValue] : OEM_DEFAULT) != 0)
    {
      TessBaseAPIDelete(api);
      if (err)
        *err = [NSString stringWithFormat:
                  @"Tesseract could not load the languages %@", langs];
      return NULL;
    }
  TessBaseAPISetPageSegMode(api, psm ? (TessPageSegMode)[psm intValue]
                                     : PSM_AUTO);
  applyVariables(api, s);
  return api;
}

static NSString *takeText(char *t)
{
  NSString *s;
  if (t == NULL)
    return @"";
  s = [NSString stringWithUTF8String: t];
  TessDeleteText(t);
  return s ? s : @"";
}

static NSDictionary *recognizeWith(TessBaseAPI *api, NSBitmapImageRep *rep, int dpi)
{
  NSBitmapImageRep *n = SSNormalizeRep(rep);
  NSString *text, *hocr;
  int conf;
  TessBaseAPISetImage(api, [n bitmapData], [n pixelsWide], [n pixelsHigh],
                      [n samplesPerPixel], [n bytesPerRow]);
  TessBaseAPISetSourceResolution(api, dpi > 0 ? dpi : 300);
  text = takeText(TessBaseAPIGetUTF8Text(api));
  hocr = takeText(TessBaseAPIGetHOCRText(api, 0));
  conf = TessBaseAPIMeanTextConf(api);
  TessBaseAPIClear(api);
  return [NSDictionary dictionaryWithObjectsAndKeys:
           text, @"text", hocr, @"hocr",
           [NSNumber numberWithInt: conf], @"confidence", nil];
}

+ (NSDictionary *) recognize: (NSBitmapImageRep *)rep dpi: (int)dpi
                    settings: (NSDictionary *)s error: (NSString **)err
{
  TessBaseAPI *api = newAPI(s, err);
  NSDictionary *d;
  if (api == NULL)
    return nil;
  d = recognizeWith(api, rep, dpi);
  TessBaseAPIEnd(api);
  TessBaseAPIDelete(api);
  return d;
}

/* ------------------------------------------------------------------ */

+ (void) recognizeImages: (NSArray *)reps dpis: (NSArray *)dpis
                settings: (NSDictionary *)s
                  target: (id)t action: (SEL)a context: (id)c
{
  NSDictionary *job = [NSDictionary dictionaryWithObjectsAndKeys:
    reps, @"reps", dpis, @"dpis", s ? s : [NSDictionary dictionary], @"settings",
    t, @"target", NSStringFromSelector(a), @"action",
    c ? c : (id)[NSNull null], @"context",
    [NSNumber numberWithInt: cancelGeneration], @"gen", nil];
  [NSThread detachNewThreadSelector: @selector(jobThread:)
                           toTarget: self withObject: job];
}

+ (void) cancelAll
{
  cancelGeneration++;
}

+ (void) deliver: (NSArray *)a
{
  id t = [a objectAtIndex: 0];
  [t performSelector: NSSelectorFromString([a objectAtIndex: 1])
          withObject: [a objectAtIndex: 2]];
}

+ (void) jobThread: (NSDictionary *)job
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSArray *reps = [job objectForKey: @"reps"];
  NSArray *dpis = [job objectForKey: @"dpis"];
  id t = [job objectForKey: @"target"];
  NSString *act = [job objectForKey: @"action"];
  id ctx = [job objectForKey: @"context"];
  int gen = [[job objectForKey: @"gen"] intValue];
  NSString *err = nil;
  TessBaseAPI *api = newAPI([job objectForKey: @"settings"], &err);
  NSUInteger i, n = [reps count];

  for (i = 0; i < n && api && gen == cancelGeneration; i++)
    {
      NSAutoreleasePool *p2 = [NSAutoreleasePool new];
      NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:
        recognizeWith(api, [reps objectAtIndex: i],
                      [[dpis objectAtIndex: i] intValue])];
      [d setObject: [NSNumber numberWithUnsignedInt: i] forKey: @"index"];
      [d setObject: [NSNumber numberWithUnsignedInt: n] forKey: @"count"];
      [d setObject: ctx forKey: @"context"];
      [self performSelectorOnMainThread: @selector(deliver:)
                             withObject: [NSArray arrayWithObjects: t, act, d, nil]
                          waitUntilDone: NO];
      [p2 release];
    }
  if (api)
    {
      TessBaseAPIEnd(api);
      TessBaseAPIDelete(api);
    }
  {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [d setObject: [NSNumber numberWithBool: YES] forKey: @"done"];
    [d setObject: [NSNumber numberWithUnsignedInt: n] forKey: @"count"];
    [d setObject: ctx forKey: @"context"];
    if (err)
      [d setObject: err forKey: @"error"];
    if (gen != cancelGeneration)
      [d setObject: [NSNumber numberWithBool: YES] forKey: @"cancelled"];
    [self performSelectorOnMainThread: @selector(deliver:)
                           withObject: [NSArray arrayWithObjects: t, act, d, nil]
                        waitUntilDone: NO];
  }
  [pool release];
}

/* ------------------------------------------------------------------ */

+ (NSString *) writeSearchablePDF: (NSString *)path images: (NSArray *)reps
                             dpis: (NSArray *)dpis title: (NSString *)title
                         settings: (NSDictionary *)s jpeg: (BOOL)jpeg
                         progress: (id)t action: (SEL)a
{
  NSString *err = nil, *tmp, *base;
  NSFileManager *fm = [NSFileManager defaultManager];
  TessBaseAPI *api = newAPI(s, &err);
  TessResultRenderer *r;
  NSUInteger i;

  if (api == NULL)
    return err;
  tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"ScanStep-%d/pdf-%u",
              getpid(), (unsigned)[NSDate timeIntervalSinceReferenceDate]]];
  [fm createDirectoryAtPath: tmp withIntermediateDirectories: YES
                 attributes: nil error: NULL];
  base = [tmp stringByAppendingPathComponent: @"out"];
  r = TessPDFRendererCreate([base fileSystemRepresentation],
                            TessBaseAPIGetDatapath(api), 0);
  if (r == NULL || !TessResultRendererBeginDocument(r,
                       [(title ? title : @"ScanStep") UTF8String]))
    {
      if (r)
        TessDeleteResultRenderer(r);
      TessBaseAPIEnd(api);
      TessBaseAPIDelete(api);
      return @"Tesseract could not create the PDF renderer";
    }
  for (i = 0; i < [reps count] && err == nil; i++)
    {
      NSAutoreleasePool *p2 = [NSAutoreleasePool new];
      NSBitmapImageRep *rep = SSNormalizeRep([reps objectAtIndex: i]);
      int dpi = [[dpis objectAtIndex: i] intValue];
      BOOL useJpeg = jpeg;
      NSString *img = [tmp stringByAppendingPathComponent:
        [NSString stringWithFormat: @"page-%03u.%@", (unsigned)i + 1,
                  useJpeg ? @"jpg" : @"png"]];
      NSData *data = useJpeg ? SSJPEGData(rep, 0.85) : SSPNGData(rep);
      struct Pix *pix;
      if (![data writeToFile: img atomically: NO]
          || (pix = pixRead([img fileSystemRepresentation])) == NULL)
        err = @"Could not prepare a page image for Tesseract";
      else
        {
          pixSetResolution(pix, dpi, dpi);
          TessBaseAPISetInputName(api, [img fileSystemRepresentation]);
          if (!TessBaseAPIProcessPage(api, pix, (int)i,
                                      [img fileSystemRepresentation],
                                      NULL, 0, r))
            err = [NSString stringWithFormat: @"OCR failed on page %u",
                            (unsigned)i + 1];
          pixDestroy(&pix);
        }
      if (t && a)
        [t performSelectorOnMainThread: a
                            withObject: [NSNumber numberWithDouble:
                                          (i + 1.0) / [reps count]]
                         waitUntilDone: NO];
      [p2 release];
    }
  TessResultRendererEndDocument(r);
  TessDeleteResultRenderer(r);
  TessBaseAPIEnd(api);
  TessBaseAPIDelete(api);
  if (err == nil)
    {
      NSString *outv = [base stringByAppendingPathExtension: @"pdf"];
      [fm removeItemAtPath: path error: NULL];
      if (![fm moveItemAtPath: outv toPath: path error: NULL]
          && ![fm copyItemAtPath: outv toPath: path error: NULL])
        err = [NSString stringWithFormat: @"Could not write %@", path];
    }
  [fm removeItemAtPath: tmp error: NULL];
  return err;
}

@end
