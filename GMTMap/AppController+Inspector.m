/* The inspector: six tabs of controls bound to keys of the settings
   dictionary, plus the data-layer and label tables. */
#import "AppController.h"
#import "MapScript.h"
#import "UIUtil.h"

#define LX 8           /* label column */
#define CX 112         /* control column */
#define RH 28          /* row height */

@implementation AppController (Inspector)

/* ---------------- binding helpers ---------------------------------- */

- (id) bind: (NSControl *)c key: (NSString *)key
{
  [controls setObject: c forKey: key];
  return c;
}

static id valueOfControl(id c)
{
  if ([c isKindOfClass: [NSColorWell class]])
    return GMColorString([c color]);
  if ([c isKindOfClass: [NSPopUpButton class]])
    return [c titleOfSelectedItem] ? [c titleOfSelectedItem] : @"";
  if ([c isKindOfClass: [NSButton class]])
    return [c state] == NSOnState ? @"1" : @"0";
  return [c stringValue];
}

static void setValueOfControl(id c, NSString *v)
{
  if (v == nil)
    return;
  if ([c isKindOfClass: [NSColorWell class]])
    [c setColor: GMColorFromString(v)];
  else if ([c isKindOfClass: [NSPopUpButton class]])
    {
      if ([c indexOfItemWithTitle: v] >= 0)
        [c selectItemWithTitle: v];
    }
  else if ([c isKindOfClass: [NSButton class]])
    [c setState: [v intValue] ? NSOnState : NSOffState];
  else
    [c setStringValue: v];
}

- (void) readSettingsFromControls
{
  NSEnumerator *e = [controls keyEnumerator];
  NSString *k;
  while ((k = [e nextObject]) != nil)
    [settings setObject: valueOfControl([controls objectForKey: k]) forKey: k];
}

- (void) syncControlsFromSettings
{
  NSEnumerator *e = [controls keyEnumerator];
  NSString *k;
  syncing = YES;
  while ((k = [e nextObject]) != nil)
    setValueOfControl([controls objectForKey: k], [settings objectForKey: k]);
  [layerTable reloadData];
  [labelTable reloadData];
  [layerTable deselectAll: nil];
  [self tableViewSelectionDidChange: nil];
  syncing = NO;
  [self updateEnabledState];
}

- (void) setEnabled: (BOOL)flag forKeys: (NSArray *)keys
{
  NSEnumerator *e = [keys objectEnumerator];
  NSString *k;
  while ((k = [e nextObject]) != nil)
    [[controls objectForKey: k] setEnabled: flag];
}

- (void) updateEnabledState
{
  const GMProjection *p = GMProjectionNamed([settings objectForKey: @"Projection"]);
  BOOL coast = [[settings objectForKey: @"CoastOn"] intValue];
  BOOL relief = [[settings objectForKey: @"ReliefOn"] intValue];
  NSUInteger src = [GMReliefSources() indexOfObject:
                       [settings objectForKey: @"ReliefSource"]];
  BOOL topo = relief && (src == 0 || src == 3);
  NSArray *coastKeys = [NSArray arrayWithObjects: @"CoastRes", @"CoastArea",
     @"FillLand", @"LandColor", @"FillWater", @"WaterColor", @"Lakes",
     @"Shore", @"ShorePen", @"ShoreColor", @"Borders", @"BorderColor",
     @"States", @"Rivers", @"RiverColor", nil];

  [[controls objectForKey: @"CenterLon"] setEnabled: p->usesLon];
  [[controls objectForKey: @"CenterLat"] setEnabled: p->usesLat];
  [self setEnabled: p->usesParallels
         forKeys: [NSArray arrayWithObjects: @"Parallel1", @"Parallel2", nil]];
  [self setEnabled: coast forKeys: coastKeys];
  [self setEnabled: relief forKeys: [NSArray arrayWithObjects:
                            @"ReliefSource", nil]];
  [[controls objectForKey: @"ReliefRes"] setEnabled: relief && src != 3];
  [[controls objectForKey: @"GridFile"] setEnabled: relief && src == 3];
  [self setEnabled: topo forKeys: [NSArray arrayWithObjects: @"CPT",
                            @"Shading", @"Colorbar", @"ColorbarLabel", nil]];
  [[controls objectForKey: @"ScalePos"] setEnabled:
     [[settings objectForKey: @"Scale"] intValue]];
  [[controls objectForKey: @"ScaleLength"] setEnabled:
     [[settings objectForKey: @"Scale"] intValue]];
  [[controls objectForKey: @"CompassPos"] setEnabled:
     [[settings objectForKey: @"Compass"] intValue]];
  [[controls objectForKey: @"LegendPos"] setEnabled:
     [[settings objectForKey: @"Legend"] intValue]];
  [[controls objectForKey: @"MarkerColor"] setEnabled:
     [[settings objectForKey: @"LabelMarkers"] intValue]];
}

