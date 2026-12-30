# Maps.app

A GNUstep maps application built on open data: OpenStreetMap, Wikipedia/Wikidata and
Copernicus Sentinel-2 imagery. The window uses stock GNUstep/OpenStep widgets (system
font, grey panels, bezelled buttons, NeXT-style menus and scrollers), so it follows your
GNUstep theme. Only the map itself has its own cartography, which is drawn in code with
the Inter font for labels. There are no images or nibs.

## Features

- **Map styles** (View ▸ Cmd-1…8):
  - Explore (vector, light)
  - Standard
  - Humanitarian
  - Transit
  - Cycling
  - Terrain
  - Satellite (Sentinel-2 cloudless, with vector labels)
  - Dark (vector)
- **Vector base map** from OpenFreeMap (OpenMapTiles schema).
  - Decoded and rendered with cairo on worker threads.
  - Labels are placed with collision detection, including rotated road names, shields and clickable POI badges.
- **Map interaction:**
  - Smooth anchored zoom, kinetic panning, fly-to animations.
  - Scale bar. The map style button opens a pop-up menu with styles, scale and high-resolution tiles.
  - Context menu: Drop Pin, What's Here?, Directions From/To Here, Copy Coordinates, Edit on OSM.
- **Search:**
  - Type-ahead suggestions (Photon), full search, coordinate search.
  - "Search This Area".
  - Find Nearby categories (Overpass) with open/closed status.
- **Place cards:**
  - Address, Wikipedia summary and image.
  - Opening hours with a live "Open · Closes 18:00" line.
  - Phone, website, accessibility and other OSM details.
  - Share.
- **Directions** (Valhalla):
  - Drive, walk and cycle, with alternative routes and multiple stops.
  - Avoid tolls, highways, ferries or hills.
  - Turn-by-turn steps, elevation profile for walking and cycling.
  - Copy directions, open the route on openstreetmap.org.
- **Library:** Recents, stored in `~/GNUstep/Library/Maps/Library.plist`.
  Favourites, Guides and Home/Work from older versions are left untouched in that file but no longer shown.
- **App features:**
  - Export the map as PNG, print, copy a link.
  - Preferences: units, label language, default transport mode, locate on launch, clear cache.

## Build and run

    make                 # needs gnustep-gui, libcurl, cairo; Inter font recommended
    make icons           # regenerate Maps.tiff (drawn in MPGlyphs.m), then `make` again
    openapp ./Maps.app

Self-test (offline checks of projection, polyline decoding, opening hours and the place model):

    make selftest=yes && ./Maps.app/Maps -MPSelfTest YES

Startup defaults for testing or scripting:

| Default | Example |
|---|---|
| `-MPStartCenter` | `"lat,lon,zoom"` |
| `-MPStartStyle` | `dark` |
| `-MPStartSearch` | `"cafe"` |
| `-MPStartCategory` | `0` |
| `-MPStartRoute` | `"lat,lon,Name;lat,lon,Name"` |
| `-MPStartMode` | `0`, `1` or `2` (drive, walk, cycle) |
| `-MPLocateOnLaunch` | `NO` |

Environment variables: `MP_TIMING=1` logs frame times. `MP_DUMP_DIR=dir` writes rendered vector tiles as PNG files.

## Data sources

Maps does not use any Apple data, services or assets. Nothing is fetched from Apple
servers. Every network request goes to one of the services below. They are all free,
public and mostly open-data. The app sends a proper User-Agent, caches responses on disk
under `~/GNUstep/Library/Caches/Maps`, and throttles Nominatim to 1 request/s.

| Purpose | Service | Data and licence |
|---|---|---|
| Vector tiles (Explore, Dark) | OpenFreeMap | OpenStreetMap via OpenMapTiles (ODbL) |
| Raster tiles | openstreetmap.org, OSM France (HOT), ÖPNVKarte, CyclOSM, OpenTopoMap | OpenStreetMap (ODbL); OpenTopoMap also uses NASA SRTM elevation |
| Satellite imagery | EOX Sentinel-2 cloudless 2016 | Modified Copernicus Sentinel-2 data, CC BY 4.0 |
| Search | Photon (komoot) | OpenStreetMap |
| Reverse geocoding and details | Nominatim | OpenStreetMap |
| Nearby and identify | Overpass API | OpenStreetMap |
| Routing and elevation | Valhalla (FOSSGIS) | OpenStreetMap (+ open elevation data) |
| Place summaries and photos | Wikipedia / Wikidata / Wikimedia Commons | CC BY-SA and per-file licences |
| Approximate location | ipwho.is, falling back to ipapi.co | Your IP address is sent to these services. Turn it off with "Find approximate location at launch" in Preferences. |

The links in the app only open openstreetmap.org (view, edit, notes, directions) and
the websites, phone numbers and Wikipedia pages listed in OSM data.

Satellite imagery is 10 m per pixel, so it gets soft beyond zoom 15. Sharper open
imagery only exists for some regions (for example national orthophotos), and none of it
covers the whole world.

For heavy use, please run your own instances. Tile and API usage policies apply.

### Design

The UI is built from stock AppKit controls and system colours, in the NeXTSTEP/OpenStep
tradition. The map palette ("slate": grey land, white roads, muted greens), the POI
colours, the glyphs (hand-drawn Bézier paths in `MPGlyphs.m`) and the app icon are
original to this project. None of them are taken from Apple Maps, SF Symbols or Google Maps.

## Limitations

- No live traffic and no public-transit routing; the Transit style only shows lines on the map.
- Location comes from your IP address, so it is approximate (GNUstep has no location service).
- No street-level imagery, weather or air quality.
- No 3D, flyover or offline map downloads.
- Vector detail stops at z14 data (over-zoomed beyond that), as served by OpenFreeMap.

## GNUstep notes (for hackers)

- **Compiler:** built with GCC's Objective-C, so no ARC, blocks, `@autoreleasepool` or literals. Instance variables live in headers.
- **Return in text fields:** pressing Return ends editing instead of sending `insertNewline:`. The search field handles it in the action method.
- **Field-editor background:** the field editor sits in an NSClipView that paints a grey background. `-[MPSearchField styleEditor]` turns it off.
- **Click-through:** the first click on an inactive window only activates it, unless the view returns YES from `acceptsFirstMouse:`.
- **Timezones:** some gnustep-base builds cannot parse current tzdata files and fall back to UTC. `main.m` sets the default zone from libc's UTC offset unless `TZ` or the `Local Time Zone` default is set.
- **Sorting:** sorting large NSArrays with `compare:` was slow and printed deprecation warnings. The hot paths use C `qsort`.
