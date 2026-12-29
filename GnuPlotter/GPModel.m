#import "GPModel.h"
#import "GPUtil.h"

NSString *GPAxisNames[] = { @"x", @"y", @"z", @"x2", @"y2", @"cb",
                            @"r", @"t", @"u", @"v" };
int GPAxisCount = 10;

NSArray *GPPlotStyles2D(void)
{
  return [NSArray arrayWithObjects: @"(default)",
    @"lines", @"points", @"linespoints", @"impulses", @"dots",
    @"steps", @"fsteps", @"histeps", @"fillsteps",
    @"errorbars", @"xerrorbars", @"yerrorbars", @"xyerrorbars",
    @"errorlines", @"xerrorlines", @"yerrorlines", @"xyerrorlines",
    @"boxes", @"boxerrorbars", @"boxxyerror", @"boxplot",
    @"candlesticks", @"financebars", @"filledcurves", @"histograms",
    @"image", @"rgbimage", @"rgbalpha", @"labels", @"vectors", @"arrows",
    @"circles", @"ellipses", @"polygons", @"parallelaxes", @"spiderplot",
    @"table", nil];
}

NSArray *GPPlotStyles3D(void)
{
  return [NSArray arrayWithObjects: @"(default)",
    @"lines", @"points", @"linespoints", @"impulses", @"dots",
    @"pm3d", @"zerrorfill", @"boxes", @"circles", @"labels", @"vectors",
    @"image", @"rgbimage", @"rgbalpha", @"polygons", @"isosurface",
    @"contourfill", @"table", nil];
}

NSArray *GPSmoothOptions(void)
{
  return [NSArray arrayWithObjects: @"(none)", @"unique", @"frequency",
    @"fnormal", @"cumulative", @"cnormal", @"kdensity", @"csplines",
    @"acsplines", @"mcsplines", @"path", @"bezier", @"sbezier",
    @"unwrap", @"bins", @"convexhull", @"zsort", nil];
}

NSArray *GPKeyPositions(void)
{
  return [NSArray arrayWithObjects: @"(default)", @"top right", @"top left",
    @"top center", @"bottom right", @"bottom left", @"bottom center",
    @"center right", @"center left", @"center center", @"above", @"below",
    @"left", @"right", nil];
}

NSArray *GPPaletteNames(void)
{
  return [NSArray arrayWithObjects: @"(default)", @"gray", @"color",
    @"rainbow", @"ocean", @"hot", @"AFM hot", @"HSV", @"cubehelix",
    @"viridis", @"magma", @"inferno", @"jet", @"blue-white-red", nil];
}

NSArray *GPObjectTypes(void)
{
  return [NSArray arrayWithObjects: @"label", @"arrow", @"rectangle",
    @"circle", @"ellipse", @"polygon", nil];
}

static NSString *paletteSpec(NSString *name)
{
  static NSDictionary *d = nil;
  if (d == nil)
    d = [[NSDictionary alloc] initWithObjectsAndKeys:
      @"gray", @"gray",
      @"color rgbformulae 7,5,15", @"color",
      @"color rgbformulae 33,13,10", @"rainbow",
      @"color rgbformulae 23,28,3", @"ocean",
      @"color rgbformulae 21,22,23", @"hot",
      @"color rgbformulae 34,35,36", @"AFM hot",
      @"color model HSV rgbformulae 3,2,2", @"HSV",
      @"color cubehelix start 0.5 cycles -1.5 saturation 1", @"cubehelix",
      @"color defined (0 '#440154', 1 '#472c7a', 2 '#3b518b', 3 '#2c718e', 4 '#21908d', 5 '#27ad81', 6 '#5cc863', 7 '#aadc32', 8 '#fde725')", @"viridis",
      @"color defined (0 '#000004', 1 '#1c1044', 2 '#4f127b', 3 '#812581', 4 '#b5367a', 5 '#e55964', 6 '#fb8761', 7 '#fec287', 8 '#fcfdbf')", @"magma",
      @"color defined (0 '#000004', 1 '#1f0c48', 2 '#550f6d', 3 '#88226a', 4 '#ba3655', 5 '#e35933', 6 '#f98e09', 7 '#f9cb35', 8 '#fcffa4')", @"inferno",
      @"color defined (0 '#000090', 1 '#000fff', 2 '#0090ff', 3 '#0fffee', 4 '#90ff70', 5 '#ffee00', 6 '#ff7000', 7 '#ee0000', 8 '#7f0000')", @"jet",
      @"color defined (0 'blue', 1 'white', 2 'red')", @"blue-white-red",
      nil];
  return [d objectForKey: name];
}

/* ------------------------------------------------------------------ */

NSMutableDictionary *GPNewPanel(void)
{
  NSMutableDictionary *p = [NSMutableDictionary dictionary];
  [p setObject: [NSMutableArray array] forKey: @"elements"];
  [p setObject: [NSMutableArray array] forKey: @"objects"];
  [p setObject: @"Panel" forKey: @"name"];
  return p;
}

NSMutableDictionary *GPNewDocument(void)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSMutableDictionary *p = GPNewPanel();
  [[p objectForKey: @"elements"] addObject: GPNewFunctionElement(@"sin(x)")];
  [p setObject: @"Panel 1" forKey: @"name"];
  [d setObject: [NSMutableArray arrayWithObject: p] forKey: @"panels"];
  [d setObject: [NSMutableArray array] forKey: @"datablocks"];
  [d setObject: @"0" forKey: @"panel.index"];
  [d setObject: @"2" forKey: @"mp.rows"];
  [d setObject: @"1" forKey: @"mp.cols"];
  [d setObject: @"1" forKey: @"fit.include"];
  return d;
}

