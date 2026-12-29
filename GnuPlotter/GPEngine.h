/* GPEngine - a persistent gnuplot session driven through pipes.
 *
 * Requests are queued and executed one at a time. Each request is
 * terminated by a sentinel "print" so we know when gnuplot is done,
 * how many errors occurred, and (for preview requests) the pixel
 * geometry of the plot area so the preview can map mouse positions
 * back to data coordinates.
 */
#import <Foundation/Foundation.h>

typedef enum {
  GPRequestPreview,   /* render to the preview PNG */
  GPRequestCommand,   /* run commands, no image expected (still captured) */
  GPRequestExport     /* commands set their own terminal/output */
} GPRequestKind;

@interface GPRequest : NSObject
{
@public
  int ident;
  GPRequestKind kind;
  NSString *commands;
  NSSize size;
  id context;
  /* results */
  NSMutableString *output;
  int errors;
  NSData *image;
  NSDictionary *geometry;
}
- (NSString *) output;
- (int) errors;
- (NSData *) image;
- (NSDictionary *) geometry;
- (id) context;
- (GPRequestKind) kind;
@end

@interface NSObject (GPEngineDelegate)
- (void) engine: (id)engine output: (NSString *)text isError: (BOOL)err;
- (void) engine: (id)engine finished: (GPRequest *)req;
- (void) engineDidTerminate: (id)engine;
@end

@interface GPEngine : NSObject
{
  NSTask *task;
  NSFileHandle *toGnuplot;
  NSFileHandle *fromOut;
  NSFileHandle *fromErr;
  NSMutableString *errBuf;
  NSMutableString *outBuf;
  NSMutableArray *queue;
  GPRequest *current;
  NSString *imagePath;
  NSString *previewTerminal;
  NSString *previewFont;
  id delegate;
  int nextIdent;
  NSArray *terminals;
  NSString *version;
}

+ (NSString *) gnuplotPath;           /* from defaults or $PATH search */
+ (NSString *) interactiveGnuplotPath;/* prefers qt/x11 builds */

- (id) initWithDelegate: (id)d;
- (BOOL) start;
- (void) stop;
- (void) restart;
- (void) interrupt;
- (BOOL) isRunning;
- (BOOL) isBusy;

- (void) setPreviewTerminal: (NSString *)term font: (NSString *)font;

/* Queue a request; returns it (owned by the engine). If a preview is
   already waiting in the queue it is replaced (coalescing). */
- (GPRequest *) runCommands: (NSString *)cmds
                       kind: (GPRequestKind)kind
                       size: (NSSize)size
                    context: (id)ctx;

- (NSArray *) terminals;     /* GPVAL_TERMINALS, filled after start */
- (NSString *) version;
@end
