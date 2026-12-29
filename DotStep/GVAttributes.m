#import "GVAttributes.h"

const GVAttrInfo GVAllAttributes[] = {
  {"_background", "G", "xdot", "", "A string in xdot format specifying an arbitrary background drawn under the graph."},
  {"area", "NC", "double", "1.0", "Preferred area for a node or empty cluster when laid out by patchwork."},
  {"arrowhead", "E", "arrowType", "normal", "Style of arrowhead on the head node of an edge. Applies only if dir=forward or both. Shapes: normal inv dot invdot odot invodot none tee empty invempty diamond odiamond ediamond crow box obox open halfopen vee; may be combined and prefixed with o (open), l/r (half)."},
  {"arrowsize", "E", "double", "1.0", "Multiplicative scale factor for arrowheads."},
  {"arrowtail", "E", "arrowType", "normal", "Style of arrowhead on the tail node of an edge. Applies only if dir=back or both."},
  {"bb", "G", "rect", "", "Bounding box of drawing in points. Output attribute set by the layout."},
  {"beautify", "G", "bool", "false", "sfdp: whether to draw leaf nodes uniformly in a circle around the root node."},
  {"bgcolor", "GC", "color/colorList", "", "Canvas background color. A colorList with two colors gives a gradient fill (see gradientangle, style=radial)."},
  {"center", "G", "bool", "false", "If true, the drawing is centered in the output canvas."},
  {"charset", "G", "string", "UTF-8", "Character encoding used when interpreting string input: UTF-8, Latin1 (ISO-8859-1), big-5."},
  {"class", "ENCG", "string", "", "Classnames to attach to the object's SVG element (for CSS)."},
  {"cluster", "CGS", "bool", "false", "Whether the subgraph is a cluster (alternative to the cluster_ name prefix)."},
  {"clusterrank", "G", "clusterMode", "local", "dot: mode for handling clusters: local (special cluster processing), global or none."},
  {"color", "ENC", "color/colorList", "black", "Basic drawing color for graphics, not text. For edges a colorList like \"red:blue\" draws parallel splines; \"red;0.3:blue\" draws segments."},
  {"colorscheme", "ENCG", "string", "", "Color scheme namespace used to interpret color names, e.g. x11, svg, or a Brewer scheme such as blues9, accent8."},
  {"comment", "ENG", "string", "", "Comments inserted into the output."},
  {"compound", "G", "bool", "false", "dot: if true, allow edges between clusters (see lhead and ltail)."},
  {"concentrate", "G", "bool", "false", "If true, use edge concentrators: merge multiedges into a single edge and parallel edges."},
  {"constraint", "E", "bool", "true", "dot: if false, the edge is not used in ranking the nodes."},
  {"Damping", "G", "double", "0.99", "neato: factor damping force motions; on each iteration a node's movement is limited to this factor of its potential motion."},
  {"decorate", "E", "bool", "false", "If true, attach the edge label to the edge by a 2-segment polyline, underlining the label."},
  {"defaultdist", "G", "double", "1+(avg. len)*sqrt(|V|)", "neato: distance between nodes in separate connected components (pack=false, mode != KK)."},
  {"dim", "G", "int", "2", "neato/fdp/sfdp: number of dimensions used for the layout (2-10)."},
  {"dimen", "G", "int", "2", "neato/fdp/sfdp: number of dimensions used for rendering."},
  {"dir", "E", "dirType", "forward(directed)/none(undirected)", "Edge type for drawing arrowheads: forward, back, both, none."},
  {"diredgeconstraints", "G", "string/bool", "false", "neato: constrain most edges to point downwards (true or hier)."},
  {"distortion", "N", "double", "0.0", "Distortion factor for shape=polygon. Positive makes the top larger, negative smaller."},
  {"dpi", "G", "double", "96.0 / 0.0", "Pixels per inch for image output (bitmap formats and SVG). Synonym: resolution."},
  {"edgehref", "E", "escString", "", "Synonym for edgeURL."},
  {"edgetarget", "E", "escString", "", "Browser window to use for the edgeURL link."},
  {"edgetooltip", "E", "escString", "", "Tooltip annotation attached to the non-label part of an edge."},
  {"edgeURL", "E", "escString", "", "Link used for the non-label parts of an edge."},
  {"epsilon", "G", "double", ".0001 * # nodes", "neato: terminating condition; stop when energy falls below this."},
  {"esep", "G", "addDouble/addPoint", "+3", "Margin used around polygons for purposes of spline edge routing."},
  {"fillcolor", "NEC", "color/colorList", "lightgrey(N)/black(C)", "Color used to fill the background of a node or cluster. A colorList gives a gradient or, with style=striped/wedged, stripes and wedges."},
  {"fixedsize", "N", "bool/string", "false", "If true, node size is set by width and height only; if shape, the label is not considered for size but is used for spacing."},
  {"fontcolor", "ENGC", "color", "black", "Color used for text."},
  {"fontname", "ENGC", "string", "Times-Roman", "Font used for text, e.g. Helvetica, Courier, \"DejaVu Sans Bold\"."},
  {"fontnames", "G", "string", "", "SVG: how basic font names are represented (svg, ps, gd)."},
  {"fontpath", "G", "string", "system-dependent", "Directory list used by libgd to search for bitmap fonts."},
  {"fontsize", "ENGC", "double", "14.0", "Font size, in points, used for text. Minimum 1.0."},
  {"forcelabels", "G", "bool", "true", "If true, all xlabel attributes are placed, even if there is some overlap."},
  {"gradientangle", "NCG", "int", "", "Angle in degrees of the gradient fill. For linear fills, colors transform along a line from the center at this angle; for radial fills, a non-zero value moves the center towards the lower left."},
  {"group", "N", "string", "", "dot: nodes in the same group get straight edges between them, with weight increased."},
  {"head_lp", "E", "point", "", "Position of an edge's head label, in points. Output attribute."},
  {"headclip", "E", "bool", "true", "If true, the head of an edge is clipped to the boundary of the head node; otherwise it goes to the node center."},
  {"headhref", "E", "escString", "", "Synonym for headURL."},
  {"headlabel", "E", "lblString", "", "Text label to be placed near the head of an edge."},
  {"headport", "E", "portPos", "center", "Where on the head node to attach the edge: a record/HTML port name and/or compass point n ne e se s sw w nw c _."},
  {"headtarget", "E", "escString", "", "Browser window to use for the headURL link."},
  {"headtooltip", "E", "escString", "", "Tooltip annotation attached to the head of an edge."},
  {"headURL", "E", "escString", "", "Link used for the head of an edge."},
  {"height", "N", "double", "0.5", "Height of node, in inches. Minimum 0.02."},
  {"href", "GCNE", "escString", "", "Synonym for URL."},
  {"id", "GCNE", "escString", "", "Identifier for graph objects (SVG id, map files)."},
  {"image", "N", "string", "", "Gives the name of a file containing an image to be displayed inside a node."},
  {"imagepath", "G", "string", "", "List of directories in which to look for image files (image attribute, IMG element)."},
  {"imagepos", "N", "string", "mc", "Where to position the image within the node: tl tc tr ml mc mr bl bc br."},
  {"imagescale", "N", "bool/string", "false", "How an image fills its node: false, true (keep aspect), width, height, both."},
  {"inputscale", "G", "double", "", "neato/fdp: scale input positions (pos) by this factor to convert from inches. 0 or 72 means points."},
  {"K", "GC", "double", "0.3", "fdp/sfdp: spring constant used in virtual physical model."},
  {"label", "ENGC", "lblString", "\\N (nodes), \"\" otherwise", "Text label attached to objects. Supports escape sequences \\N \\G \\E \\T \\H \\L, \\n \\l \\r line breaks, record field syntax for shape=record, and HTML-like labels <...>."},
  {"label_scheme", "G", "int", "0", "sfdp: whether to treat nodes whose name starts with |edgelabel as label nodes (0-3)."},
  {"labelangle", "E", "double", "-25.0", "Polar angle in degrees from the edge to place head/tail labels."},
  {"labeldistance", "E", "double", "1.0", "Multiplicative scaling factor adjusting the distance from the head/tail label to the node."},
  {"labelfloat", "E", "bool", "false", "If true, allows edge labels to be less constrained in position."},
  {"labelfontcolor", "E", "color", "black", "Color used for headlabel and taillabel."},
  {"labelfontname", "E", "string", "Times-Roman", "Font used for headlabel and taillabel."},
  {"labelfontsize", "E", "double", "14.0", "Font size, in points, used for headlabel and taillabel."},
  {"labelhref", "E", "escString", "", "Synonym for labelURL."},
  {"labeljust", "GC", "string", "c", "Justification for graph and cluster labels: l, r, or c."},
  {"labelloc", "NGC", "string", "t(C), b(G), c(N)", "Vertical placement of labels: t, c, b."},
  {"labeltarget", "E", "escString", "", "Browser window to open the labelURL link in."},
  {"labeltooltip", "E", "escString", "", "Tooltip annotation attached to the label of an edge."},
  {"labelURL", "E", "escString", "", "Link used for the label of an edge."},
  {"landscape", "G", "bool", "false", "If true, the graph is rendered in landscape mode. Synonym for rotate=90."},
  {"layer", "ENC", "layerRange", "", "Specifies the layers in which the node, edge or cluster is present."},
  {"layerlistsep", "G", "string", ",", "Separator characters used to split an attribute of type layerRange into a list of ranges."},
  {"layers", "G", "layerList", "", "Specifies a linearly ordered list of layer names attached to the graph."},
  {"layerselect", "G", "layerRange", "", "Selects a list of layers to be emitted."},
  {"layersep", "G", "string", ":\\t ", "Separator characters for splitting the layers attribute into layer names."},
  {"layout", "G", "string", "", "Which layout engine to use: dot, neato, fdp, sfdp, twopi, circo, osage, patchwork. Overrides the -K option."},
  {"len", "E", "double", "1.0(neato)/0.3(fdp)", "Preferred edge length, in inches (neato, fdp)."},
  {"levels", "G", "int", "INT_MAX", "sfdp: number of levels allowed in the multilevel scheme."},
  {"levelsgap", "G", "double", "0.0", "neato: strictness of neato level constraints (mode=ipsep/hier)."},
  {"lhead", "E", "string", "", "dot: logical head of an edge. When compound=true, if lhead names a cluster containing the head, the edge is clipped to the cluster boundary."},
  {"lheight", "GC", "double", "", "Height of graph or cluster label, in inches. Output attribute."},
  {"linelength", "G", "int", "128", "Lines longer than this in output files are broken (for -Tcanon etc.)."},
  {"lp", "EGC", "point", "", "Label center position, in points. Output attribute."},
  {"ltail", "E", "string", "", "dot: logical tail of an edge. When compound=true, if ltail names a cluster containing the tail, the edge is clipped to the cluster boundary."},
  {"lwidth", "GC", "double", "", "Width of graph or cluster label, in inches. Output attribute."},
  {"margin", "NCG", "double/point", "<device-dependent>", "For graphs, margin of the canvas in inches; for clusters, space between nodes and border in points; for nodes, space around the label in inches."},
  {"maxiter", "G", "int", "100*#nodes(neato)/600(fdp)", "Number of iterations used by the layout."},
  {"mclimit", "G", "double", "1.0", "dot: multiplicative scale factor for the max number of iterations in mincross."},
  {"mindist", "G", "double", "1.0", "circo: minimum separation between all nodes."},
  {"minlen", "E", "int", "1", "dot: minimum edge length (rank difference between head and tail)."},
  {"mode", "G", "string", "major", "neato: technique for optimizing the layout: major, KK, sgd, hier, ipsep. sfdp: spring, maxent."},
  {"model", "G", "string", "shortpath", "neato: how the distance matrix is computed: shortpath, circuit, subset, mds."},
  {"newrank", "G", "bool", "false", "dot: use a single global ranking, ignoring clusters (allows rank=same across clusters)."},
  {"nodesep", "G", "double", "0.25", "In dot, minimum space between two adjacent nodes in the same rank, in inches. In other engines, affects spline routing."},
  {"nojustify", "GCN", "bool", "false", "Whether to justify multiline text against the label center or the containing object."},
  {"normalize", "G", "double/bool", "false", "neato/fdp/sfdp: normalize coordinates so the first point is at the origin and the first edge is rotated by the given angle."},
  {"notranslate", "G", "bool", "false", "neato: if true, do not translate the layout so the lower-left corner is at the origin."},
  {"nslimit", "G", "double", "", "dot: limit network simplex iterations for ranking (times number of nodes)."},
  {"nslimit1", "G", "double", "", "dot: limit network simplex iterations for x coordinates."},
  {"oneblock", "G", "bool", "false", "circo: whether to draw circo graphs around one circle."},
  {"ordering", "GN", "string", "", "dot: constrain left-to-right ordering of edges: out or in."},
  {"orientation", "NG", "double/string", "0.0", "For nodes, rotation of the polygon in degrees. For graphs, [lL]* means landscape."},
  {"outputorder", "G", "outputMode", "breadthfirst", "Order in which nodes and edges are drawn: breadthfirst, nodesfirst, edgesfirst."},
  {"overlap", "G", "string/bool", "true", "Determines if and how node overlaps should be removed (neato, fdp, sfdp...): true, false, scale, prism, prism0..N, voronoi, scalexy, compress, vpsc, ortho, orthoxy, ortho_yx, portho, ipsep."},
  {"overlap_scaling", "G", "double", "-4", "prism: scale layout by this factor (negative means relative to average edge length)."},
  {"overlap_shrink", "G", "bool", "true", "prism: whether to do a compression pass to remove excess space."},
  {"pack", "G", "bool/int", "false", "Whether each connected component should be laid out separately and then packed, with an optional margin in points."},
  {"packmode", "G", "packMode", "node", "How connected components are packed: node, clust, graph, array[_flags][n]."},
  {"pad", "G", "double/point", "0.0555 (4 points)", "Inches to extend the drawing area around the minimal area needed."},
  {"page", "G", "double/point", "", "Width and height of output pages, in inches. If set, the graph is paginated."},
  {"pagedir", "G", "pagedir", "BL", "Order in which pages are emitted: BL BR TL TR RB RT LB LT."},
  {"pencolor", "C", "color", "black", "Color used to draw the bounding box around a cluster."},
  {"penwidth", "CNE", "double", "1.0", "Width of the pen, in points, used to draw lines and curves."},
  {"peripheries", "NC", "int", "shape default(N)/1(C)", "Number of peripheries used in polygonal shapes and cluster boundaries."},
  {"pin", "N", "bool", "false", "neato/fdp: keep the node at its input position (also pos=\"x,y!\")."},
  {"pos", "EN", "point/splineType", "", "Position of node or spline control points. As input to neato/fdp, \"x,y\" in inches, with ! to pin."},
  {"quadtree", "G", "quadType/bool", "normal", "sfdp: quadtree scheme to use: normal, fast, none."},
  {"quantum", "G", "double", "0.0", "If quantum > 0.0, node label dimensions will be rounded to integral multiples of the quantum."},
  {"rank", "S", "rankType", "", "dot: rank constraints on the nodes in a subgraph: same, min, source, max, sink."},
  {"rankdir", "G", "rankdir", "TB", "dot: direction of graph layout: TB, LR, BT, RL."},
  {"ranksep", "G", "double/doubleList", "0.5(dot)/1.0(twopi)", "dot: minimum vertical distance between ranks, in inches; \"equally\" makes ranks equally spaced. twopi: radial separation."},
  {"ratio", "G", "double/string", "", "Aspect ratio (drawing height/width): a number, fill, compress, expand, auto."},
  {"rects", "N", "rect", "", "Rectangles for fields of records, in points. Output attribute."},
  {"regular", "N", "bool", "false", "If true, force the polygon to be regular (width = height)."},
  {"remincross", "G", "bool", "true", "dot: if there are multiple clusters, run crossing minimization a second time."},
  {"repulsiveforce", "G", "double", "1.0", "sfdp: power of the repulsive force used in an extended Fruchterman-Reingold model."},
  {"resolution", "G", "double", "96.0 / 0.0", "Synonym for dpi."},
  {"root", "GN", "string/bool", "", "twopi/circo: the node to use as the center of the layout."},
  {"rotate", "G", "int", "0", "If 90, set drawing orientation to landscape."},
  {"rotation", "G", "double", "0", "sfdp: rotate the final layout counter-clockwise by this many degrees."},
  {"samehead", "E", "string", "", "dot: edges with the same head and the same samehead value are aimed at the same point on the head."},
  {"sametail", "E", "string", "", "dot: edges with the same tail and the same sametail value are aimed at the same point on the tail."},
  {"samplepoints", "N", "int", "8(output)/20(overlap)", "Number of points used for a circle/ellipse node when generating output or removing overlaps."},
  {"scale", "G", "double/point", "", "neato/twopi/fdp...: scale the layout by the given factor after the initial layout."},
  {"searchsize", "G", "int", "30", "dot: during network simplex, maximum number of edges with negative cut values to search."},
  {"sep", "G", "addDouble/addPoint", "+4", "Margin to leave around nodes when removing node overlap."},
  {"shape", "N", "shape", "ellipse", "Shape of a node: box polygon ellipse oval circle point egg triangle plaintext plain diamond trapezium parallelogram house pentagon hexagon septagon octagon doublecircle doubleoctagon tripleoctagon invtriangle invtrapezium invhouse Mdiamond Msquare Mcircle rect rectangle square star none underline cylinder note tab folder box3d component promoter cds terminator utr primersite restrictionsite fivepoverhang threepoverhang noverhang assembly signature insulator ribosite rnastab proteasesite proteinstab rpromoter rarrow larrow lpromoter record Mrecord."},
  {"shapefile", "N", "string", "", "Deprecated: file containing user-supplied node content (use image)."},
  {"showboxes", "ENG", "int", "0", "dot: print guide boxes for debugging (PostScript output)."},
  {"sides", "N", "int", "4", "Number of sides when shape=polygon."},
  {"size", "G", "double/point", "", "Maximum width and height of drawing, in inches. A trailing ! scales up to fill."},
  {"skew", "N", "double", "0.0", "Skew factor for shape=polygon. Positive values skew the top to the right."},
  {"smoothing", "G", "smoothType", "none", "sfdp: post-processing smoothing for uniform node density: none, avg_dist, graph_dist, power_dist, rng, spring, triangle."},
  {"sortv", "GCN", "int", "0", "Sort order of graph components when packing with packmode=array_u."},
  {"splines", "G", "bool/string", "", "How edges are represented: none/\"\", line/false, polyline, curved, ortho, spline/true, compound."},
  {"start", "G", "startType", "", "neato/fdp: parameter used to determine the initial layout: regular, self, random, or a seed number."},
  {"style", "ENCG", "style", "", "Style information. Nodes: filled invis diagonals rounded dashed dotted solid bold striped wedged radial. Edges: dashed dotted solid invis bold tapered. Clusters: filled striped rounded radial. Also setlinewidth(n)."},
  {"stylesheet", "G", "string", "", "URL of an XML style sheet used for SVG output."},
  {"tail_lp", "E", "point", "", "Position of an edge's tail label, in points. Output attribute."},
  {"tailclip", "E", "bool", "true", "If true, the tail of an edge is clipped to the boundary of the tail node."},
  {"tailhref", "E", "escString", "", "Synonym for tailURL."},
  {"taillabel", "E", "lblString", "", "Text label to be placed near the tail of an edge."},
  {"tailport", "E", "portPos", "center", "Where on the tail node to attach the edge (port name and/or compass point)."},
  {"tailtarget", "E", "escString", "", "Browser window to use for the tailURL link."},
  {"tailtooltip", "E", "escString", "", "Tooltip annotation attached to the tail of an edge."},
  {"tailURL", "E", "escString", "", "Link used for the tail of an edge."},
  {"target", "ENGC", "escString", "", "If the object has a URL, this attribute determines which window of the browser is used for the URL."},
  {"tooltip", "NEC", "escString", "", "Tooltip text (shown by DotStep when hovering over the object)."},
  {"truecolor", "G", "bool", "", "If true, bitmap output uses a truecolor color model."},
  {"URL", "ENGC", "escString", "", "Hyperlink incorporated into device-dependent output. In DotStep, Alt-click an object to open its URL."},
  {"vertices", "N", "pointList", "", "Coordinates of the vertices of the node's polygon, in inches. Output attribute."},
  {"viewport", "G", "viewPort", "", "Clipping window on the final drawing: \"W,H,Z,x,y\" or \"W,H,Z,N\"."},
  {"voro_margin", "G", "double", "0.05", "Factor to scale up the drawing to allow margin for expansion in Voronoi technique."},
  {"weight", "E", "int/double", "1", "Weight of edge. In dot, the heavier the weight, the shorter, straighter and more vertical the edge. In neato/fdp, the strength of the spring."},
  {"width", "N", "double", "0.75", "Width of node, in inches. Minimum 0.01."},
  {"xdotversion", "G", "string", "", "Version of xdot used in output (xdot format)."},
  {"xlabel", "EN", "lblString", "", "External label for a node or edge, placed outside the node but near it, without affecting layout."},
  {"xlp", "NE", "point", "", "Position of an exterior label, in points. Output attribute."},
  {"z", "N", "double", "0.0", "Deprecated: z coordinate value for 3D layouts and displays."},
};