/* ---------------- actions ------------------------------------------ */

- (void) controlChanged: (id)sender
{
  if (syncing)
    return;
  [self readSettingsFromControls];
  /* relief is invisible under opaque land/ocean fills: drop them */
  if (sender == [controls objectForKey: @"ReliefOn"] && [sender state] == NSOnState)
    {
      [settings setObject: @"0" forKey: @"FillLand"];
      [settings setObject: @"0" forKey: @"FillWater"];
      syncing = YES;
      setValueOfControl([controls objectForKey: @"FillLand"], @"0");
      setValueOfControl([controls objectForKey: @"FillWater"], @"0");
      syncing = NO;
    }
  /* editing the region by hand turns the preset into "Custom" */
  if ([@"W E S N" rangeOfString: [[controls allKeysForObject: sender]
                                    lastObject] ?: @"-"].location != NSNotFound)
    {
      [presetPopup selectItemWithTitle: @"Custom"];
      [settings setObject: @"Custom" forKey: @"Preset"];
    }
  [self updateEnabledState];
  [self settingsChanged];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  id obj = [n object];
  if ([[controls allKeysForObject: obj] count])
    [self controlChanged: obj];
  else if ([[layerControls allKeysForObject: obj] count])
    [self layerDetailChanged: obj];
}

- (void) presetChanged: (id)sender
{
  NSEnumerator *e = [GMRegionPresets() objectEnumerator];
  NSDictionary *p;
  while ((p = [e nextObject]) != nil)
    if ([[p objectForKey: @"Name"] isEqual: [sender titleOfSelectedItem]])
      {
        NSEnumerator *ke = [p keyEnumerator];
        NSString *k;
        while ((k = [ke nextObject]) != nil)
          if (![k isEqual: @"Name"])
            [settings setObject: [p objectForKey: k] forKey: k];
        [settings setObject: [p objectForKey: @"Name"] forKey: @"Preset"];
        [self syncControlsFromSettings];
        [self settingsChanged];
        return;
      }
  [settings setObject: @"Custom" forKey: @"Preset"];
}

- (void) browseGrid: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  [op setTitle: @"Choose Grid"];
  [op setAllowsMultipleSelection: NO];
  if ([op runModalForTypes: nil] == NSOKButton)
    {
      [settings setObject: [op filename] forKey: @"GridFile"];
      [settings setObject: @"Custom grid file" forKey: @"ReliefSource"];
      [settings setObject: @"1" forKey: @"ReliefOn"];
      [self syncControlsFromSettings];
      [self settingsChanged];
    }
}

/* ---------------- data layers -------------------------------------- */

- (NSMutableArray *) layers { return [settings objectForKey: @"Layers"]; }
- (NSMutableArray *) labels { return [settings objectForKey: @"Labels"]; }

