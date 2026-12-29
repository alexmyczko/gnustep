/* SSPage - one page of a ScanStep document */
#import <AppKit/AppKit.h>

@interface SSPage : NSObject <NSCopying>
{
  NSBitmapImageRep *original;   /* as scanned / imported */
  NSBitmapImageRep *processed;  /* unpaper / rotate result, nil = none */
  NSString *text;               /* OCR text (user editable) */
  NSString *hocr;               /* Tesseract hOCR of the last OCR run */
  int dpi;
  int confidence;               /* mean OCR confidence, -1 = no OCR */
  NSImage *thumb;
}
+ (SSPage *) pageWithImage: (NSBitmapImageRep *)rep dpi: (int)dpi;

- (NSBitmapImageRep *) original;
- (NSBitmapImageRep *) processed;
- (NSBitmapImageRep *) image;            /* processed if any, else original */
- (void) setOriginal: (NSBitmapImageRep *)r;
- (void) setProcessed: (NSBitmapImageRep *)r;
- (NSString *) text;
- (void) setText: (NSString *)t;
- (NSString *) hocr;
- (void) setHocr: (NSString *)h;
- (int) dpi;
- (void) setDpi: (int)d;
- (int) confidence;
- (void) setConfidence: (int)c;
- (BOOL) hasOCR;
- (NSImage *) thumbnail;
- (NSSize) pointSize;                    /* physical size in 1/72 inch */
@end