const unsigned GVAttributeCount = sizeof(GVAllAttributes) / sizeof(GVAllAttributes[0]);

static NSArray *words(NSString *s)
{
  return [s componentsSeparatedByString: @" "];
}

NSArray *GVNodeShapes(void)
{
  return words(@"box polygon ellipse oval circle point egg triangle plaintext "
    @"plain diamond trapezium parallelogram house pentagon hexagon septagon "
    @"octagon doublecircle doubleoctagon tripleoctagon invtriangle "
    @"invtrapezium invhouse Mdiamond Msquare Mcircle rect rectangle square "
    @"star none underline cylinder note tab folder box3d component promoter "
    @"cds terminator utr primersite restrictionsite fivepoverhang "
    @"threepoverhang noverhang assembly signature insulator ribosite rnastab "
    @"proteasesite proteinstab rpromoter rarrow larrow lpromoter record Mrecord");
}

NSArray *GVArrowShapes(void)
{
  return words(@"normal inv dot invdot odot invodot none tee empty invempty "
    @"diamond odiamond ediamond crow box obox open halfopen vee "
    @"lnormal rnormal onormal olnormal ornormal linv rinv oinv "
    @"lbox rbox lcrow rcrow ldiamond rdiamond oldiamond lvee rvee ltee rtee "
    @"invdotinv normalnormal dotodot curve icurve");
}