NSMutableDictionary *GPNewFunctionElement(NSString *expr)
{
  NSMutableDictionary *e = [NSMutableDictionary dictionary];
  [e setObject: @"1" forKey: @"on"];
  [e setObject: @"function" forKey: @"kind"];
  [e setObject: expr ? expr : @"" forKey: @"expr"];
  [e setObject: @"auto" forKey: @"title.mode"];
  return e;
}

NSMutableDictionary *GPNewDataElement(NSString *source)
{
  NSMutableDictionary *e = [NSMutableDictionary dictionary];
  [e setObject: @"1" forKey: @"on"];
  [e setObject: @"data" forKey: @"kind"];
  [e setObject: source ? source : @"" forKey: @"expr"];
  [e setObject: @"1:2" forKey: @"using"];
  [e setObject: @"linespoints" forKey: @"style"];
  [e setObject: @"auto" forKey: @"title.mode"];
  return e;
}

NSMutableDictionary *GPNewObject(NSString *type)
{
  NSMutableDictionary *o = [NSMutableDictionary dictionary];
  [o setObject: @"1" forKey: @"on"];
  [o setObject: type forKey: @"type"];
  if ([type isEqual: @"label"])
    {
      [o setObject: @"Label" forKey: @"text"];
      [o setObject: @"graph 0.5,0.5" forKey: @"pos1"];
    }
  else if ([type isEqual: @"arrow"])
    {
      [o setObject: @"graph 0.2,0.2" forKey: @"pos1"];
      [o setObject: @"graph 0.5,0.5" forKey: @"pos2"];
      [o setObject: @"head" forKey: @"head"];
    }
  else if ([type isEqual: @"rectangle"])
    {
      [o setObject: @"graph 0.1,0.1" forKey: @"pos1"];
      [o setObject: @"graph 0.3,0.3" forKey: @"pos2"];
      [o setObject: @"0.3" forKey: @"fill"];
    }
  else if ([type isEqual: @"circle"])
    {
      [o setObject: @"graph 0.5,0.5" forKey: @"pos1"];
      [o setObject: @"graph 0.1" forKey: @"pos2"];
    }
  else if ([type isEqual: @"ellipse"])
    {
      [o setObject: @"graph 0.5,0.5" forKey: @"pos1"];
      [o setObject: @"graph 0.3,0.1" forKey: @"pos2"];
    }
  else if ([type isEqual: @"polygon"])
    {
      [o setObject: @"graph 0.1,0.1" forKey: @"pos1"];
      [o setObject: @"graph 0.3,0.1 to graph 0.2,0.3 to graph 0.1,0.1" forKey: @"pos2"];
    }
  return o;
}

id GPMutableDeepCopy(id plist)
{
  if ([plist isKindOfClass: [NSDictionary class]])
    {
      NSMutableDictionary *m = [NSMutableDictionary dictionary];
      NSEnumerator *e = [plist keyEnumerator];
      id k;
      while ((k = [e nextObject]) != nil)
        [m setObject: GPMutableDeepCopy([plist objectForKey: k]) forKey: k];
      return m;
    }
  if ([plist isKindOfClass: [NSArray class]])
    {
      NSMutableArray *m = [NSMutableArray array];
      NSEnumerator *e = [plist objectEnumerator];
      id o;
      while ((o = [e nextObject]) != nil)
        [m addObject: GPMutableDeepCopy(o)];
      return m;
    }
  if ([plist isKindOfClass: [NSNumber class]])
    return [plist boolValue] ? @"1" : @"";
  return [[plist copy] autorelease];
}

/* ------------------------------------------------------------------ */

static NSString *V(NSDictionary *d, NSString *k)
{
  return GPStr([d objectForKey: k]);
}

static BOOL B(NSDictionary *d, NSString *k)
{
  return GPBool([d objectForKey: k]);
}

static NSString *dataSource(NSString *src)
{
  if ([src hasPrefix: @"$"] || [src hasPrefix: @"'"] || [src hasPrefix: @"\""]
      || [src isEqual: @"-"] || [src isEqual: @"+"] || [src isEqual: @"++"])
    return src;
  return GPSQuote(src);
}

NSString *GPElementSummary(NSDictionary *e)
{
  NSString *expr = V(e, @"expr");
  NSString *style = V(e, @"style");
  NSString *s = [V(e, @"kind") isEqual: @"data"]
    ? [NSString stringWithFormat: @"%@ u %@", dataSource(expr), V(e, @"using")]
    : expr;
  if ([style length])
    s = [s stringByAppendingFormat: @"  w %@", style];
  return s;
}

NSString *GPObjectSummary(NSDictionary *o)
{
  NSString *t = V(o, @"type");
  if ([t isEqual: @"label"])
    return [NSString stringWithFormat: @"\"%@\" at %@", V(o, @"text"), V(o, @"pos1")];
  if ([t isEqual: @"arrow"] || [t isEqual: @"rectangle"])
    return [NSString stringWithFormat: @"%@ -> %@", V(o, @"pos1"), V(o, @"pos2")];
  return [NSString stringWithFormat: @"%@  %@", V(o, @"pos1"), V(o, @"pos2")];
}

