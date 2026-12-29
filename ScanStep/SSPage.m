#import "SSPage.h"
#import "SSImage.h"

@implementation SSPage

+ (SSPage *) pageWithImage: (NSBitmapImageRep *)rep dpi: (int)d
{
  SSPage *p = [[SSPage new] autorelease];
  [p setDpi: d > 0 ? d : (SSRepDPI(rep) > 0 ? SSRepDPI(rep) : 300)];
  [p setOriginal: rep];
  return p;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      confidence = -1;
      dpi = 300;
    }
  return self;
}

- (id) copyWithZone: (NSZone *)z
{
  SSPage *p = [[SSPage allocWithZone: z] init];
  p->original = [original retain];
  p->processed = [processed retain];
  p->text = [text copy];
  p->hocr = [hocr copy];
  p->dpi = dpi;
  p->confidence = confidence;
  p->thumb = [thumb retain];
  return p;
}

- (void) dealloc
{
  [original release];
  [processed release];
  [text release];
  [hocr release];
  [thumb release];
  [super dealloc];
}

- (NSBitmapImageRep *) original { return original; }
- (NSBitmapImageRep *) processed { return processed; }
- (NSBitmapImageRep *) image { return processed ? processed : original; }

- (void) setOriginal: (NSBitmapImageRep *)r
{
  r = SSNormalizeRep(r);
  SSRepSetDPI(r, dpi);
  ASSIGN(original, r);
  DESTROY(thumb);
}

- (void) setProcessed: (NSBitmapImageRep *)r
{
  if (r)
    {
      r = SSNormalizeRep(r);
      SSRepSetDPI(r, dpi);
    }
  ASSIGN(processed, r);
  DESTROY(thumb);
}

- (NSString *) text { return text ? text : @""; }
- (void) setText: (NSString *)t { ASSIGNCOPY(text, t); }
- (NSString *) hocr { return hocr; }
- (void) setHocr: (NSString *)h { ASSIGNCOPY(hocr, h); }
- (int) dpi { return dpi; }

- (void) setDpi: (int)d
{
  dpi = d > 0 ? d : 300;
  if (original)
    SSRepSetDPI(original, dpi);
  if (processed)
    SSRepSetDPI(processed, dpi);
}

- (int) confidence { return confidence; }
- (void) setConfidence: (int)c { confidence = c; }
- (BOOL) hasOCR { return confidence >= 0 || [text length] > 0; }

- (NSImage *) thumbnail
{
  if (thumb == nil && [self image])
    thumb = [SSThumbnail([self image], 96) retain];
  return thumb;
}

- (NSSize) pointSize
{
  NSBitmapImageRep *r = [self image];
  return NSMakeSize([r pixelsWide] * 72.0 / dpi, [r pixelsHigh] * 72.0 / dpi);
}

@end
