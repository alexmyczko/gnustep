#import "MapScript.h"

const GMProjection GMProjections[] = {
  { @"Mercator",                    @"M",  NO,  NO,  NO  },
  { @"Transverse Mercator",         @"T",  YES, NO,  NO  },
  { @"Miller cylindrical",          @"J",  YES, NO,  NO  },
  { @"Equidistant cylindrical",     @"Q",  YES, NO,  NO  },
  { @"Cassini",                     @"C",  YES, YES, NO  },
  { @"Robinson",                    @"N",  YES, NO,  NO  },
  { @"Mollweide",                   @"W",  YES, NO,  NO  },
  { @"Winkel Tripel",               @"R",  YES, NO,  NO  },
  { @"Hammer",                      @"H",  YES, NO,  NO  },
  { @"Eckert IV",                   @"Kf", YES, NO,  NO  },
  { @"Eckert VI",                   @"Ks", YES, NO,  NO  },
  { @"Sinusoidal",                  @"I",  YES, NO,  NO  },
  { @"Orthographic (globe)",        @"G",  YES, YES, NO  },
  { @"Lambert azimuthal equal-area",@"A",  YES, YES, NO  },
  { @"Azimuthal equidistant",       @"E",  YES, YES, NO  },
  { @"Stereographic",               @"S",  YES, YES, NO  },
  { @"Lambert conic conformal",     @"L",  YES, YES, YES },
  { @"Albers conic equal-area",     @"B",  YES, YES, YES },
  { @"Equidistant conic",           @"D",  YES, YES, YES },
};
const unsigned GMProjectionCount = sizeof(GMProjections) / sizeof(GMProjections[0]);

const GMProjection *GMProjectionNamed(NSString *name)
{
  unsigned i;
  for (i = 0; i < GMProjectionCount; i++)
    if ([GMProjections[i].name isEqualToString: name])
      return &GMProjections[i];
  return &GMProjections[0];
}

static NSDictionary *preset(NSString *name, double w, double e, double s,
                            double n, NSString *proj, double lon, double lat)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject: name forKey: @"Name"];
  [d setObject: [NSString stringWithFormat: @"%g", w] forKey: @"W"];
  [d setObject: [NSString stringWithFormat: @"%g", e] forKey: @"E"];
  [d setObject: [NSString stringWithFormat: @"%g", s] forKey: @"S"];
  [d setObject: [NSString stringWithFormat: @"%g", n] forKey: @"N"];
  if (proj != nil)
    {
      [d setObject: proj forKey: @"Projection"];
      [d setObject: [NSString stringWithFormat: @"%g", lon] forKey: @"CenterLon"];
      [d setObject: [NSString stringWithFormat: @"%g", lat] forKey: @"CenterLat"];
    }
  return d;
}

NSArray *GMRegionPresets(void)
{
  static NSArray *a = nil;
  if (a == nil)
    a = [[NSArray alloc] initWithObjects:
      preset(@"World",           -180, 180, -90, 90, @"Robinson", 0, 0),
      preset(@"Globe (Europe)",  -180, 180, -90, 90, @"Orthographic (globe)", 15, 45),
      preset(@"Globe (Americas)",-180, 180, -90, 90, @"Orthographic (globe)", -80, 15),
      preset(@"Globe (Asia)",    -180, 180, -90, 90, @"Orthographic (globe)", 100, 30),
      preset(@"Europe",           -25,  45,  34, 72, @"Lambert conic conformal", 10, 52),
      preset(@"Mediterranean",     -7,  37,  30, 47, @"Mercator", 0, 0),
      preset(@"Alps",               5,  17,  43, 49, @"Mercator", 0, 0),
      preset(@"Iceland",          -25, -13,  63, 67, @"Mercator", 0, 0),
      preset(@"Africa",           -20,  55, -37, 38, @"Mercator", 0, 0),
      preset(@"Middle East",       25,  65,  10, 42, @"Mercator", 0, 0),
      preset(@"Asia",              60, 150,   0, 60, @"Albers conic equal-area", 105, 30),
      preset(@"Japan",            128, 147,  30, 46, @"Mercator", 0, 0),
      preset(@"Australia & NZ",   110, 180, -48, -8, @"Mercator", 0, 0),
      preset(@"North America",   -170, -50,  10, 75, @"Lambert conic conformal", -100, 45),
      preset(@"South America",    -90, -30, -57, 14, @"Mercator", 0, 0),
      preset(@"Hawaii",          -161,-154, 18.5, 22.5, @"Mercator", 0, 0),
      preset(@"Arctic",          -180, 180,  60, 90, @"Stereographic", 0, 90),
      preset(@"Antarctica",      -180, 180, -90, -60, @"Stereographic", 0, -90),
      nil];
  return a;
}