- (NSMutableDictionary *) selectedLayer
{
  NSInteger r = [layerTable selectedRow];
  if (r < 0 || r >= (NSInteger)[[self layers] count])
    return nil;
  return [[self layers] objectAtIndex: r];
}

- (void) addLayer: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  [op setTitle: @"Add Data Layer"];
  [op setAllowsMultipleSelection: YES];
  if ([op runModalForTypes: nil] == NSOKButton)
    {
      NSEnumerator *e = [[op filenames] objectEnumerator];
      NSString *f;
      while ((f = [e nextObject]) != nil)
        [[self layers] addObject: GMDefaultLayer(f)];
      [layerTable reloadData];
      [layerTable selectRow: [[self layers] count] - 1 byExtendingSelection: NO];
      [self tableViewSelectionDidChange: nil];
      [self settingsChanged];
    }
}

- (void) removeLayer: (id)sender
{
  NSInteger r = [layerTable selectedRow];
  if (r < 0)
    return;
  [[self layers] removeObjectAtIndex: r];
  [layerTable deselectAll: nil];
  [layerTable reloadData];
  [self tableViewSelectionDidChange: nil];
  [self settingsChanged];
}

- (void) layerDetailChanged: (id)sender
{
  NSMutableDictionary *l = [self selectedLayer];
  NSEnumerator *e;
  NSString *k;
  if (l == nil || syncing)
    return;
  e = [layerControls keyEnumerator];
  while ((k = [e nextObject]) != nil)
    [l setObject: valueOfControl([layerControls objectForKey: k]) forKey: k];
  [layerTable reloadData];
  [[layerControls objectForKey: @"Symbol"] setEnabled:
     [[l objectForKey: @"Kind"] isEqual: @"Symbols"]];
  [[layerControls objectForKey: @"Size"] setEnabled:
     [[l objectForKey: @"Kind"] isEqual: @"Symbols"]];
  [self settingsChanged];
}

- (void) addLabel: (id)sender
{
  NSMutableDictionary *d = GMDefaultLabel();
  double w = [[settings objectForKey: @"W"] doubleValue];
  double e = [[settings objectForKey: @"E"] doubleValue];
  double s = [[settings objectForKey: @"S"] doubleValue];
  double n = [[settings objectForKey: @"N"] doubleValue];
  /* start in the middle of the current region */
  [d setObject: [NSString stringWithFormat: @"%g", (w + e) / 2] forKey: @"Lon"];
  [d setObject: [NSString stringWithFormat: @"%g", (s + n) / 2] forKey: @"Lat"];
  [[self labels] addObject: d];
  [labelTable reloadData];
  [labelTable selectRow: [[self labels] count] - 1 byExtendingSelection: NO];
  [labelTable editColumn: [labelTable columnWithIdentifier: @"Text"]
                     row: [[self labels] count] - 1 withEvent: nil select: YES];
  [self settingsChanged];
}

- (void) removeLabel: (id)sender
{
  NSInteger r = [labelTable selectedRow];
  if (r < 0)
    return;
  [labelTable abortEditing];
  [[self labels] removeObjectAtIndex: r];
  [labelTable deselectAll: nil];
  [labelTable reloadData];
  [self settingsChanged];
}