/* ------------------------------------------------------------------ */

static void addColor(NSMutableString *s, NSDictionary *d, NSString *onKey,
                     NSString *key, NSString *kw)
{
  if (B(d, onKey) && [V(d, key) length])
    [s appendFormat: @" %@ rgb \"%@\"", kw, V(d, key)];
}

static NSString *K(NSString *a, NSString *k)
{
  return [NSString stringWithFormat: @"%@.%@", a, k];
}

static void axisCommands(NSMutableString *s, NSDictionary *p, NSString *a,
                         NSDictionary *zoom)
{
  NSString *min = V(p, K(a, @"min")), *max = V(p, K(a, @"max"));
  BOOL isRange = [a isEqual: @"r"] || [a isEqual: @"t"]
    || [a isEqual: @"u"] || [a isEqual: @"v"];
  NSString *t;

  if (zoom && [zoom objectForKey: K(a, @"min")])
    {
      min = [zoom objectForKey: K(a, @"min")];
      max = [zoom objectForKey: K(a, @"max")];
    }
  if ([min length] || [max length] || B(p, K(a, @"reverse"))
      || B(p, K(a, @"noextend")))
    {
      [s appendFormat: @"set %@range [%@:%@]%@%@\n", a,
         [min length] ? min : @"*", [max length] ? max : @"*",
         B(p, K(a, @"reverse")) ? @" reverse" : @"",
         B(p, K(a, @"noextend")) ? @" noextend" : @""];
    }
  if (isRange)
    return;

  if (B(p, K(a, @"time")))
    [s appendFormat: @"set %@data time\n", a];
  if (B(p, K(a, @"log")))
    [s appendFormat: @"set logscale %@ %@\n", a, V(p, K(a, @"logbase"))];

  if ([(t = V(p, K(a, @"label"))) length])
    {
      [s appendFormat: @"set %@label %@", a, GPQuote(t)];
      if ([V(p, K(a, @"labelfont")) length])
        [s appendFormat: @" font %@", GPQuote(V(p, K(a, @"labelfont")))];
      if ([V(p, K(a, @"labeloffset")) length])
        [s appendFormat: @" offset %@", V(p, K(a, @"labeloffset"))];
      if ([V(p, K(a, @"labelrotate")) length])
        [s appendFormat: @" rotate by %@", V(p, K(a, @"labelrotate"))];
      addColor(s, p, K(a, @"labelcolorOn"), K(a, @"labelcolor"), @"textcolor");
      [s appendString: @"\n"];
    }

  t = V(p, K(a, @"tics"));
  if ([t isEqual: @"off"])
    [s appendFormat: @"unset %@tics\n", a];
  else
    {
      NSMutableString *o = [NSMutableString string];
      if ([V(p, K(a, @"mirror")) length])
        [o appendFormat: @" %@", V(p, K(a, @"mirror"))];
      if ([V(p, K(a, @"ticsdir")) length])
        [o appendFormat: @" %@", V(p, K(a, @"ticsdir"))];
      if ([V(p, K(a, @"ticsrot")) length])
        [o appendFormat: @" rotate by %@", V(p, K(a, @"ticsrot"))];
      if ([V(p, K(a, @"ticsoffset")) length])
        [o appendFormat: @" offset %@", V(p, K(a, @"ticsoffset"))];
      if ([V(p, K(a, @"ticsfont")) length])
        [o appendFormat: @" font %@", GPQuote(V(p, K(a, @"ticsfont")))];
      if ([V(p, K(a, @"ticsscale")) length])
        [o appendFormat: @" scale %@", V(p, K(a, @"ticsscale"))];
      addColor(o, p, K(a, @"ticscolorOn"), K(a, @"ticscolor"), @"textcolor");
      if ([V(p, K(a, @"ticsincr")) length])
        [o appendFormat: @" %@", V(p, K(a, @"ticsincr"))];
      if ([t isEqual: @"on"] || [o length])
        [s appendFormat: @"set %@tics%@\n", a, o];
      if ([V(p, K(a, @"ticslist")) length])
        {
          NSString *l = V(p, K(a, @"ticslist"));
          if (![l hasPrefix: @"("])
            l = [NSString stringWithFormat: @"(%@)", l];
          [s appendFormat: @"set %@tics add %@\n", a, l];
        }
    }
  if ([V(p, K(a, @"format")) length])
    [s appendFormat: @"set format %@ %@\n", a, GPQuote(V(p, K(a, @"format")))];
  if (B(p, K(a, @"mtics")))
    [s appendFormat: @"set m%@tics %@\n", a, V(p, K(a, @"mticsn"))];
  if (B(p, K(a, @"zeroaxis")) && ![a isEqual: @"cb"])
    [s appendFormat: @"set %@zeroaxis\n", a];
  if ([V(p, K(a, @"link")) length]
      && ([a isEqual: @"x2"] || [a isEqual: @"y2"]))
    [s appendFormat: @"set link %@ %@\n", a,
       [V(p, K(a, @"link")) isEqual: @"1"] ? @"" : V(p, K(a, @"link"))];
  if ([V(p, K(a, @"extra")) length])
    [s appendFormat: @"%@\n", V(p, K(a, @"extra"))];
}