NSArray *GMFrameStyles(void)
{
  return [NSArray arrayWithObjects: @"Annotated", @"Annotated + gridlines",
                  @"Frame only", @"Gridlines only", @"None", nil];
}

NSArray *GMCoastResolutions(void)
{
  return [NSArray arrayWithObjects: @"Automatic", @"Crude", @"Low",
                  @"Intermediate", @"High", @"Full", nil];
}

NSArray *GMReliefSources(void)
{
  return [NSArray arrayWithObjects: @"Earth relief (topography)",
                  @"Earth day (Blue Marble)", @"Earth night (city lights)",
                  @"Custom grid file", nil];
}

NSArray *GMReliefResolutions(void)
{
  return [NSArray arrayWithObjects: @"Automatic", @"01d", @"30m", @"20m",
                  @"15m", @"10m", @"06m", @"05m", @"04m", @"03m", @"02m",
                  @"01m", @"30s", @"15s", nil];
}

NSArray *GMColorTables(void)
{
  return [NSArray arrayWithObjects: @"geo", @"etopo1", @"relief", @"globe",
                  @"gebco", @"elevation", @"dem1", @"dem2", @"oleron",
                  @"bukavu", @"fes", @"batlow", @"turbo", @"viridis",
                  @"magma", @"haxby", @"rainbow", @"polar", @"gray", nil];
}

NSArray *GMPositions(void)
{
  return [NSArray arrayWithObjects: @"Top Left", @"Top Center", @"Top Right",
                  @"Bottom Left", @"Bottom Center", @"Bottom Right", nil];
}

NSArray *GMLayerKinds(void)
{
  return [NSArray arrayWithObjects: @"Symbols", @"Lines", @"Polygons", nil];
}

NSArray *GMSymbols(void)
{
  return [NSArray arrayWithObjects: @"Circle", @"Square", @"Triangle",
                  @"Inverted triangle", @"Diamond", @"Star", @"Hexagon",
                  @"Cross", @"Plus", nil];
}

NSArray *GMJustifications(void)
{
  return [NSArray arrayWithObjects: @"TL", @"TC", @"TR", @"ML", @"MC", @"MR",
                  @"BL", @"BC", @"BR", nil];
}

static NSString *symbolCode(NSString *name)
{
  NSArray *codes = [NSArray arrayWithObjects: @"c", @"s", @"t", @"i", @"d",
                            @"a", @"h", @"x", @"+", nil];
  NSUInteger i = [GMSymbols() indexOfObject: name];
  return i == NSNotFound ? @"c" : [codes objectAtIndex: i];
}

static NSString *positionCode(NSString *name)
{
  NSArray *codes = [NSArray arrayWithObjects: @"TL", @"TC", @"TR", @"BL",
                            @"BC", @"BR", nil];
  NSUInteger i = [GMPositions() indexOfObject: name];
  return i == NSNotFound ? @"BL" : [codes objectAtIndex: i];
}

