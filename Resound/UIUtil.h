/* UIUtil - small helpers to build NeXT-style panels in code.
 * All builders take a parent view which is expected to be a FlippedView,
 * so rectangles are given top-down like in the original screenshots.
 */
#import <AppKit/AppKit.h>

@interface FlippedView : NSView
@end

NSPanel *RSMakePanel(NSString *title, NSSize size, FlippedView **content);
NSWindow *RSMakeWindow(NSString *title, NSRect frame, unsigned int style);

NSTextField *RSLabel(NSView *p, NSString *s, NSRect r);
NSTextField *RSSmallLabel(NSView *p, NSString *s, NSRect r);
NSTextField *RSField(NSView *p, NSString *s, NSRect r);
NSTextField *RSReadOnlyField(NSView *p, NSString *s, NSRect r);
NSBox *RSBox(NSView *p, NSString *title, NSRect r);
NSButton *RSButton(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSButton *RSSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSButton *RSRadio(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSPopUpButton *RSPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action);
NSSlider *RSSlider(NSView *p, NSRect r, double min, double max, double val,
                   id target, SEL action);

/* radio group: an NSMatrix of radio cells, one per row */
NSMatrix *RSRadioMatrix(NSView *p, NSArray *titles, NSRect r, id target,
                        SEL action);

/* make exactly one radio of the group selected */
void RSSelectRadio(NSArray *group, NSInteger idx);
NSInteger RSSelectedRadio(NSArray *group);

/* Modal prompt with up to three numeric fields.  Returns NO on cancel. */
BOOL RSRunParameterPanel(NSString *title, NSString *message,
                         NSArray *labels, double *values, int count);

NSString *RSFormatSeconds(double secs);