static NSString *objectCommand(NSDictionary *o, int labelN, int arrowN, int objN)
{
  NSString *t = V(o, @"type");
  NSMutableString *s = [NSMutableString string];
  NSString *layer = V(o, @"layer");

  if ([t isEqual: @"label"])
    {
      [s appendFormat: @"set label %d %@ at %@", labelN, GPQuote(V(o, @"text")),
         [V(o, @"pos1") length] ? V(o, @"pos1") : @"graph 0.5,0.5"];
      if ([V(o, @"align") length])
        [s appendFormat: @" %@", V(o, @"align")];
      if ([V(o, @"angle") length])
        [s appendFormat: @" rotate by %@", V(o, @"angle")];
      if ([V(o, @"font") length])
        [s appendFormat: @" font %@", GPQuote(V(o, @"font"))];
      addColor(s, o, @"colorOn", @"color", @"textcolor");
      if ([layer length] && ![layer isEqual: @"behind"])
        [s appendFormat: @" %@", layer];
    }
  else if ([t isEqual: @"arrow"])
    {
      [s appendFormat: @"set arrow %d from %@ to %@", arrowN,
         V(o, @"pos1"), V(o, @"pos2")];
      if ([V(o, @"head") length])
        [s appendFormat: @" %@", V(o, @"head")];
      addColor(s, o, @"colorOn", @"color", @"lc");
      if ([V(o, @"width") length])
        [s appendFormat: @" lw %@", V(o, @"width")];
      if ([layer length])
        [s appendFormat: @" %@", layer];
    }
  else
    {
      [s appendFormat: @"set object %d ", objN];
      if ([t isEqual: @"rectangle"])
        [s appendFormat: @"rectangle from %@ to %@", V(o, @"pos1"), V(o, @"pos2")];
      else if ([t isEqual: @"circle"])
        {
          [s appendFormat: @"circle at %@ size %@", V(o, @"pos1"), V(o, @"pos2")];
          if ([V(o, @"angle") length])
            [s appendFormat: @" arc [%@]", V(o, @"angle")];
        }
      else if ([t isEqual: @"ellipse"])
        {
          [s appendFormat: @"ellipse at %@ size %@", V(o, @"pos1"), V(o, @"pos2")];
          if ([V(o, @"angle") length])
            [s appendFormat: @" angle %@", V(o, @"angle")];
        }
      else if ([t isEqual: @"polygon"])
        [s appendFormat: @"polygon from %@ to %@", V(o, @"pos1"), V(o, @"pos2")];
      if ([layer length])
        [s appendFormat: @" %@", layer];
      addColor(s, o, @"colorOn", @"color", @"fillcolor");
      if ([V(o, @"fill") length])
        {
          NSString *f = V(o, @"fill");
          if ([f isEqual: @"empty"] || [f hasPrefix: @"pattern"]
              || [f hasPrefix: @"solid"] || [f hasPrefix: @"transparent"])
            [s appendFormat: @" fillstyle %@", f];
          else
            [s appendFormat: @" fillstyle solid %@", f];
        }
      if ([V(o, @"width") length])
        [s appendFormat: @" lw %@", V(o, @"width")];
    }
  if ([V(o, @"extra") length])
    [s appendFormat: @" %@", V(o, @"extra")];
  [s appendString: @"\n"];
  return s;
}

