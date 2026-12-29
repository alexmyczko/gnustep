/* MapScript - turns a map settings dictionary into a GMT 6 modern-mode
   shell script, plus the tables (projections, presets, ...) the inspector
   offers. */
#import <Foundation/Foundation.h>

/* projection table */
typedef struct {
  NSString *name;
  NSString *code;        /* GMT -J code, e.g. @"N" for Robinson */
  BOOL usesLon, usesLat, usesParallels;
} GMProjection;

extern const GMProjection GMProjections[];
extern const unsigned GMProjectionCount;
const GMProjection *GMProjectionNamed(NSString *name);

/* region presets: array of dicts {Name, W, E, S, N, [Projection, CenterLon,
   CenterLat]} */
NSArray *GMRegionPresets(void);

NSArray *GMFrameStyles(void);
NSArray *GMCoastResolutions(void);
NSArray *GMReliefSources(void);
NSArray *GMReliefResolutions(void);
NSArray *GMColorTables(void);
NSArray *GMPositions(void);
NSArray *GMLayerKinds(void);
NSArray *GMSymbols(void);
NSArray *GMJustifications(void);

/* a fresh settings dictionary (mutable, including mutable Layers/Labels) */
NSMutableDictionary *GMDefaultSettings(void);
NSMutableDictionary *GMDefaultLayer(NSString *file);
NSMutableDictionary *GMDefaultLabel(void);

/* Build the script.  `prefix' is the output file name without extension,
   `formats' a GMT format list (png, pdf, eps, ...) and `options' extra
   psconvert options (e.g. @"A+m0.3c,E150") or nil. */
NSString *GMBuildScript(NSDictionary *settings, NSString *prefix,
                        NSString *formats, NSString *options);

/* single-quote a string for /bin/sh */
NSString *GMShellQuote(NSString *s);
