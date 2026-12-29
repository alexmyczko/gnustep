/* SoundView - draws a sound's waveform with selection, ticks and playhead. */
#import <AppKit/AppKit.h>

@class SoundDocument;

typedef enum { RSDisplayMinMax = 0, RSDisplayOscilloscopic = 1 } RSDisplayMode;

@interface SoundView : NSView
{
  SoundDocument *doc;          /* not retained */
  double spp;                  /* samples (frames) per pixel */
  int displayMode;
  BOOL showTicks, showZeroLine, showAmplitude;
  double minorTick;            /* in tickUnits */
  int tickUnits;               /* 0 = samples, 1 = seconds */
  int majorTick;               /* minor ticks per major tick */
  int ampDivisions;            /* amplitude grid divisions per lane */
  long playhead;               /* -1 = none */
  BOOL printing;
}
- (id) initWithFrame: (NSRect)r document: (SoundDocument *)d;
- (void) applyPreferences;

- (double) samplesPerPixel;
- (void) setSamplesPerPixel: (double)s centeredOn: (long)frame;
- (void) zoomToFit;
- (void) updateFrameSize;
- (void) scrollFrameToVisible: (long)frame;

- (long) frameForX: (float)x;
- (float) xForFrame: (long)f;
- (void) setPlayhead: (long)f;

- (int) displayMode;
- (void) setDisplayMode: (int)m;
- (BOOL) showTicks;
- (void) setShowTicks: (BOOL)f;
- (BOOL) showZeroLine;
- (void) setShowZeroLine: (BOOL)f;
- (BOOL) showAmplitude;
- (void) setShowAmplitude: (BOOL)f;
- (void) setPrinting: (BOOL)f;
@end
