# Maps.app — development Q&A

A record of the questions and requests during the session of 2026-12-30, with the answers
and what was changed. (The conversation that first built the app happened earlier and is
not part of this log.)

---

## 1. "That's basically Apple Maps, 1:1. Is all the data from OSM/Wikipedia, not Apple?"

**Answer:** No Apple data at all. I checked every network endpoint in the source, and
none of them is an Apple server. It was not *only* OSM and Wikipedia, though.

OpenStreetMap data, served by different hosts:
- **Vector map (Explore/Dark):** OpenFreeMap, which uses OpenMapTiles built from OSM
- **Raster styles:** OSM Carto, HOT, ÖPNVKarte (transit), CyclOSM, OpenTopoMap
  (OpenTopoMap also uses NASA SRTM elevation for hill shading)
- **Search:** Photon (komoot) and Nominatim
- **POI details:** Overpass API
- **Routing and elevation profiles:** Valhalla on the FOSSGIS server

Wikimedia:
- Wikipedia page summaries and Wikidata sitelinks

Not OSM or Wikimedia:
- **Satellite imagery: Esri World Imagery.** This was proprietary imagery, the only
  source that wasn't open data.
- **Weather and air quality:** Open-Meteo
- **"Locate me":** ipwho.is / ipapi.co. These receive your IP address.
- **Street-level photos:** links to Panoramax

Visuals:
- The icons were drawn in code, not taken from Apple's assets, but some glyph names
  imitated SF Symbols (`cloud.sun`, `fork.knife`, …).
- The light palette was hand-tuned to look like Apple Maps, and the UI used Apple's exact
  system colours (`#007AFF`, `#FF3B30`, …).
- The app icon resembled Apple's Maps icon.

## 2. "Use open imagery. Document that answer in README.md. Really avoid copying Apple symbols / exact colours, but don't make it as ugly as Google Maps. More grey, less white."

**Changes:**
- **Satellite:** Esri replaced by **EOX Sentinel-2 cloudless 2016** (CC BY 4.0,
  modified Copernicus data). Its native resolution is 10 m/px, so it is capped at z15
  and over-zoomed beyond that. Attribution was updated.
- **Colours:** every Apple system colour was replaced in one pass by an original
  palette: cobalt accent, clay reds, muted greens, slate greys. The light map palette
  became "slate": grey land, white roads, muted greens.
- **Glyph IDs:** SF Symbols-style names were renamed (`fork.knife` → `cutlery`,
  `star.fill` → `star-solid`, `mappin.circle` → `poi`, …). Saved libraries are migrated
  on load: unknown glyph names fall back to the default, and old saved colours are
  mapped to the new palette.
- **App icon:** redrawn as a folded three-panel paper map on a slate tile, with a dashed
  route and a pin.
- **README:** the data-source answer was documented there.

## 3. "No Add to Guide, no Favourites. Dialogs should have the NeXTSTEP/OpenStep/GNUstep look, not macOS (remove theming)."

**Question back:** the modal panels were already native AppKit. The macOS feel came from
the custom-drawn sidebar cards, floating buttons, style picker and pill buttons. What
should become native?
**User chose:** the whole UI.

**Changes:**
- **Removed:** Guides (pages, "Add to Guide", New Guide prompt) and Favourites (chips,
  pages, star button, map markers). Old entries are kept untouched in `Library.plist`.
- **Native UI:**
  - The sidebar is a grey pane docked beside the map instead of a floating card.
  - Search and directions fields are bezelled `NSTextField`s.
  - Buttons are `NSButton`/`NSButtonCell`, mode buttons are push-on/push-off.
  - The list sits in an `NSScrollView` (NeXT scroller on the left), with groove section
    separators and system font and colours.
  - Map buttons are standard buttons, and the style chooser is an `NSMenu` pop-up.
- The map cartography keeps its own style.

## 4. "Also no Panoramax links."

**Changes:** removed "Look Around (Panoramax)" from the place "More" menu and the map
context menu.

## 5. "Also drop the weather / air quality part."

**Changes:** removed the weather badge, the Open-Meteo forecast and air-quality
requests, and the weather glyph and text helpers. The About panel and credits were
updated.

**Fixes found while testing:**
- A tiny or off-screen saved window frame is now clamped (minimum 720×480, kept on the
  visible screen).
- Narrow windows, such as a small tile in a tiling window manager, give the sidebar at
  most about half the width, so frames never go negative.
- Self-test: 17/17 passed.

## 6. "When resizing the window, sometimes the search field is off the screen at the top."

**Cause:** the sidebar was positioned by autoresizing masks in a non-flipped content view
and re-laid out only from the map's frame-change notification. During a live resize the
two could fall out of step, and the sidebar's top edge ended up above the window.

**Fix:** a new `MPContentView` (in `MPAppController.m`) is flipped and lays out the
sidebar and map itself on every resize. It no longer relies on autoresizing masks or
notifications. Tested with repeated and rapid resizes on a private display.

## 7. "Also remove the Home & Work things. Where do the POIs come from?"

**Changes:**
- Removed the Home & Work section, "Set as Home/Work" in the menu, the home/work map
  pins and the directions suggestions.
- Saved home/work entries stay untouched in `Library.plist`.

**Answer:** all POIs are OpenStreetMap data, through different servers:

| What you see | Source |
|---|---|
| POI icons and labels on the map | `poi` layer of the OpenFreeMap vector tiles (OpenMapTiles from OSM) |
| Find Nearby (Restaurants, Coffee, Fuel, …) | Live Overpass API queries on OSM tags, e.g. `amenity=cafe` (`MPServices.m`) |
| Search results and type-ahead | Photon (komoot), built from OSM |
| Place details (address, hours, phone, website) | Nominatim, plus Overpass for the full OSM tags |
| "About" text and photo | Wikipedia / Wikimedia Commons via the place's `wikipedia`/`wikidata` tag |

Missing or wrong POIs can be fixed through "Improve OpenStreetMap" or "Edit on
OpenStreetMap".

## 8. "Write our Q&A into HISTORY.md, all of it."

This file.
