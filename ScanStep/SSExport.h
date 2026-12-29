/* SSExport - PNG, WebP, PDF (searchable or image only), TXT, RTFD */
#import <AppKit/AppKit.h>

@class SSDocument;

typedef enum {
  SSExportPNG = 0,
  SSExportWebP,
  SSExportPDFSearchable,
  SSExportPDFImage,
  SSExportText,
  SSExportRTFD
} SSExportFormat;

/* option keys */
extern NSString *SSExportWebPQuality;     /* NSNumber 0..100 */
extern NSString *SSExportWebPLossless;    /* NSNumber BOOL */
extern NSString *SSExportPDFJPEG;         /* NSNumber BOOL: JPEG pages */
extern NSString *SSExportJPEGQuality;     /* NSNumber 0..1 */
extern NSString *SSExportRTFDImages;      /* NSNumber BOOL */
extern NSString *SSExportTitle;           /* NSString */
extern NSString *SSExportOCRSettings;     /* NSDictionary for SSOCR */

@interface SSExport : NSObject
+ (NSString *) extensionForFormat: (SSExportFormat)f;
+ (NSArray *) formatNames;
/* the save panel with format options; exports in the background for
   searchable PDF */
+ (void) runForDocument: (SSDocument *)doc;
/* synchronous; pages = SSPage array.  Returns nil or an error message.
   Image formats with several pages write path-001.ext, path-002.ext... */
+ (NSString *) exportPages: (NSArray *)pages format: (SSExportFormat)f
                    toPath: (NSString *)path options: (NSDictionary *)opts;
/* image-only PDF from reps + dpis */
+ (NSData *) PDFWithImages: (NSArray *)reps dpis: (NSArray *)dpis
                      jpeg: (BOOL)jpeg quality: (float)q title: (NSString *)t;
@end
