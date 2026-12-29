/* UIUtil - helpers to build panels in code.  Parents are expected to be
   FlippedViews so rectangles are given top-down. */
#import <AppKit/AppKit.h>

@interface FlippedView : NSView
@end

NSTextField *GMLabel(NSView *p, NSString *s, NSRect r);
NSTextField *GMField(NSView *p, NSString *s, NSRect r, id delegate);
NSButton *GMButton(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSButton *GMSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSPopUpButton *GMPopup(NSView *p, NSArray *items, NSRect r, id target,
                       SEL action);
NSColorWell *GMColorWell(NSView *p, NSRect r, id target, SEL action);
NSBox *GMSeparator(NSView *p, NSString *title, float y, float width);

/* "r/g/b" (0-255) <-> NSColor */
NSString *GMColorString(NSColor *c);
NSColor *GMColorFromString(NSString *s);
