/* GVAttributes - reference data for all Graphviz attributes, node shapes,
   arrow types, styles, and a browsable reference panel. */

#import <AppKit/AppKit.h>

typedef struct {
  const char *name;
  const char *usedBy;    /* G graph, S subgraph, C cluster, N node, E edge */
  const char *type;
  const char *def;
  const char *desc;
} GVAttrInfo;

extern const GVAttrInfo GVAllAttributes[];
extern const unsigned GVAttributeCount;

NSArray *GVNodeShapes(void);
NSArray *GVArrowShapes(void);
NSArray *GVNodeStyles(void);
NSArray *GVEdgeStyles(void);
NSArray *GVClusterStyles(void);
/* Allowed values for enum-like attributes (nil if free form). */
NSArray *GVValuesForAttribute(NSString *attr);
const GVAttrInfo *GVLookupAttribute(NSString *name);

@interface GVAttributePanel : NSObject
{
  NSPanel *panel;
  NSTableView *table;
  NSTextField *search;
  NSTextView *descView;
  NSPopUpButton *kindPopup;
  NSMutableArray *rows;   /* indexes into GVAllAttributes */
}
+ (GVAttributePanel *) sharedPanel;
- (void) show;
@end