NSArray *GVNodeStyles(void)
{
  return words(@"solid dashed dotted bold rounded diagonals filled striped "
    @"wedged radial invis");
}

NSArray *GVEdgeStyles(void)
{
  return words(@"solid dashed dotted bold invis tapered");
}

NSArray *GVClusterStyles(void)
{
  return words(@"solid dashed dotted bold rounded filled striped radial");
}

NSArray *GVValuesForAttribute(NSString *a)
{
  if ([a isEqualToString: @"shape"]) return GVNodeShapes();
  if ([a isEqualToString: @"arrowhead"] || [a isEqualToString: @"arrowtail"])
    return GVArrowShapes();
  if ([a isEqualToString: @"style"])
    return words(@"solid dashed dotted bold rounded diagonals filled striped "
                 @"wedged radial invis tapered");
  if ([a isEqualToString: @"rankdir"]) return words(@"TB LR BT RL");
  if ([a isEqualToString: @"dir"]) return words(@"forward back both none");
  if ([a isEqualToString: @"rank"]) return words(@"same min source max sink");
  if ([a isEqualToString: @"splines"])
    return words(@"true false none line polyline curved ortho spline compound");
  if ([a isEqualToString: @"overlap"])
    return words(@"true false scale prism voronoi scalexy compress vpsc ortho "
                 @"orthoxy ortho_yx portho ipsep");
  if ([a isEqualToString: @"layout"])
    return words(@"dot neato fdp sfdp twopi circo osage patchwork");
  if ([a isEqualToString: @"outputorder"])
    return words(@"breadthfirst nodesfirst edgesfirst");
  if ([a isEqualToString: @"labelloc"]) return words(@"t c b");
  if ([a isEqualToString: @"labeljust"]) return words(@"l c r");
  if ([a isEqualToString: @"ordering"]) return words(@"out in");
  if ([a isEqualToString: @"clusterrank"]) return words(@"local global none");
  if ([a isEqualToString: @"ratio"]) return words(@"fill compress expand auto");
  if ([a isEqualToString: @"mode"]) return words(@"major KK sgd hier ipsep spring maxent");
  if ([a isEqualToString: @"model"]) return words(@"shortpath circuit subset mds");
  if ([a isEqualToString: @"packmode"]) return words(@"node clust graph array");
  if ([a isEqualToString: @"pagedir"]) return words(@"BL BR TL TR RB RT LB LT");
  if ([a isEqualToString: @"imagepos"]) return words(@"tl tc tr ml mc mr bl bc br");
  if ([a isEqualToString: @"imagescale"]) return words(@"false true width height both");
  if ([a isEqualToString: @"headport"] || [a isEqualToString: @"tailport"])
    return words(@"n ne e se s sw w nw c _");
  if ([a isEqualToString: @"smoothing"])
    return words(@"none avg_dist graph_dist power_dist rng spring triangle");
  if ([a isEqualToString: @"quadtree"]) return words(@"normal fast none");
  if ([a isEqualToString: @"fixedsize"]) return words(@"false true shape");
  {
    const GVAttrInfo *i = GVLookupAttribute(a);
    if (i && strcmp(i->type, "bool") == 0)
      return words(@"true false");
  }
  return nil;
}