/* table data source / delegate */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return tv == layerTable ? [[self layers] count] : [[self labels] count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col
             row: (NSInteger)row
{
  NSString *ident = [col identifier];
  if (tv == layerTable)
    {
      NSDictionary *l = [[self layers] objectAtIndex: row];
      if ([ident isEqual: @"Name"])
        return [[l objectForKey: @"File"] lastPathComponent];
      return [l objectForKey: ident];
    }
  return [[[self labels] objectAtIndex: row] objectForKey: ident];
}

- (void) tableView: (NSTableView *)tv setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
  if (tv != labelTable || row >= (NSInteger)[[self labels] count])
    return;
  [[[self labels] objectAtIndex: row] setObject: [v description]
                                         forKey: [col identifier]];
  [self settingsChanged];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  NSMutableDictionary *l;
  NSEnumerator *e;
  NSString *k;
  BOOL wasSyncing = syncing;
  if (n != nil && [n object] != layerTable)
    return;
  l = [self selectedLayer];
  e = [layerControls keyEnumerator];
  syncing = YES;
  while ((k = [e nextObject]) != nil)
    {
      id c = [layerControls objectForKey: k];
      [c setEnabled: l != nil];
      if (l != nil)
        setValueOfControl(c, [l objectForKey: k]);
    }
  if (l != nil)
    {
      BOOL sym = [[l objectForKey: @"Kind"] isEqual: @"Symbols"];
      [[layerControls objectForKey: @"Symbol"] setEnabled: sym];
      [[layerControls objectForKey: @"Size"] setEnabled: sym];
    }
  syncing = wasSyncing;
}

/* ---------------- construction ------------------------------------- */

- (FlippedView *) addTab: (NSString *)title
{
  NSTabViewItem *it = [[[NSTabViewItem alloc] initWithIdentifier: title]
                        autorelease];
  FlippedView *v = [[[FlippedView alloc] initWithFrame:
                       [tabs contentRect]] autorelease];
  [it setLabel: title];
  [it setView: v];
  [tabs addTabViewItem: it];
  return v;
}

- (NSTextField *) field: (NSView *)v key: (NSString *)k frame: (NSRect)r
{
  return [self bind: GMField(v, @"", r, self) key: k];
}

- (NSPopUpButton *) popup: (NSView *)v key: (NSString *)k items: (NSArray *)items
                    frame: (NSRect)r
{
  return [self bind: GMPopup(v, items, r, self, @selector(controlChanged:))
                key: k];
}

- (NSButton *) check: (NSView *)v key: (NSString *)k title: (NSString *)t
               frame: (NSRect)r
{
  return [self bind: GMSwitch(v, t, r, self, @selector(controlChanged:)) key: k];
}

- (NSColorWell *) well: (NSView *)v key: (NSString *)k frame: (NSRect)r
{
  return [self bind: GMColorWell(v, r, self, @selector(controlChanged:)) key: k];
}

- (NSTextField *) hint: (NSView *)v text: (NSString *)t frame: (NSRect)r
{
  NSTextField *f = GMLabel(v, @"", r);
  [f setStringValue: t];
  [f setFrame: r];
  [f setFont: [NSFont systemFontOfSize: [NSFont smallSystemFontSize]]];
  [f setTextColor: [NSColor darkGrayColor]];
  [[f cell] setWraps: YES];
  return f;
}

- (NSTableView *) tableIn: (NSView *)v frame: (NSRect)r columns: (NSArray *)cols
                   widths: (float *)widths editable: (BOOL)editable
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: r] autorelease];
  NSTableView *tv = [[[NSTableView alloc] initWithFrame:
                        NSMakeRect(0, 0, r.size.width, r.size.height)]
                      autorelease];
  unsigned i;
  for (i = 0; i < [cols count]; i++)
    {
      NSArray *pair = [[cols objectAtIndex: i] componentsSeparatedByString: @"|"];
      NSTableColumn *c = [[[NSTableColumn alloc] initWithIdentifier:
                             [pair objectAtIndex: 0]] autorelease];
      [[c headerCell] setStringValue: [pair lastObject]];
      [c setWidth: widths[i]];
      [c setEditable: editable];
      [tv addTableColumn: c];
    }
  [tv setDataSource: self];
  [tv setDelegate: self];
  [tv setAllowsEmptySelection: YES];
  [tv setAllowsMultipleSelection: NO];
  [sv setDocumentView: tv];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [v addSubview: sv];
  return tv;
}