static NSString *elementSpec(NSDictionary *e)
{
  NSMutableString *s = [NSMutableString string];
  NSString *t, *mode;
  BOOL isData = [V(e, @"kind") isEqual: @"data"];

  if ([V(e, @"iter") length])
    [s appendFormat: @"%@ ", V(e, @"iter")];
  if ([V(e, @"range") length])
    {
      NSString *r = V(e, @"range");
      if (![r hasPrefix: @"["])
        r = [NSString stringWithFormat: @"[%@]", r];
      [s appendFormat: @"%@ ", r];
    }
  if (isData)
    {
      [s appendString: dataSource(V(e, @"expr"))];
      if ([V(e, @"binary") length])
        [s appendFormat: @" binary %@", V(e, @"binary")];
      if ([V(e, @"matrix") length])
        [s appendFormat: @" %@", V(e, @"matrix")];
      if ([V(e, @"index") length])
        [s appendFormat: @" index %@", V(e, @"index")];
      if ([V(e, @"every") length])
        [s appendFormat: @" every %@", V(e, @"every")];
      if ([V(e, @"skip") length])
        [s appendFormat: @" skip %@", V(e, @"skip")];
      if ([V(e, @"using") length])
        [s appendFormat: @" using %@", V(e, @"using")];
      if ([V(e, @"smooth") length])
        [s appendFormat: @" smooth %@", V(e, @"smooth")];
      if ([V(e, @"dataextra") length])
        [s appendFormat: @" %@", V(e, @"dataextra")];
    }
  else
    [s appendString: [V(e, @"expr") length] ? V(e, @"expr") : @"0"];

  if ([V(e, @"axes") length])
    [s appendFormat: @" axes %@", V(e, @"axes")];

  mode = V(e, @"title.mode");
  if ([mode isEqual: @"custom"])
    [s appendFormat: @" title %@", GPQuote(V(e, @"title"))];
  else if ([mode isEqual: @"notitle"])
    [s appendString: @" notitle"];
  else if ([mode isEqual: @"columnheader"])
    [s appendString: [V(e, @"title") length]
       ? [NSString stringWithFormat: @" title columnheader(%@)", V(e, @"title")]
       : @" title columnheader"];

  if ([(t = V(e, @"style")) length])
    {
      [s appendFormat: @" with %@", t];
      if ([V(e, @"styleopts") length])
        [s appendFormat: @" %@", V(e, @"styleopts")];
    }

  t = V(e, @"lc.mode");
  if ([t isEqual: @"rgb"] && [V(e, @"lc") length])
    [s appendFormat: @" lc rgb \"%@\"", V(e, @"lc")];
  else if ([t isEqual: @"palette"])
    [s appendString: @" lc palette"];
  else if ([t isEqual: @"variable"])
    [s appendString: @" lc variable"];
  else if ([t isEqual: @"rgb variable"])
    [s appendString: @" lc rgb variable"];
  else if ([t hasPrefix: @"linetype"] && [V(e, @"lt") length])
    [s appendFormat: @" lt %@", V(e, @"lt")];
  if ([V(e, @"ls") length])
    [s appendFormat: @" ls %@", V(e, @"ls")];
  if ([V(e, @"lw") length])
    [s appendFormat: @" lw %@", V(e, @"lw")];
  if ([V(e, @"dt") length])
    [s appendFormat: @" dt %@", V(e, @"dt")];
  if ([V(e, @"pt") length])
    [s appendFormat: @" pt %@", V(e, @"pt")];
  if ([V(e, @"ps") length])
    [s appendFormat: @" ps %@", V(e, @"ps")];
  if ([V(e, @"pi") length])
    [s appendFormat: @" pi %@", V(e, @"pi")];

  t = V(e, @"fill");
  if ([t length])
    {
      [s appendFormat: @" fs %@", t];
      if (([t hasSuffix: @"solid"]) && [V(e, @"fill.density") length])
        [s appendFormat: @" %@", V(e, @"fill.density")];
      else if ([t isEqual: @"pattern"] && [V(e, @"fill.density") length])
        [s appendFormat: @" %@", V(e, @"fill.density")];
      if ([V(e, @"fill.border") length])
        [s appendFormat: @" %@", V(e, @"fill.border")];
    }
  if ([V(e, @"extra") length])
    [s appendFormat: @" %@", V(e, @"extra")];
  return s;
}

