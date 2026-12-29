/* SSIcons - all artwork is drawn in code */
#import <AppKit/AppKit.h>

NSImage *SSAppIcon(void);                     /* 64x64 */
NSImage *SSDocIcon(void);                     /* 64x64 */
NSImage *SSFilterIcon(NSString *group);       /* 44x44 */
NSImage *SSButtonIcon(NSString *name);        /* "preview", "scan": 48x48 */
/* writes ScanStep.tiff and ScanStepDoc.tiff into dir */
BOOL SSWriteIcons(NSString *dir);