- (void) buildInspectorInView: (NSView *)parent frame: (NSRect)frame
{
  FlippedView *v;
  float W;
  float y;
  NSMutableArray *presetNames = [NSMutableArray array];
  NSMutableArray *projNames = [NSMutableArray array];
  NSEnumerator *e;
  NSDictionary *d;
  unsigned i;

  tabs = [[NSTabView alloc] initWithFrame: frame];
  [tabs setAutoresizingMask: NSViewMaxYMargin];
  [parent addSubview: tabs];
  [tabs release];
  W = [tabs contentRect].size.width;

  e = [GMRegionPresets() objectEnumerator];
  while ((d = [e nextObject]) != nil)
    [presetNames addObject: [d objectForKey: @"Name"]];
  [presetNames addObject: @"Custom"];
  for (i = 0; i < GMProjectionCount; i++)
    [projNames addObject: GMProjections[i].name];

  /* ---- Map ---- */
  v = [self addTab: @"Map"];
  y = 8;
  GMSeparator(v, @"Region", y, W);                       y += 26;
  GMLabel(v, @"Preset:", NSMakeRect(LX, y + 3, 100, 20));
  presetPopup = [self popup: v key: @"Preset" items: presetNames
                      frame: NSMakeRect(CX, y, W - CX - 10, 24)];
  [presetPopup setAction: @selector(presetChanged:)];   y += RH + 2;
  GMLabel(v, @"West:", NSMakeRect(LX, y + 3, 60, 20));
  [self field: v key: @"W" frame: NSMakeRect(CX, y, 70, 22)];
  GMLabel(v, @"East:", NSMakeRect(CX + 84, y + 3, 50, 20));
  [self field: v key: @"E" frame: NSMakeRect(CX + 140, y, 70, 22)];  y += RH;
  GMLabel(v, @"South:", NSMakeRect(LX, y + 3, 60, 20));
  [self field: v key: @"S" frame: NSMakeRect(CX, y, 70, 22)];
  GMLabel(v, @"North:", NSMakeRect(CX + 84, y + 3, 50, 20));
  [self field: v key: @"N" frame: NSMakeRect(CX + 140, y, 70, 22)];  y += RH + 8;

  GMSeparator(v, @"Projection", y, W);                    y += 26;
  GMLabel(v, @"Projection:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"Projection" items: projNames
        frame: NSMakeRect(CX, y, W - CX - 10, 24)];      y += RH + 2;
  GMLabel(v, @"Center lon:", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"CenterLon" frame: NSMakeRect(CX, y, 70, 22)];
  GMLabel(v, @"lat:", NSMakeRect(CX + 84, y + 3, 50, 20));
  [self field: v key: @"CenterLat" frame: NSMakeRect(CX + 140, y, 70, 22)]; y += RH;
  GMLabel(v, @"Parallels:", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"Parallel1" frame: NSMakeRect(CX, y, 70, 22)];
  [self field: v key: @"Parallel2" frame: NSMakeRect(CX + 140, y, 70, 22)]; y += RH;
  GMLabel(v, @"Width (cm):", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"Width" frame: NSMakeRect(CX, y, 70, 22)];   y += RH + 8;

  GMSeparator(v, @"Frame", y, W);                         y += 26;
  GMLabel(v, @"Style:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"Frame" items: GMFrameStyles()
        frame: NSMakeRect(CX, y, W - CX - 10, 24)];      y += RH + 2;
  GMLabel(v, @"Border:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"FrameType"
        items: [NSArray arrayWithObjects: @"Fancy", @"Plain", nil]
        frame: NSMakeRect(CX, y, 90, 24)];
  GMLabel(v, @"Font pt:", NSMakeRect(CX + 100, y + 3, 60, 20));
  [self field: v key: @"FontSize" frame: NSMakeRect(CX + 162, y, 48, 22)];
  y += RH + 2;
  GMLabel(v, @"Title:", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"Title" frame: NSMakeRect(CX, y, W - CX - 10, 22)];
  y += RH + 10;
  [self hint: v text: @"Longitudes and latitudes in decimal degrees. "
                @"Fancy borders are only drawn for projections that "
                @"support them."
       frame: NSMakeRect(LX, y, W - 2 * LX, 44)];

  /* ---- Coast ---- */
  v = [self addTab: @"Coast"];
  y = 8;
  [self check: v key: @"CoastOn" title: @"Draw coastlines (gmt coast)"
        frame: NSMakeRect(LX, y, W - 16, 22)];             y += RH + 4;
  GMLabel(v, @"Resolution:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"CoastRes" items: GMCoastResolutions()
        frame: NSMakeRect(CX, y, 150, 24)];               y += RH + 2;
  GMLabel(v, @"Min. area km²:", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"CoastArea" frame: NSMakeRect(CX, y, 70, 22)]; y += RH + 8;
  GMSeparator(v, @"Fills", y, W);                          y += 26;
  [self check: v key: @"FillLand" title: @"Land"
        frame: NSMakeRect(LX, y + 4, 140, 22)];
  [self well: v key: @"LandColor" frame: NSMakeRect(CX + 50, y, 50, 28)];
  y += RH + 6;
  [self check: v key: @"FillWater" title: @"Oceans"
        frame: NSMakeRect(LX, y + 4, 140, 22)];
  [self well: v key: @"WaterColor" frame: NSMakeRect(CX + 50, y, 50, 28)];
  y += RH + 6;
  [self check: v key: @"Lakes" title: @"Fill lakes like oceans"
        frame: NSMakeRect(LX, y, W - 16, 22)];             y += RH + 6;
  GMSeparator(v, @"Lines", y, W);                          y += 26;
  [self check: v key: @"Shore" title: @"Shoreline"
        frame: NSMakeRect(LX, y + 4, 140, 22)];
  [self well: v key: @"ShoreColor" frame: NSMakeRect(CX + 50, y, 50, 28)];
  [self field: v key: @"ShorePen" frame: NSMakeRect(CX + 110, y + 3, 44, 22)];
  GMLabel(v, @"pt", NSMakeRect(CX + 158, y + 6, 20, 20));  y += RH + 6;
  [self check: v key: @"Borders" title: @"National borders"
        frame: NSMakeRect(LX, y + 4, 150, 22)];
  [self well: v key: @"BorderColor" frame: NSMakeRect(CX + 50, y, 50, 28)];
  y += RH + 6;
  [self check: v key: @"States" title: @"State / province borders"
        frame: NSMakeRect(LX, y, W - 16, 22)];             y += RH;
  [self check: v key: @"Rivers" title: @"Rivers"
        frame: NSMakeRect(LX, y + 4, 140, 22)];
  [self well: v key: @"RiverColor" frame: NSMakeRect(CX + 50, y, 50, 28)];
  y += RH + 12;
  [self hint: v text: @"Coastline data comes from GSHHG; borders from DCW. "
                @"\"Automatic\" picks a resolution matching the region size."
       frame: NSMakeRect(LX, y, W - 2 * LX, 44)];

  /* ---- Relief ---- */
  v = [self addTab: @"Relief"];
  y = 8;
  [self check: v key: @"ReliefOn" title: @"Draw relief or imagery (gmt grdimage)"
        frame: NSMakeRect(LX, y, W - 16, 22)];             y += RH + 4;
  GMLabel(v, @"Source:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"ReliefSource" items: GMReliefSources()
        frame: NSMakeRect(CX, y, W - CX - 10, 24)];       y += RH + 2;
  GMLabel(v, @"Resolution:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"ReliefRes" items: GMReliefResolutions()
        frame: NSMakeRect(CX, y, 120, 24)];               y += RH + 2;
  GMLabel(v, @"Grid file:", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"GridFile" frame: NSMakeRect(CX, y, W - CX - 90, 22)];
  GMButton(v, @"Browse…", NSMakeRect(W - 84, y - 1, 74, 24), self,
           @selector(browseGrid:));                       y += RH + 8;
  GMSeparator(v, @"Colors", y, W);                         y += 26;
  GMLabel(v, @"Color table:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"CPT" items: GMColorTables()
        frame: NSMakeRect(CX, y, 150, 24)];               y += RH + 4;
  [self check: v key: @"Shading" title: @"Hill shading (illumination)"
        frame: NSMakeRect(LX, y, W - 16, 22)];             y += RH;
  [self check: v key: @"Colorbar" title: @"Color bar below the map"
        frame: NSMakeRect(LX, y, W - 16, 22)];             y += RH;
  GMLabel(v, @"Bar label:", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"ColorbarLabel" frame: NSMakeRect(CX, y, W - CX - 10, 22)];
  y += RH + 12;
  [self hint: v text: @"Earth relief and imagery are remote GMT datasets: "
                @"they are downloaded on first use and cached in ~/.gmt. "
                @"High resolutions over large regions are slow - "
                @"\"Automatic\" chooses a sensible one. Turning relief on "
                @"switches off the opaque land/ocean fills (Coast tab)."
       frame: NSMakeRect(LX, y, W - 2 * LX, 90)];

  /* ---- Data ---- */
  v = [self addTab: @"Data"];
  y = 8;
  {
    float w[2] = { W - 120, 80 };
    layerTable = [self tableIn: v frame: NSMakeRect(LX, y, W - 16, 130)
                       columns: [NSArray arrayWithObjects: @"Name|File",
                                         @"Kind|Kind", nil]
                        widths: w editable: NO];
  }
  y += 136;
  GMButton(v, @"Add File…", NSMakeRect(LX, y, 90, 24), self,
           @selector(addLayer:));
  GMButton(v, @"Remove", NSMakeRect(LX + 96, y, 80, 24), self,
           @selector(removeLayer:));                       y += RH + 6;
  GMSeparator(v, @"Selected layer", y, W);                 y += 26;
  {
    NSControl *c;
#define LBIND(ctl, key) do { c = (ctl); [layerControls setObject: c forKey: key]; } while (0)
    GMLabel(v, @"Draw as:", NSMakeRect(LX, y + 3, 100, 20));
    LBIND(GMPopup(v, GMLayerKinds(), NSMakeRect(CX, y, 120, 24), self,
                  @selector(layerDetailChanged:)), @"Kind");      y += RH + 2;
    GMLabel(v, @"Symbol:", NSMakeRect(LX, y + 3, 100, 20));
    LBIND(GMPopup(v, GMSymbols(), NSMakeRect(CX, y, 140, 24), self,
                  @selector(layerDetailChanged:)), @"Symbol");
    LBIND(GMField(v, @"", NSMakeRect(CX + 150, y + 1, 44, 22), self), @"Size");
    GMLabel(v, @"cm", NSMakeRect(CX + 198, y + 4, 24, 20));       y += RH + 4;
    LBIND(GMSwitch(v, @"Fill", NSMakeRect(LX, y + 4, 90, 22), self,
                   @selector(layerDetailChanged:)), @"FillOn");
    LBIND(GMColorWell(v, NSMakeRect(CX, y, 50, 28), self,
                      @selector(layerDetailChanged:)), @"Fill");  y += RH + 6;
    GMLabel(v, @"Outline:", NSMakeRect(LX, y + 6, 100, 20));
    LBIND(GMColorWell(v, NSMakeRect(CX, y, 50, 28), self,
                      @selector(layerDetailChanged:)), @"PenColor");
    LBIND(GMField(v, @"", NSMakeRect(CX + 60, y + 3, 44, 22), self), @"Pen");
    GMLabel(v, @"pt", NSMakeRect(CX + 108, y + 6, 20, 20));       y += RH + 6;
    GMLabel(v, @"Legend label:", NSMakeRect(LX, y + 3, 100, 20));
    LBIND(GMField(v, @"", NSMakeRect(CX, y, W - CX - 10, 22), self), @"Label");
    y += RH + 8;
  }
  [self check: v key: @"Legend" title: @"Show legend"
        frame: NSMakeRect(LX, y + 2, 110, 22)];
  [self popup: v key: @"LegendPos" items: GMPositions()
        frame: NSMakeRect(CX, y, 130, 24)];               y += RH + 8;
  [self hint: v text: @"Data files are whitespace or comma separated tables "
                @"with longitude and latitude in the first two columns. "
                @"Separate line or polygon segments with '>' lines."
       frame: NSMakeRect(LX, y, W - 2 * LX, 60)];

  /* ---- Labels ---- */
  v = [self addTab: @"Labels"];
  y = 8;
  {
    float w[6] = { 52, 52, W - 16 - 52 * 2 - 36 - 60 - 36 - 22, 36, 60, 36 };
    labelTable = [self tableIn: v frame: NSMakeRect(LX, y, W - 16, 220)
                       columns: [NSArray arrayWithObjects: @"Lon|Lon",
                                         @"Lat|Lat", @"Text|Text",
                                         @"Size|Pt", @"Color|Color",
                                         @"Justify|Just", nil]
                        widths: w editable: YES];
  }
  y += 226;
  GMButton(v, @"Add Label", NSMakeRect(LX, y, 90, 24), self,
           @selector(addLabel:));
  GMButton(v, @"Remove", NSMakeRect(LX + 96, y, 80, 24), self,
           @selector(removeLabel:));                       y += RH + 8;
  [self check: v key: @"LabelMarkers" title: @"Mark label positions"
        frame: NSMakeRect(LX, y + 4, 170, 22)];
  [self well: v key: @"MarkerColor" frame: NSMakeRect(LX + 180, y, 50, 28)];
  y += RH + 14;
  [self hint: v text: @"Double-click a cell to edit it. Colors are GMT "
                @"names (red, navy, ...) or r/g/b; justification codes "
                @"are TL TC TR ML MC MR BL BC BR."
       frame: NSMakeRect(LX, y, W - 2 * LX, 60)];

  /* ---- Decor ---- */
  v = [self addTab: @"Decor"];
  y = 8;
  GMSeparator(v, @"Scale bar", y, W);                      y += 26;
  [self check: v key: @"Scale" title: @"Show"
        frame: NSMakeRect(LX, y + 2, 90, 22)];
  [self popup: v key: @"ScalePos" items: GMPositions()
        frame: NSMakeRect(CX, y, 130, 24)];               y += RH + 2;
  GMLabel(v, @"Length (km):", NSMakeRect(LX, y + 3, 100, 20));
  [self field: v key: @"ScaleLength" frame: NSMakeRect(CX, y, 70, 22)];
  y += RH + 8;
  GMSeparator(v, @"Compass rose", y, W);                   y += 26;
  [self check: v key: @"Compass" title: @"Show"
        frame: NSMakeRect(LX, y + 2, 90, 22)];
  [self popup: v key: @"CompassPos" items: GMPositions()
        frame: NSMakeRect(CX, y, 130, 24)];               y += RH + 10;
  GMSeparator(v, @"Preview", y, W);                        y += 26;
  GMLabel(v, @"Resolution:", NSMakeRect(LX, y + 3, 100, 20));
  [self popup: v key: @"PreviewDPI"
        items: [NSArray arrayWithObjects: @"72", @"100", @"150", @"200",
                        @"300", nil]
        frame: NSMakeRect(CX, y, 80, 24)];
  GMLabel(v, @"dpi", NSMakeRect(CX + 86, y + 3, 30, 20));  y += RH + 12;
  [self hint: v text: @"Scale bars need a projection with a meaningful "
                @"scale - they fail on whole-world maps. Exports use "
                @"300 dpi for raster formats."
       frame: NSMakeRect(LX, y, W - 2 * LX, 60)];
}

@end