NSString *GPScriptForPanel(NSDictionary *p, NSDictionary *zoom)
{
  NSMutableString *s = [NSMutableString string];
  BOOL is3D = [V(p, @"kind") isEqual: @"splot"];
  NSString *t;
  NSMutableArray *gridItems = [NSMutableArray array];
  NSEnumerator *en;
  NSDictionary *d;
  int i, ln = 1, an = 1, on = 1;

  /* --- global modes --- */
  if (B(p, @"angles.deg"))
    [s appendString: @"set angles degrees\n"];
  if (B(p, @"polar"))
    [s appendString: @"set polar\n"];
  if (B(p, @"parametric"))
    [s appendString: @"set parametric\n"];
  if ([(t = V(p, @"samples")) length])
    [s appendFormat: @"set samples %@\n", t];
  if ([(t = V(p, @"isosamples")) length])
    [s appendFormat: @"set isosamples %@\n", t];
  if ([(t = V(p, @"df.sep")) length])
    {
      if ([t isEqual: @"comma"] || [t isEqual: @"tab"] || [t isEqual: @"whitespace"])
        [s appendFormat: @"set datafile separator %@\n", t];
      else if ([t isEqual: @"semicolon"])
        [s appendString: @"set datafile separator \";\"\n"];
      else
        [s appendFormat: @"set datafile separator %@\n", GPQuote(t)];
    }
  if ([(t = V(p, @"df.missing")) length])
    [s appendFormat: @"set datafile missing %@\n", GPQuote(t)];
  if ([(t = V(p, @"df.comments")) length])
    [s appendFormat: @"set datafile commentschars %@\n", GPQuote(t)];
  if (B(p, @"df.columnheaders"))
    [s appendString: @"set datafile columnheaders\n"];
  if ([(t = V(p, @"timefmt")) length])
    [s appendFormat: @"set timefmt %@\n", GPQuote(t)];
  if (B(p, @"decimal.locale"))
    [s appendString: @"set decimalsign locale\n"];

  /* --- title --- */
  if ([(t = V(p, @"title")) length])
    {
      [s appendFormat: @"set title %@", GPQuote(t)];
      if ([V(p, @"title.font") length])
        [s appendFormat: @" font %@", GPQuote(V(p, @"title.font"))];
      if ([V(p, @"title.offset") length])
        [s appendFormat: @" offset %@", V(p, @"title.offset")];
      addColor(s, p, @"title.colorOn", @"title.color", @"textcolor");
      if (B(p, @"title.enhancedOff"))
        [s appendString: @" noenhanced"];
      [s appendString: @"\n"];
    }

  /* --- key --- */
  if (B(p, @"key.off"))
    [s appendString: @"unset key\n"];
  else
    {
      NSMutableString *k = [NSMutableString string];
      if ([V(p, @"key.pos") length])
        [k appendFormat: @" %@", V(p, @"key.pos")];
      if (B(p, @"key.outside"))
        [k appendString: @" outside"];
      if (B(p, @"key.box"))
        [k appendString: @" box"];
      if (B(p, @"key.horizontal"))
        [k appendString: @" horizontal"];
      if (B(p, @"key.left"))
        [k appendString: @" Left"];
      if (B(p, @"key.reverse"))
        [k appendString: @" reverse"];
      if (B(p, @"key.opaque"))
        [k appendString: @" opaque"];
      if ([V(p, @"key.title") length])
        [k appendFormat: @" title %@", GPQuote(V(p, @"key.title"))];
      if ([V(p, @"key.font") length])
        [k appendFormat: @" font %@", GPQuote(V(p, @"key.font"))];
      if ([V(p, @"key.columns") length])
        [k appendFormat: @" maxcols %@", V(p, @"key.columns")];
      if ([V(p, @"key.samplen") length])
        [k appendFormat: @" samplen %@", V(p, @"key.samplen")];
      if ([V(p, @"key.spacing") length])
        [k appendFormat: @" spacing %@", V(p, @"key.spacing")];
      if ([V(p, @"key.extra") length])
        [k appendFormat: @" %@", V(p, @"key.extra")];
      if ([k length])
        [s appendFormat: @"set key%@\n", k];
    }

  /* --- size / margins / border --- */
  if (B(p, @"size.square"))
    [s appendString: @"set size square\n"];
  else if ([(t = V(p, @"size.ratio")) length])
    [s appendFormat: @"set size ratio %@\n", t];
  if ([V(p, @"size.w") length] && [V(p, @"size.h") length])
    [s appendFormat: @"set size %@,%@\n", V(p, @"size.w"), V(p, @"size.h")];
  if ([V(p, @"origin.x") length] && [V(p, @"origin.y") length])
    [s appendFormat: @"set origin %@,%@\n", V(p, @"origin.x"), V(p, @"origin.y")];
  if ([(t = V(p, @"margin.l")) length]) [s appendFormat: @"set lmargin %@\n", t];
  if ([(t = V(p, @"margin.r")) length]) [s appendFormat: @"set rmargin %@\n", t];
  if ([(t = V(p, @"margin.t")) length]) [s appendFormat: @"set tmargin %@\n", t];
  if ([(t = V(p, @"margin.b")) length]) [s appendFormat: @"set bmargin %@\n", t];
  if (B(p, @"border.off"))
    [s appendString: @"unset border\n"];
  else if ([V(p, @"border.bits") length] || [V(p, @"border.extra") length]
           || B(p, @"border.colorOn"))
    {
      [s appendFormat: @"set border %@", V(p, @"border.bits")];
      addColor(s, p, @"border.colorOn", @"border.color", @"lc");
      if ([V(p, @"border.extra") length])
        [s appendFormat: @" %@", V(p, @"border.extra")];
      [s appendString: @"\n"];
    }
  if ([(t = V(p, @"clip")) length])
    [s appendFormat: @"set clip %@\n", t];
  if ([(t = V(p, @"offsets")) length])
    [s appendFormat: @"set offsets %@\n", t];
  if ([(t = V(p, @"pointsize")) length])
    [s appendFormat: @"set pointsize %@\n", t];
  if (B(p, @"bg.on") && [V(p, @"bg.color") length])
    [s appendFormat: @"set object 9999 rectangle from screen 0,0 to screen 1,1 "
                     @"behind fillcolor rgb \"%@\" fillstyle solid 1.0 noborder\n",
       V(p, @"bg.color")];

  /* --- default styles --- */
  if ([(t = V(p, @"style.data")) length])
    [s appendFormat: @"set style data %@\n", t];
  if ([(t = V(p, @"style.function")) length])
    [s appendFormat: @"set style function %@\n", t];
  if ([(t = V(p, @"style.fill")) length])
    [s appendFormat: @"set style fill %@\n", t];
  if ([(t = V(p, @"boxwidth")) length])
    [s appendFormat: @"set boxwidth %@\n", t];
  if ([(t = V(p, @"style.hist")) length])
    {
      [s appendFormat: @"set style histogram %@", t];
      if ([V(p, @"hist.gap") length])
        [s appendFormat: @" gap %@", V(p, @"hist.gap")];
      [s appendString: @"\n"];
    }
  if ([(t = V(p, @"bars")) length])
    [s appendFormat: @"set bars %@\n", t];
  if ([(t = V(p, @"linestyles")) length])
    [s appendFormat: @"%@\n", t];

  /* --- axes --- */
  for (i = 0; i < GPAxisCount; i++)
    {
      NSString *a = GPAxisNames[i];
      axisCommands(s, p, a, zoom);
      if (B(p, K(a, @"grid")))
        [gridItems addObject: [a stringByAppendingString: @"tics"]];
      if (B(p, K(a, @"mgrid")))
        [gridItems addObject: [NSString stringWithFormat: @"m%@tics", a]];
    }
  if ([gridItems count] || B(p, @"grid.polar"))
    {
      [s appendFormat: @"set grid %@", [gridItems componentsJoinedByString: @" "]];
      if (B(p, @"grid.polar"))
        [s appendFormat: @" polar %@", V(p, @"grid.polarangle")];
      if ([V(p, @"grid.layer") length])
        [s appendFormat: @" %@", V(p, @"grid.layer")];
      if ([V(p, @"grid.style") length])
        [s appendFormat: @" %@", V(p, @"grid.style")];
      [s appendString: @"\n"];
    }

  /* --- 3D / colour --- */
  if (is3D)
    {
      if (zoom && [zoom objectForKey: @"view"])
        [s appendFormat: @"set view %@\n", [zoom objectForKey: @"view"]];
      else if (B(p, @"view.map"))
        [s appendString: @"set view map\n"];
      else if ([V(p, @"view.rotx") length] || [V(p, @"view.rotz") length])
        [s appendFormat: @"set view %@,%@,%@,%@\n",
           [V(p, @"view.rotx") length] ? V(p, @"view.rotx") : @"60",
           [V(p, @"view.rotz") length] ? V(p, @"view.rotz") : @"30",
           [V(p, @"view.scale") length] ? V(p, @"view.scale") : @"1",
           [V(p, @"view.scalez") length] ? V(p, @"view.scalez") : @"1"];
      if ([(t = V(p, @"view.equal")) length])
        [s appendFormat: @"set view equal %@\n", t];
      if (B(p, @"hidden3d"))
        [s appendFormat: @"set hidden3d %@\n", V(p, @"hidden3d.opts")];
      if (B(p, @"surface.off"))
        [s appendString: @"unset surface\n"];
      if ([(t = V(p, @"xyplane")) length])
        [s appendFormat: @"set xyplane %@\n", t];
      if (B(p, @"dgrid3d"))
        [s appendFormat: @"set dgrid3d %@\n", V(p, @"dgrid3d.spec")];
      if ([(t = V(p, @"contour")) length])
        {
          [s appendFormat: @"set contour %@\n", t];
          if ([V(p, @"cntr.levels") length])
            {
              NSString *l = V(p, @"cntr.levels");
              if ([l rangeOfCharacterFromSet: [NSCharacterSet letterCharacterSet]].location
                  == NSNotFound && [l rangeOfString: @","].location == NSNotFound)
                l = [@"auto " stringByAppendingString: l];
              [s appendFormat: @"set cntrparam levels %@\n", l];
            }
          if ([V(p, @"cntr.smooth") length])
            [s appendFormat: @"set cntrparam %@\n", V(p, @"cntr.smooth")];
          if ([V(p, @"cntr.label") length])
            [s appendFormat: @"set cntrlabel format %@\n", GPQuote(V(p, @"cntr.label"))];
        }
    }
  if (B(p, @"pm3d"))
    {
      [s appendString: @"set pm3d"];
      if ([V(p, @"pm3d.at") length])
        [s appendFormat: @" at %@", V(p, @"pm3d.at")];
      if ([V(p, @"pm3d.interp") length])
        [s appendFormat: @" interpolate %@", V(p, @"pm3d.interp")];
      if (B(p, @"pm3d.implicit"))
        [s appendString: @" implicit"];
      if ([V(p, @"pm3d.extra") length])
        [s appendFormat: @" %@", V(p, @"pm3d.extra")];
      [s appendString: @"\n"];
    }
  if ([(t = V(p, @"palette")) length] && paletteSpec(t))
    [s appendFormat: @"set palette %@\n", paletteSpec(t)];
  if (B(p, @"palette.neg"))
    [s appendString: @"set palette negative\n"];
  if ([(t = V(p, @"palette.extra")) length])
    [s appendFormat: @"set palette %@\n", t];
  if (B(p, @"colorbox.off"))
    [s appendString: @"unset colorbox\n"];
  else if ([(t = V(p, @"colorbox.extra")) length])
    [s appendFormat: @"set colorbox %@\n", t];

  /* --- objects --- */
  en = [[p objectForKey: @"objects"] objectEnumerator];
  while ((d = [en nextObject]) != nil)
    {
      NSString *type = V(d, @"type");
      if (!B(d, @"on"))
        continue;
      [s appendString: objectCommand(d, ln, an, on)];
      if ([type isEqual: @"label"]) ln++;
      else if ([type isEqual: @"arrow"]) an++;
      else on++;
    }

  /* --- free-form extra commands --- */
  if ([(t = V(p, @"extra")) length])
    [s appendFormat: @"%@\n", t];

  /* --- plot command --- */
  {
    NSMutableArray *specs = [NSMutableArray array];
    en = [[p objectForKey: @"elements"] objectEnumerator];
    while ((d = [en nextObject]) != nil)
      if (B(d, @"on"))
        [specs addObject: elementSpec(d)];
    if ([specs count])
      {
        NSString *pre = V(p, @"plot.ranges");
        [s appendFormat: @"%@ %@%@%@\n", is3D ? @"splot" : @"plot",
           pre, [pre length] ? @" " : @"",
           [specs componentsJoinedByString: @", \\\n     "]];
      }
    else
      [s appendString: @"# (no plot elements enabled)\n"];
  }
  return s;
}