const GVAttrInfo *GVLookupAttribute(NSString *name)
{
  unsigned i;
  const char *n = [name UTF8String];
  for (i = 0; i < GVAttributeCount; i++)
    if (strcmp(GVAllAttributes[i].name, n) == 0)
      return &GVAllAttributes[i];
  return NULL;
}

/* ------------------------------------------------------------------ */

@implementation GVAttributePanel

+ (GVAttributePanel *) sharedPanel
{
  static GVAttributePanel *p = nil;
  if (p == nil)
    p = [GVAttributePanel new];
  return p;
}

- (void) filter: (id)sender
{
  NSString *q = [[search stringValue] lowercaseString];
  NSString *kinds[] = { nil, @"G", @"C", @"S", @"N", @"E" };
  NSInteger k = [kindPopup indexOfSelectedItem];
  unsigned i;

  [rows removeAllObjects];
  for (i = 0; i < GVAttributeCount; i++)
    {
      const GVAttrInfo *a = &GVAllAttributes[i];
      NSString *nm = [[NSString stringWithUTF8String: a->name] lowercaseString];
      NSString *ds = [[NSString stringWithUTF8String: a->desc] lowercaseString];
      if (k > 0 && k < 6 && strchr(a->usedBy, [kinds[k] characterAtIndex: 0]) == NULL)
        continue;
      if ([q length] && [nm rangeOfString: q].location == NSNotFound
          && [ds rangeOfString: q].location == NSNotFound)
        continue;
      [rows addObject: [NSNumber numberWithUnsignedInt: i]];
    }
  [table reloadData];
  [table deselectAll: nil];
  [descView setString: @""];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  [self filter: nil];
}