NSMutableDictionary *GMDefaultLayer(NSString *file)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject: file ? file : @"" forKey: @"File"];
  [d setObject: @"Symbols" forKey: @"Kind"];
  [d setObject: @"Circle" forKey: @"Symbol"];
  [d setObject: @"0.2" forKey: @"Size"];
  [d setObject: @"1" forKey: @"FillOn"];
  [d setObject: @"220/40/40" forKey: @"Fill"];
  [d setObject: @"0.5" forKey: @"Pen"];
  [d setObject: @"0/0/0" forKey: @"PenColor"];
  [d setObject: file ? [[file lastPathComponent] stringByDeletingPathExtension]
                     : @"" forKey: @"Label"];
  return d;
}

NSMutableDictionary *GMDefaultLabel(void)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject: @"0" forKey: @"Lon"];
  [d setObject: @"0" forKey: @"Lat"];
  [d setObject: @"Label" forKey: @"Text"];
  [d setObject: @"10" forKey: @"Size"];
  [d setObject: @"black" forKey: @"Color"];
  [d setObject: @"ML" forKey: @"Justify"];
  return d;
}

NSMutableDictionary *GMDefaultSettings(void)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSDictionary *kv = [NSDictionary dictionaryWithObjectsAndKeys:
    @"World", @"Preset",
    @"-180", @"W", @"180", @"E", @"-90", @"S", @"90", @"N",
    @"Robinson", @"Projection",
    @"0", @"CenterLon", @"0", @"CenterLat",
    @"30", @"Parallel1", @"60", @"Parallel2",
    @"16", @"Width",
    @"Annotated", @"Frame", @"", @"Title",
    @"Fancy", @"FrameType", @"10", @"FontSize",

    @"1", @"CoastOn", @"Automatic", @"CoastRes", @"0", @"CoastArea",
    @"1", @"FillLand", @"222/206/170", @"LandColor",
    @"1", @"FillWater", @"166/206/227", @"WaterColor",
    @"1", @"Shore", @"0.25", @"ShorePen", @"60/60/60", @"ShoreColor",
    @"1", @"Borders", @"120/120/120", @"BorderColor",
    @"0", @"States", @"0", @"Rivers", @"40/100/200", @"RiverColor",
    @"1", @"Lakes",

    @"0", @"ReliefOn", @"Earth relief (topography)", @"ReliefSource",
    @"Automatic", @"ReliefRes", @"", @"GridFile",
    @"geo", @"CPT", @"1", @"Shading", @"0", @"Colorbar",
    @"Elevation (m)", @"ColorbarLabel",

    @"1", @"Legend", @"Top Right", @"LegendPos",
    @"0", @"LabelMarkers", @"220/40/40", @"MarkerColor",
    @"0", @"Scale", @"Bottom Left", @"ScalePos", @"500", @"ScaleLength",
    @"0", @"Compass", @"Top Left", @"CompassPos",
    @"150", @"PreviewDPI",
    nil];
  [d addEntriesFromDictionary: kv];
  [d setObject: [NSMutableArray array] forKey: @"Layers"];
  [d setObject: [NSMutableArray array] forKey: @"Labels"];
  return d;
}

/* ------------------------------------------------------------------ */

NSString *GMShellQuote(NSString *s)
{
  return [NSString stringWithFormat: @"'%@'",
                   [s stringByReplacingOccurrencesOfString: @"'"
                                                withString: @"'\\''"]];
}

