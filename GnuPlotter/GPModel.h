/* GPModel - document structure and gnuplot script generation.
 *
 * A document is an NSMutableDictionary:
 *   panels      array of panel dictionaries (one per (multi)plot panel)
 *   datablocks  array of { name, text }
 *   preamble    commands run after "reset", before anything else
 *   useRaw      "1" -> rawScript replaces the generated script
 *   rawScript   free-form gnuplot script
 *   mp.*        multiplot settings (mp.on, mp.rows, mp.cols, ...)
 *   fit.*       fit settings
 *
 * A panel is a flat dictionary of strings ("title", "x.min", "key.pos",
 * ...) plus "elements" (plot items) and "objects" (labels, arrows,
 * shapes), each an array of flat dictionaries.
 */
#import <Foundation/Foundation.h>

extern NSString *GPAxisNames[];        /* x y z x2 y2 cb r t u v */
extern int GPAxisCount;

NSArray *GPPlotStyles2D(void);
NSArray *GPPlotStyles3D(void);
NSArray *GPSmoothOptions(void);
NSArray *GPKeyPositions(void);
NSArray *GPPaletteNames(void);
NSArray *GPObjectTypes(void);

NSMutableDictionary *GPNewDocument(void);
NSMutableDictionary *GPNewPanel(void);
NSMutableDictionary *GPNewFunctionElement(NSString *expr);
NSMutableDictionary *GPNewDataElement(NSString *source);
NSMutableDictionary *GPNewObject(NSString *type);

/* deep mutable copy of a property list loaded from disk */
id GPMutableDeepCopy(id plist);

/* One-line description of an element/object for tables */
NSString *GPElementSummary(NSDictionary *e);
NSString *GPObjectSummary(NSDictionary *o);

/* Script generation */
NSString *GPScriptForPanel(NSDictionary *panel, NSDictionary *zoom);
NSString *GPFitCommands(NSDictionary *doc, BOOL quiet);
/* zoom (may be nil): { x.min, x.max, y.min, y.max, view } overriding the
   panel being previewed (only used when not in multiplot mode). */
NSString *GPScriptForDocument(NSDictionary *doc, NSDictionary *zoom);