- (id) init
{
  NSView *cv;
  NSScrollView *sv, *dsv;
  NSTableColumn *col;
  NSTextField *l;
  NSArray *cols;
  NSUInteger i;

  self = [super init];
  rows = [NSMutableArray new];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(120, 120, 640, 520)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                              | NSResizableWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: YES];
  [panel setTitle: @"Attribute Reference"];
  [panel setReleasedWhenClosed: NO];
  [panel setFrameAutosaveName: @"AttributeReference"];
  cv = [panel contentView];

  l = [[[NSTextField alloc] initWithFrame: NSMakeRect(8, 490, 50, 20)] autorelease];
  [l setStringValue: @"Search:"];
  [l setEditable: NO]; [l setBezeled: NO]; [l setDrawsBackground: NO];
  [l setAutoresizingMask: NSViewMinYMargin];
  [cv addSubview: l];
  search = [[NSTextField alloc] initWithFrame: NSMakeRect(60, 490, 330, 22)];
  [search setDelegate: self];
  [search setTarget: self];
  [search setAction: @selector(filter:)];
  [search setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  [cv addSubview: search];
  kindPopup = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(400, 488, 230, 24)];
  [kindPopup addItemsWithTitles: [NSArray arrayWithObjects: @"All objects",
     @"Graphs (G)", @"Clusters (C)", @"Subgraphs (S)", @"Nodes (N)",
     @"Edges (E)", nil]];
  [kindPopup setTarget: self];
  [kindPopup setAction: @selector(filter:)];
  [kindPopup setAutoresizingMask: NSViewMinYMargin | NSViewMinXMargin];
  [cv addSubview: kindPopup];

  sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(8, 150, 624, 330)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  table = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
  cols = [NSArray arrayWithObjects: @"name", @"usedBy", @"type", @"default", nil];
  for (i = 0; i < [cols count]; i++)
    {
      NSString *ident = [cols objectAtIndex: i];
      float w[] = { 140, 60, 140, 260 };
      NSString *t[] = { @"Name", @"Used by", @"Type", @"Default" };
      col = [[[NSTableColumn alloc] initWithIdentifier: ident] autorelease];
      [[col headerCell] setStringValue: t[i]];
      [col setWidth: w[i]];
      [col setEditable: NO];
      [table addTableColumn: col];
    }
  [table setDataSource: self];
  [table setDelegate: self];
  [table setTarget: self];
  [table setDoubleAction: @selector(insert:)];
  [sv setDocumentView: table];
  [cv addSubview: sv];

  dsv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(8, 40, 624, 104)] autorelease];
  [dsv setHasVerticalScroller: YES];
  [dsv setBorderType: NSBezelBorder];
  [dsv setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  descView = [[NSTextView alloc] initWithFrame: [[dsv contentView] bounds]];
  [descView setEditable: NO];
  [descView setAutoresizingMask: NSViewWidthSizable];
  [dsv setDocumentView: descView];
  [cv addSubview: dsv];

  {
    NSButton *b = [[[NSButton alloc] initWithFrame: NSMakeRect(452, 8, 180, 26)] autorelease];
    [b setTitle: @"Insert in Document"];
    [b setTarget: self];
    [b setAction: @selector(insert:)];
    [b setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: b];
    l = [[[NSTextField alloc] initWithFrame: NSMakeRect(8, 10, 440, 20)] autorelease];
    [l setStringValue: @"G graph, C cluster, S subgraph, N node, E edge. "
                       @"Double-click inserts name=default."];
    [l setEditable: NO]; [l setBezeled: NO]; [l setDrawsBackground: NO];
    [l setFont: [NSFont systemFontOfSize: 10]];
    [l setAutoresizingMask: NSViewMaxYMargin | NSViewWidthSizable];
    [cv addSubview: l];
  }
  [self filter: nil];
  return self;
}

