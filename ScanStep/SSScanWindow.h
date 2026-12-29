/* SSScanWindow - the scanner window (after ScanOmatic): device, preview
 * bed with rulers and area selection, size & position, mode, depth,
 * resolution, source, Preview and Scan. */
#import <AppKit/AppKit.h>
#import "SSSane.h"

@class SSBedView, SSRuler;

@interface SSScanWindow : NSObject <SSScannerDelegate>
{
  NSWindow *window;
  NSPopUpButton *devicePopup, *unitPopup, *paperPopup, *modePopup,
    *depthPopup, *resPopup, *sourcePopup, *targetPopup;
  NSTextField *xField, *yField, *wField, *hField, *resField;
  NSTextField *dataSize, *previewInfo, *statusLabel;
  NSButton *previewButton, *scanButton, *batchSwitch, *optionsButton;
  NSProgressIndicator *progress;
  SSBedView *bed;
  SSRuler *hRuler, *vRuler;
  NSArray *devices;
  SSScanner *scanner;
  BOOL previewing;
  NSDictionary *saved;          /* settings to restore after a preview */
  int scanCount;
  id scanTarget;                /* document receiving the pages */
}
+ (SSScanWindow *) shared;
- (NSWindow *) window;
- (void) show: (id)sender;
- (SSScanner *) scanner;
- (NSArray *) devices;
- (BOOL) openDevice: (NSString *)name;
- (void) refreshDevices: (id)sender;
- (void) preview: (id)sender;
- (void) scan: (id)sender;
- (void) scanBatch: (id)sender;
- (void) stop: (id)sender;
- (BOOL) isBusy;
/* area in mm */
- (NSRect) area;
- (void) setArea: (NSRect)mm;
- (NSSize) bedSize;
- (NSImage *) previewImage;
- (void) setScanIntoNewDocument: (BOOL)f;
@end