static NSString *fitLHS(NSString *def)
{
  NSRange r = [def rangeOfString: @"="];
  if (r.location == NSNotFound)
    return def;
  return GPStr([def substringToIndex: r.location]);
}

NSString *GPFitCommands(NSDictionary *doc, BOOL quiet)
{
  NSMutableString *s = [NSMutableString string];
  NSString *func = V(doc, @"fit.func"), *src = V(doc, @"fit.source");
  NSString *via = V(doc, @"fit.via");
  NSString *t;
  if (![func length] || ![src length] || ![via length])
    return @"";
  [s appendFormat: @"%@\n", func];
  if ([(t = V(doc, @"fit.params")) length])
    [s appendFormat: @"%@\n", t];
  [s appendFormat: @"set fit %@nolog errorvariables\n", quiet ? @"quiet " : @""];
  if ([(t = V(doc, @"fit.limit")) length])
    [s appendFormat: @"set fit limit %@\n", t];
  if ([(t = V(doc, @"fit.maxiter")) length])
    [s appendFormat: @"set fit maxiter %@\n", t];
  [s appendString: @"fit "];
  if ([(t = V(doc, @"fit.range")) length])
    [s appendFormat: @"%@%@%@ ", [t hasPrefix: @"["] ? @"" : @"[", t,
       [t hasPrefix: @"["] ? @"" : @"]"];
  [s appendFormat: @"%@ %@", fitLHS(func), dataSource(src)];
  if ([(t = V(doc, @"fit.index")) length])
    [s appendFormat: @" index %@", t];
  if ([(t = V(doc, @"fit.using")) length])
    [s appendFormat: @" using %@", t];
  if ([(t = V(doc, @"fit.errors")) length])
    [s appendFormat: @" %@", t];
  [s appendFormat: @" via %@\n", via];
  return s;
}