- (void) show
{
  [panel makeKeyAndOrderFront: nil];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  return [rows count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)r
{
  const GVAttrInfo *a = &GVAllAttributes[[[rows objectAtIndex: r] unsignedIntValue]];
  NSString *ident = [c identifier];
  if ([ident isEqualToString: @"name"]) return [NSString stringWithUTF8String: a->name];
  if ([ident isEqualToString: @"usedBy"]) return [NSString stringWithUTF8String: a->usedBy];
  if ([ident isEqualToString: @"type"]) return [NSString stringWithUTF8String: a->type];
  return [NSString stringWithUTF8String: a->def];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  NSInteger r = [table selectedRow];
  const GVAttrInfo *a;
  NSArray *vals;
  NSMutableString *s;
  if (r < 0 || r >= (NSInteger)[rows count])
    return;
  a = &GVAllAttributes[[[rows objectAtIndex: r] unsignedIntValue]];
  s = [NSMutableString stringWithFormat: @"%s  (used by %s; type %s; default %s)\n\n%s",
                       a->name, a->usedBy, a->type, *a->def ? a->def : "none", a->desc];
  vals = GVValuesForAttribute([NSString stringWithUTF8String: a->name]);
  if (vals)
    [s appendFormat: @"\n\nValues: %@", [vals componentsJoinedByString: @", "]];
  [descView setString: s];
}

- (void) insert: (id)sender
{
  NSInteger r = [table selectedRow];
  const GVAttrInfo *a;
  NSString *txt, *def;
  if (r < 0)
    {
      NSBeep();
      return;
    }
  a = &GVAllAttributes[[[rows objectAtIndex: r] unsignedIntValue]];
  def = [NSString stringWithUTF8String: a->def];
  if ([def rangeOfString: @" "].location != NSNotFound
      || [def rangeOfString: @"("].location != NSNotFound
      || [def rangeOfString: @"/"].location != NSNotFound
      || [def rangeOfString: @"<"].location != NSNotFound)
    def = @"";
  txt = [NSString stringWithFormat: @"%s=\"%@\"", a->name, def];
  [NSApp sendAction: @selector(insertSnippet:) to: nil from: txt];
}
@end
