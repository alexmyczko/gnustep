/* SoundDocument - a sound in memory plus its editing window. */
#import <AppKit/AppKit.h>

@class SoundView;

extern NSString *RSDocumentChangedNotification;   /* object = document */

@interface SoundDocument : NSObject
{
  NSMutableData *data;      /* interleaved floats */
  int channels;
  double rate;
  int format;               /* RSDataFormat used when saving */
  NSString *info;
  NSString *path;
  NSString *name;           /* for untitled sounds */
  NSWindow *window;
  NSScrollView *scroll;
  SoundView *view;
  NSTextField *status;
  NSUndoManager *undo;
  long selStart, selEnd;
}
- (id) initWithSamples: (NSData *)d channels: (int)ch rate: (double)r
                format: (int)fmt;
- (id) initWithContentsOfFile: (NSString *)p error: (NSString **)err;
- (void) showWindow;

- (const float *) samples;
- (long) frames;
- (int) channels;
- (double) rate;
- (int) format;
- (void) setFormat: (int)fmt;
- (NSString *) info;
- (NSString *) path;
- (NSString *) displayName;
- (NSWindow *) window;
- (SoundView *) view;
- (BOOL) isEdited;

- (long) selectionStart;
- (long) selectionEnd;
- (void) setSelectionStart: (long)a end: (long)b;
- (void) updatePlayhead;
- (void) applyPreferences;
- (BOOL) closeAskingToSave;   /* returns NO if the user cancelled */

/* Document menu */
- (void) saveDocument: (id)sender;
- (void) saveDocumentAs: (id)sender;
- (void) revertDocumentToSaved: (id)sender;
- (void) closeDocument: (id)sender;
- (void) print: (id)sender;

/* Edit menu */
- (void) undoEdit: (id)sender;
- (void) redoEdit: (id)sender;
- (void) cut: (id)sender;
- (void) copy: (id)sender;
- (void) paste: (id)sender;
- (void) delete: (id)sender;
- (void) selectAll: (id)sender;
- (void) selectNone: (id)sender;
- (void) cropToSelection: (id)sender;

/* Tools menu */
- (void) togglePlay: (id)sender;
- (void) playSound: (id)sender;
- (void) zoomIn: (id)sender;
- (void) zoomOut: (id)sender;
- (void) zoomToSelection: (id)sender;
- (void) showEntireSound: (id)sender;
- (void) toggleDisplayMode: (id)sender;
- (void) toggleTicks: (id)sender;
- (void) toggleZeroLine: (id)sender;
- (void) toggleAmplitude: (id)sender;

/* Modules menu */
- (void) amplify: (id)sender;
- (void) normalize: (id)sender;
- (void) fadeIn: (id)sender;
- (void) fadeOut: (id)sender;
- (void) reverse: (id)sender;
- (void) invert: (id)sender;
- (void) silence: (id)sender;
- (void) removeDCOffset: (id)sender;
- (void) echo: (id)sender;
- (void) insertSilence: (id)sender;
- (void) generateTone: (id)sender;
- (void) changeSamplingRate: (id)sender;
- (void) mixToMono: (id)sender;
- (void) makeStereo: (id)sender;
- (void) swapChannels: (id)sender;
@end