static NSString *sanitizeRaw(NSString *script)
{
  NSMutableString *out = [NSMutableString string];
  NSEnumerator *e = [[script componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]) != nil)
    {
      NSString *t = GPStr(line);
      if ([t hasPrefix: @"set term"] || [t hasPrefix: @"set output"]
          || [t hasPrefix: @"set out "] || [t hasPrefix: @"pause"]
          || [t hasPrefix: @"set t "] || [t hasPrefix: @"set o "]
          || [t isEqual: @"set output"] || [t isEqual: @"set o"])
        [out appendFormat: @"# [GnuPlotter] %@\n", line];
      else
        [out appendFormat: @"%@\n", line];
    }
  return out;
}

NSString *GPScriptForDocument(NSDictionary *doc, NSDictionary *zoom)
{
  NSMutableString *s = [NSMutableString string];
  NSArray *panels = [doc objectForKey: @"panels"];
  NSEnumerator *e;
  NSDictionary *d;
  NSString *pre = V(doc, @"preamble");

  if ([V(doc, @"cwd") length])
    [s appendFormat: @"cd %@\n", GPSQuote(V(doc, @"cwd"))];
  [s appendString: @"reset\n"];
  e = [[doc objectForKey: @"datablocks"] objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      NSString *name = V(d, @"name");
      NSString *text = [d objectForKey: @"text"];
      if (![name length])
        continue;
      if (![name hasPrefix: @"$"])
        name = [@"$" stringByAppendingString: name];
      [s appendFormat: @"%@ << EOD\n%@%@EOD\n", name, text ? text : @"",
         [text hasSuffix: @"\n"] || ![text length] ? @"" : @"\n"];
    }

  if (B(doc, @"useRaw"))
    {
      if ([pre length])
        [s appendFormat: @"%@\n", pre];
      [s appendString: sanitizeRaw([doc objectForKey: @"rawScript"])];
      return s;
    }

  if ([pre length])
    [s appendFormat: @"%@\n", pre];
  if (B(doc, @"fit.include"))
    [s appendString: GPFitCommands(doc, YES)];

  if (B(doc, @"mp.on") && [panels count] > 0)
    {
      NSUInteger i;
      NSString *t;
      [s appendString: @"set multiplot"];
      if (!B(doc, @"mp.nolayout"))
        {
          [s appendFormat: @" layout %@,%@",
             [V(doc, @"mp.rows") length] ? V(doc, @"mp.rows") : @"1",
             [V(doc, @"mp.cols") length] ? V(doc, @"mp.cols") : @"1"];
          if (B(doc, @"mp.columnsfirst"))
            [s appendString: @" columnsfirst"];
          if (B(doc, @"mp.upwards"))
            [s appendString: @" upwards"];
          if ([(t = V(doc, @"mp.scale")) length])
            [s appendFormat: @" scale %@", t];
          if ([(t = V(doc, @"mp.offset")) length])
            [s appendFormat: @" offset %@", t];
          if ([(t = V(doc, @"mp.margins")) length])
            [s appendFormat: @" margins %@", t];
          if ([(t = V(doc, @"mp.spacing")) length])
            [s appendFormat: @" spacing %@", t];
        }
      if ([(t = V(doc, @"mp.title")) length])
        {
          [s appendFormat: @" title %@", GPQuote(t)];
          if ([V(doc, @"mp.font") length])
            [s appendFormat: @" font %@", GPQuote(V(doc, @"mp.font"))];
        }
      [s appendString: @"\n"];
      for (i = 0; i < [panels count]; i++)
        {
          d = [panels objectAtIndex: i];
          [s appendFormat: @"# --- %@ ---\n", V(d, @"name")];
          if (i > 0)
            {
              [s appendString: @"reset\n"];
              if ([pre length])
                [s appendFormat: @"%@\n", pre];
            }
          [s appendString: GPScriptForPanel(d, nil)];
        }
      [s appendString: @"unset multiplot\n"];
    }
  else if ([panels count] > 0)
    {
      NSUInteger idx = [V(doc, @"panel.index") intValue];
      if (idx >= [panels count])
        idx = 0;
      [s appendString: GPScriptForPanel([panels objectAtIndex: idx], zoom)];
    }
  return s;
}