static NSString *str(NSDictionary *d, NSString *k, NSString *def)
{
  id v = [d objectForKey: k];
  NSString *s = [v isKindOfClass: [NSString class]] ? v : [v description];
  s = [s stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  return [s length] ? s : def;
}

static BOOL on(NSDictionary *d, NSString *k)
{
  return [str(d, k, @"0") intValue] != 0;
}

static double num(NSDictionary *d, NSString *k, double def)
{
  NSString *s = str(d, k, nil);
  return s ? [s doubleValue] : def;
}

static NSString *pen(NSDictionary *d, NSString *wkey, NSString *ckey)
{
  return [NSString stringWithFormat: @"%gp,%@", num(d, wkey, 0.25),
                   str(d, ckey, @"black")];
}

static NSString *projectionOption(NSDictionary *s)
{
  const GMProjection *p = GMProjectionNamed(str(s, @"Projection", nil));
  NSMutableString *j = [NSMutableString stringWithFormat: @"-J%@", p->code];
  double w = num(s, @"Width", 16);
  if (w <= 0) w = 16;
  if (p->usesLon)
    [j appendFormat: @"%g/", num(s, @"CenterLon", 0)];
  if (p->usesLat)
    [j appendFormat: @"%g/", num(s, @"CenterLat", 0)];
  if (p->usesParallels)
    [j appendFormat: @"%g/%g/", num(s, @"Parallel1", 30),
       num(s, @"Parallel2", 60)];
  [j appendFormat: @"%gc", w];
  return j;
}

static NSString *regionOption(NSDictionary *s)
{
  const GMProjection *p = GMProjectionNamed(str(s, @"Projection", nil));
  double w = num(s, @"W", -180), e = num(s, @"E", 180);
  double so = num(s, @"S", -90), n = num(s, @"N", 90);
  if ([p->code isEqualToString: @"M"])
    {
      /* Mercator cannot reach the poles */
      if (so < -85) so = -85;
      if (n > 85) n = 85;
    }
  if (e - w >= 360 && so <= -90 && n >= 90)
    return @"-Rd";
  return [NSString stringWithFormat: @"-R%g/%g/%g/%g", w, e, so, n];
}

static NSString *coastResolution(NSDictionary *s)
{
  NSArray *codes = [NSArray arrayWithObjects: @"a", @"c", @"l", @"i", @"h",
                            @"f", nil];
  NSUInteger i = [GMCoastResolutions() indexOfObject: str(s, @"CoastRes", @"")];
  return i == NSNotFound ? @"a" : [codes objectAtIndex: i];
}

NSString *GMBuildScript(NSDictionary *s, NSString *prefix, NSString *formats,
                        NSString *options)
{
  NSMutableString *sc = [NSMutableString string];
  NSString *RJ = [NSString stringWithFormat: @" %@ %@", regionOption(s),
                           projectionOption(s)];
  BOOL first = YES;
  NSString *frame = str(s, @"Frame", @"Annotated");
  NSString *title = str(s, @"Title", nil);
  NSArray *layers = [s objectForKey: @"Layers"];
  NSArray *labels = [s objectForKey: @"Labels"];
  BOOL haveLegend = NO;
  BOOL relief = on(s, @"ReliefOn");
  NSString *source = str(s, @"ReliefSource", @"");
  NSUInteger sourceIdx = [GMReliefSources() indexOfObject: source];
  NSEnumerator *en;
  NSDictionary *l;
  double fs = num(s, @"FontSize", 10);

#define RJ_ONCE (first ? (first = NO, RJ) : @"")

  [sc appendString: @"#!/bin/sh\n"
                    @"# Map script generated by GMTMap.app (GMT 6 modern mode)\n"
                    @"# Run it with:  sh <this file>\n\n"];
  [sc appendFormat: @"gmt begin %@ %@%@%@\n", prefix, formats,
      options ? @" " : @"", options ? options : @""];
  [sc appendFormat: @"  gmt set MAP_FRAME_TYPE %@ FONT_ANNOT_PRIMARY %gp "
                    @"FONT_LABEL %gp FONT_TITLE %gp\n",
      [str(s, @"FrameType", @"Fancy") lowercaseString], fs, fs, fs * 1.6];

  /* --- relief / imagery ------------------------------------------ */
  if (relief)
    {
      NSString *res = str(s, @"ReliefRes", @"Automatic");
      NSString *suffix = [res isEqualToString: @"Automatic"]
        ? @"" : [@"_" stringByAppendingString: res];
      NSString *grid = nil;
      BOOL topo = NO;
      switch (sourceIdx)
        {
        case 1: grid = [@"@earth_day" stringByAppendingString: suffix]; break;
        case 2: grid = [@"@earth_night" stringByAppendingString: suffix]; break;
        case 3:
          if (str(s, @"GridFile", nil))
            grid = GMShellQuote(str(s, @"GridFile", nil));
          topo = YES;
          break;
        default:
          grid = [@"@earth_relief" stringByAppendingString: suffix];
          topo = YES;
        }
      if (grid != nil)
        {
          [sc appendString: @"\n  # shaded relief / imagery\n"];
          [sc appendFormat: @"  gmt grdimage %@", grid];
          if (topo)
            {
              [sc appendFormat: @" -C%@", str(s, @"CPT", @"geo")];
              if (on(s, @"Shading"))
                [sc appendString: @" -I+d"];
            }
          [sc appendFormat: @"%@\n", RJ_ONCE];
        }
      else
        relief = NO;
    }

  /* --- coastlines ------------------------------------------------- */
  if (on(s, @"CoastOn"))
    {
      NSMutableString *c = [NSMutableString string];
      if (on(s, @"FillLand"))
        [c appendFormat: @" -G%@", str(s, @"LandColor", @"gray")];
      if (on(s, @"FillWater"))
        [c appendFormat: @" -S%@", str(s, @"WaterColor", @"lightblue")];
      /* GMT paints lakes with the ocean fill unless told otherwise */
      if (!on(s, @"Lakes") && on(s, @"FillWater") && on(s, @"FillLand"))
        [c appendFormat: @" -C%@", str(s, @"LandColor", @"gray")];
      if (on(s, @"Shore"))
        [c appendFormat: @" -W1/%@", pen(s, @"ShorePen", @"ShoreColor")];
      if (on(s, @"Borders"))
        [c appendFormat: @" -N1/0.5p,%@", str(s, @"BorderColor", @"gray")];
      if (on(s, @"States"))
        [c appendFormat: @" -N2/0.25p,%@,-", str(s, @"BorderColor", @"gray")];
      if (on(s, @"Rivers"))
        [c appendFormat: @" -Ir/0.25p,%@", str(s, @"RiverColor", @"blue")];
      if ([c length])
        {
          double area = num(s, @"CoastArea", 0);
          [sc appendString: @"\n  # coastlines, borders and rivers\n"];
          [sc appendFormat: @"  gmt coast -D%@", coastResolution(s)];
          if (area > 0)
            [sc appendFormat: @" -A%g", area];
          [sc appendFormat: @"%@%@\n", c, RJ_ONCE];
        }
    }

  /* --- data layers ------------------------------------------------ */
  en = [layers objectEnumerator];
  while ((l = [en nextObject]) != nil)
    {
      NSString *file = str(l, @"File", nil);
      NSString *kind = str(l, @"Kind", @"Symbols");
      NSString *label = str(l, @"Label", nil);
      if (file == nil)
        continue;
      [sc appendFormat: @"\n  # data: %@\n", [file lastPathComponent]];
      [sc appendFormat: @"  gmt plot %@", GMShellQuote(file)];
      if ([kind isEqualToString: @"Symbols"])
        {
          [sc appendFormat: @" -S%@%gc", symbolCode(str(l, @"Symbol", nil)),
              num(l, @"Size", 0.2)];
          if (on(l, @"FillOn"))
            [sc appendFormat: @" -G%@", str(l, @"Fill", @"red")];
          if (num(l, @"Pen", 0.5) > 0)
            [sc appendFormat: @" -W%@", pen(l, @"Pen", @"PenColor")];
        }
      else if ([kind isEqualToString: @"Polygons"])
        {
          if (on(l, @"FillOn"))
            [sc appendFormat: @" -G%@", str(l, @"Fill", @"red")];
          if (num(l, @"Pen", 0.5) > 0)
            [sc appendFormat: @" -W%@", pen(l, @"Pen", @"PenColor")];
        }
      else
        [sc appendFormat: @" -W%@", pen(l, @"Pen", @"PenColor")];
      if (label != nil && on(s, @"Legend"))
        {
          [sc appendFormat: @" -l%@", GMShellQuote(label)];
          haveLegend = YES;
        }
      [sc appendFormat: @"%@\n", RJ_ONCE];
    }

  /* --- text labels ------------------------------------------------ */
  if ([labels count])
    {
      if (on(s, @"LabelMarkers"))
        {
          [sc appendString: @"\n  # label markers\n"];
          [sc appendFormat: @"  gmt plot -Sc0.18c -G%@ -W0.5p,black%@ <<'END_OF_POINTS'\n",
              str(s, @"MarkerColor", @"red"), RJ_ONCE];
          en = [labels objectEnumerator];
          while ((l = [en nextObject]) != nil)
            [sc appendFormat: @"%@ %@\n", str(l, @"Lon", @"0"),
                str(l, @"Lat", @"0")];
          [sc appendString: @"END_OF_POINTS\n"];
        }
      [sc appendString: @"\n  # text labels\n"];
      [sc appendFormat: @"  gmt text -F+f+j%@%@ <<'END_OF_LABELS'\n",
          on(s, @"LabelMarkers") ? @" -Dj0.2c" : @"", RJ_ONCE];
      en = [labels objectEnumerator];
      while ((l = [en nextObject]) != nil)
        {
          NSString *t = [[str(l, @"Text", @"") componentsSeparatedByString:
                                              @"\n"] componentsJoinedByString: @" "];
          [sc appendFormat: @"%@ %@ %gp,Helvetica,%@ %@ %@\n",
              str(l, @"Lon", @"0"), str(l, @"Lat", @"0"),
              num(l, @"Size", 10), str(l, @"Color", @"black"),
              str(l, @"Justify", @"MC"), t];
        }
      [sc appendString: @"END_OF_LABELS\n"];
    }

  /* --- frame, scale bar, compass ---------------------------------- */
  {
    NSMutableString *b = [NSMutableString string];
    if ([frame isEqualToString: @"Annotated"])
      [b appendString: @" -Baf"];
    else if ([frame isEqualToString: @"Annotated + gridlines"])
      [b appendString: @" -Bafg"];
    else if ([frame isEqualToString: @"Frame only"])
      [b appendString: @" -Bnsew"];
    else if ([frame isEqualToString: @"Gridlines only"])
      [b appendString: @" -Bg -B+n"];
    if (title != nil)
      [b appendFormat: @" -B%@+t%@", [frame isEqualToString: @"None"] ? @"+n" : @"",
         GMShellQuote(title)];
    if (on(s, @"Scale"))
      [b appendFormat: @" -Lj%@+w%gk+o0.6c+f -Fl+gwhite@20+p0.25p",
         positionCode(str(s, @"ScalePos", nil)), num(s, @"ScaleLength", 500)];
    if (on(s, @"Compass"))
      [b appendFormat: @" -Tdj%@+w1.6c+o0.6c+f2+l",
         positionCode(str(s, @"CompassPos", nil))];
    if ([b length] == 0 && first)
      [b appendString: @" -B+n"];
    if ([b length])
      {
        [sc appendString: @"\n  # map frame and decorations\n"];
        [sc appendFormat: @"  gmt basemap%@%@\n", b, RJ_ONCE];
      }
  }

  if (haveLegend)
    {
      [sc appendString: @"\n  # legend for the labelled data layers\n"];
      [sc appendFormat: @"  gmt legend -Dj%@+o0.3c -F+gwhite+p0.5p\n",
          positionCode(str(s, @"LegendPos", nil))];
    }

  if (relief && on(s, @"Colorbar") && sourceIdx != 1 && sourceIdx != 2)
    {
      [sc appendString: @"\n  # color scale\n"];
      [sc appendFormat: @"  gmt colorbar -DJBC+o0/1c+w80%% -Bxaf+l%@\n",
          GMShellQuote(str(s, @"ColorbarLabel", @"z"))];
    }

  [sc appendString: @"gmt end\n"];
  return sc;
}
