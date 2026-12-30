/* UMIcon - the application icon, drawn in code */
#import <AppKit/AppKit.h>

NSImage *UMIconImage(double size);
/* write a 48x48 + 64x64 TIFF (make icons) */
void UMWriteIcon(NSString *path);
