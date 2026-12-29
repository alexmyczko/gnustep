/* GVGraph - in-memory model of a laid-out Graphviz graph, built from the
   "-Tjson" (xdot 1.7) output of the Graphviz layout engines, plus a native
   AppKit renderer for every xdot drawing operation. */

#import <AppKit/AppKit.h>

typedef enum {
  GVKindGraph = 0,
  GVKindCluster,
  GVKindSubgraph,
  GVKindNode,
  GVKindEdge
} GVKind;

NSString *GVKindName(GVKind k);

/* One prepared xdot drawing operation. */
@interface GVOp : NSObject
{
@public
  unichar op;            /* E e P p L B b T t F C c S I */
  NSBezierPath *path;    /* geometry for shapes */
  NSColor *color;        /* for c / C with grad == none */
  NSGradient *gradient;  /* for linear/radial c / C */
  BOOL radial;
  NSPoint p0, p1;        /* gradient endpoints */
  float r0, r1;          /* radial radii */
  NSString *text;        /* T text, F face, S style, I image name */
  NSPoint pt;            /* T anchor / I origin */
  NSSize size;           /* I size */
  unichar align;         /* l c r */
  float width;           /* T width estimate by graphviz */
  float fontSize;        /* F size */
  int fontchar;          /* t flags */
  NSRect bounds;
}
@end

@interface GVObject : NSObject
{
@public
  GVKind kind;
  int gvid;
  NSString *name;
  NSDictionary *attrs;    /* all non-drawing attributes as strings */
  NSArray *bodyOps;       /* _draw_, _hdraw_, _tdraw_ */
  NSArray *labelOps;      /* _ldraw_, _hldraw_, _tldraw_ */
  NSRect bounds;          /* drawing bounds in graph coordinates */
  NSRect hitRect;         /* node box / cluster bb / label box */
  NSArray *polylines;     /* edges: NSArray of NSData(NSPoint[]) */
  NSString *tailName, *headName;
  int parent;             /* gvid of enclosing subgraph, -1 for root */
}
- (NSString *) displayName;
- (NSString *) attr: (NSString *)key;
- (BOOL) containsPoint: (NSPoint)p tolerance: (float)tol;
@end

@interface GVGraph : NSObject
{
@public
  NSString *name;
  BOOL directed, strict;
  NSRect bb;
  GVObject *root;
  NSMutableArray *clusters;   /* GVObject, drawn in order */
  NSMutableArray *subgraphs;  /* non-cluster subgraphs */
  NSMutableArray *nodes;
  NSMutableArray *edges;
  NSString *outputOrder;
  NSString *imageBase;        /* directory for relative image paths */
}
+ (GVGraph *) graphWithJSONData: (NSData *)data error: (NSString **)err;
- (NSArray *) allObjects;     /* graph, clusters, subgraphs, nodes, edges */
- (void) drawRect: (NSRect)dirty;   /* in graph coordinates */
- (void) drawObject: (GVObject *)o labels: (BOOL)labels;
- (GVObject *) objectAtPoint: (NSPoint)p tolerance: (float)tol;
- (GVObject *) objectNamed: (NSString *)n kind: (GVKind)k;
- (NSSize) pad;               /* "pad" attribute in points */
@end

/* Colour parsing as Graphviz does it: #rrggbb[aa], "H S V", X11 names. */
NSColor *GVParseColor(NSString *s);
/* Font lookup from Graphviz/PostScript face names. */
NSFont *GVFontForFace(NSString *face, float size, int fontchar);
