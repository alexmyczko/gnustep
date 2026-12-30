/* NT Task Manager style LED meter and scrolling history graph */
#import <AppKit/AppKit.h>

@interface PRFlippedView : NSView
@end

@interface PRMeterView : NSView
{
  double value;
  NSString *label;
}
- (void) setValue: (double)v label: (NSString *)l;
@end

#define PR_HIST 600
#define PR_MAXSERIES 3

@interface PRHistoryView : NSView
{
  int panes, series;          /* total panes stored */
  int first, shown;           /* range of panes drawn */
  float *data;                /* [pane][series][PR_HIST] ring buffer */
  int head, count, scroll;
  NSColor *colors[PR_MAXSERIES];
  BOOL hidden[PR_MAXSERIES];
}
- (void) setPanes: (int)p series: (int)s;
- (void) showPanesFrom: (int)f count: (int)n;
- (void) setColor: (NSColor *)c forSeries: (int)i;
- (void) setSeries: (int)i hidden: (BOOL)h;
- (void) push: (const double *)values;   /* panes*series values, 0..1 */
@end

NSColor *PRGreen(void);
NSColor *PRDarkGreen(void);
NSColor *PRGridGreen(void);
NSImage *PRAppIcon(void);
