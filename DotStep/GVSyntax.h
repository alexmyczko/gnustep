/* GVSyntax - a small DOT language lexer used for syntax highlighting and
   for the light-weight source edits done by the GUI (adding nodes and
   edges, setting attributes, locating definitions). */

#import <AppKit/AppKit.h>

typedef enum {
  GVTokEOF = 0, GVTokComment, GVTokString, GVTokHTML, GVTokKeyword,
  GVTokNumber, GVTokID, GVTokEdgeOp, GVTokPunct, GVTokOther
} GVTokType;

typedef struct {
  GVTokType type;
  NSUInteger start, length;
  unichar ch;          /* for punctuation */
} GVToken;

/* Returns malloc'ed array of tokens (caller frees), count in *n. */
GVToken *GVTokenize(NSString *s, NSUInteger *n);

void GVHighlight(NSTextStorage *ts, NSFont *font);
void GVSetHighlightColorsDark(BOOL dark);

/* Index at which statements can be appended to the root graph body
   (the position of its closing brace) or NSNotFound. */
NSUInteger GVAppendLocation(NSString *src);
NSRange GVRangeOfLine(NSString *src, int line);
int GVLineOfIndex(NSString *src, NSUInteger idx, int *column);
NSRange GVFindNode(NSString *src, NSString *name);
NSRange GVFindEdge(NSString *src, NSString *tail, NSString *head);
NSString *GVQuoteID(NSString *s);
NSString *GVTokenValue(NSString *src, GVToken t);
/* Generates a node name not already used in the source. */
NSString *GVUniqueNodeName(NSString *src, NSString *prefix);
/* Reformat (indent) a DOT source by brace depth. */
NSString *GVReindent(NSString *src, int width);
