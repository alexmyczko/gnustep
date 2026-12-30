# DisplayConfig.app

Monitor setup for GNUstep: arrangement, resolution, refresh rate,
rotation, scale, brightness, contrast and colour. Works on

* **Wayland** compositors with wlr-output-management (Hyprland, sway,
  river, wayfire, labwc, niri, ...) through `wlr-randr`. This is the same
  protocol wdisplays uses.
* **X11** through `xrandr`, like arandr.

The backend is picked automatically: Wayland if `WAYLAND_DISPLAY` is set,
otherwise X11. You can override it with Display ▸ Backend. Under Wayland,
xrandr only sees Xwayland's emulated outputs. DisplayConfig detects this
and says so.

## Features

* **Arrangement canvas.** Monitors are drawn at their logical size, so a
  4K monitor at scale 2 is as big as a 1080p one. Drag them around:
  - edges snap together;
  - a monitor dropped with a gap, or overlapping another, is moved the
    shortest way until it touches its neighbours without overlapping;
  - arrow keys nudge the selected monitor (Shift for 100 px).

  Monitors that are off sit in a tray at the bottom. Double-click one to
  turn it on. A bar marks each monitor's physical top edge, so you can
  see its rotation.
* **Per monitor:** on/off, resolution, refresh rate, rotation, flip and
  position.
  - Wayland adds fractional scale, adaptive sync (VRR) and custom modes.
  - X11 adds the primary display, mirroring (`--same-as`) and vertical flip.
  - The info line shows the physical size, diagonal, dpi and the
    resulting desktop size.
* **Apply with a safety net.** After Apply you have 15 seconds to press
  Keep, otherwise the old layout comes back. Use this when a mode leaves
  you with a black screen.
* **Hardware brightness and contrast**, which change the monitor itself:
  - External monitors use DDC/CI through `ddcutil` (VCP 0x10 brightness,
    0x12 contrast). Monitors are matched by EDID model first, then by
    connector name.
  - Laptop panels use the kernel backlight, set through logind
    (`SetBrightness`, so no root and no udev rules), with brightnessctl
    as a fallback.
* **Software brightness, contrast, gamma and warmth** (colour temperature),
  which change the picture sent to the monitor:
  - X11: CRTC gamma ramps (libXrandr).
  - Wayland: the bundled `dc-gamma` helper, which uses
    wlr-gamma-control. Hyprland (0.4x and later) refuses that protocol,
    so there it uses Hyprland's colour matrix (`hyprland-ctm-control-v1`).
    A matrix can only do brightness and warmth, so the contrast and gamma
    sliders are disabled on Hyprland.
  - Settings are kept after DisplayConfig quits, and re-applied at the
    next start and after a layout change.
* **Profiles:** save the current layout under a name and apply it from
  the Profiles menu.
* **Export:** a shell script (`wlr-randr`/`xrandr` plus `dc-gamma`), a
  kanshi profile, or Hyprland `monitor =` lines.

## Making settings permanent

Compositors and X servers forget output settings when you log out, and
Hyprland also resets them when its config is reloaded. Either export the
config (Hyprland: paste the `monitor =` lines into `hyprland.conf`;
sway/river/...: use kanshi), or save a profile and run it at login:

    DisplayConfig.app/DisplayConfig -DCApplyProfile Home

This applies the profile and the saved software colours without opening a
window, and exits with status 1 if the profile doesn't exist or doesn't
match. For Hyprland:
`exec-once = /path/to/DisplayConfig.app/DisplayConfig -DCApplyProfile Home`.

## dc-gamma

    dc-gamma NAME=B,C,G[,R,G,B] ...   brightness, contrast, gamma, channel gains
    dc-gamma --query                  current settings
    dc-gamma --stop                   restore everything
    dc-gamma --list                   outputs and supported protocols

Compositors drop the gamma settings when the client disconnects. So the
first call stays in the background as a small daemon, listening on
`$XDG_RUNTIME_DIR/dc-gamma-$WAYLAND_DISPLAY.sock`. Later calls pass their
values to it, so moving a slider doesn't flicker. The daemon exits when
every output is back to neutral. It lives in `DisplayConfig.app/Resources/`.

## Building

Debian packages: `gnustep-devel`, `libxrandr-dev`, `libwayland-dev`,
`wayland-protocols`. Optional: `hyprland-protocols`, for the Hyprland
colour matrix in dc-gamma.

    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    make
    openapp ./DisplayConfig.app

Needed at runtime: `wlr-randr` (Wayland) or `x11-xserver-utils` (X11).
Optional: `ddcutil` for external monitor brightness/contrast; your user
must be able to open `/dev/i2c-*`. The icon is drawn in code
(`DCIcon.m`); redraw it with `make icons`.

## Testing

    make selftest=yes
    ./DisplayConfig.app/DisplayConfig -DCSelfTest YES      # from this directory

The test checks the parsers against real captured output in `tests/`
(Hyprland JSON and text, Xwayland and native `xrandr --verbose` with
EDID, `ddcutil detect`), plus command generation, layout and colour maths.
When the backend finds a Wayland session it then drives the app live:
- apply, custom modes, off/on;
- the UI popups, and Apply with the countdown expiring and reverting;
- Keep, profiles, export;
- the software-colour error path.

It finishes with xrandr apply and gamma ramps on the X server the app
runs on. Run it **against a headless sway, never your real desktop**:

    cat > /tmp/sway-test.conf <<EOF
    xwayland disable
    EOF
    mkdir -m 700 /tmp/rt
    env -u DISPLAY -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE \
        XDG_RUNTIME_DIR=/tmp/rt WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 \
        WLR_LIBINPUT_NO_DEVICES=1 sway -c /tmp/sway-test.conf &
    Xvfb :96 -screen 0 1600x1000x24 &
    env -u HYPRLAND_INSTANCE_SIGNATURE DISPLAY=:96 XDG_RUNTIME_DIR=/tmp/rt \
        WAYLAND_DISPLAY=wayland-1 ./DisplayConfig.app/DisplayConfig -DCSelfTest YES

**Always use `xwayland disable`** in the test compositor. Otherwise its
Xwayland can take X display `:0` from your real session (Hyprland's
Xwayland leaves no `/tmp/.X0-lock`), so your new X11 apps can no longer
connect to `:0`.

## Source layout

| File | Purpose |
|------|---------|
| `DCOutput` | Output and mode model, logical sizes, profile dictionaries, layout helpers |
| `DCBackend` | `DCWlrBackend` (wlr-randr JSON and text, args) and `DCXrandrBackend` (`--verbose` parser, EDID, args) |
| `DCLayoutView` | The arrangement canvas: drawing, drag, snap, glue, tray |
| `DCAppController` | Window, inspector, menus, apply/confirm/revert, identify, profiles, export |
| `DCColor` | DDC/CI and backlight probing and setting, software colour, worker thread |
| `DCXGamma.c` | X11 gamma ramps (plain C: Xlib clashes with AppKit) |
| `helper/dc-gamma.c` | Wayland colour daemon (wlr-gamma-control, Hyprland CTM) |
| `DCTask` | posix_spawn runner with timeout (safe on the worker thread) |
| `DCIcon` | The icon, drawn in code |
| `DCSelfTest` | Scripted test (`make selftest=yes`) |

## GNUstep / platform notes

* GCC's Objective-C runtime has no blocks: the worker uses
  `performSelector:onThread:` with a coalescing request table, so dragging a
  slider only sends the latest value to slow DDC/CI monitors.
* NSBox content views are not flipped; rows are laid out from the top by
  hand.
* wlr-randr JSON has `null` for the scale/transform/position of a
  disabled output; `[NSNull doubleValue]` is not 0 on GNUstep, so every
  number goes through a type check.
* Some compositors list no modes for a disabled output. DisplayConfig
  remembers the modes it saw while the output was on and sends them as
  `--custom-mode`, because wlr-randr's `--mode` only accepts modes listed
  right now. Applying always re-checks the current list, which also keeps
  revert working after a custom mode replaced the list.
* Debian's `hyprland-ctm-control-v1.xml` has a `<description>` without a
  summary, which `wayland-scanner` rejects; the makefile patches a copy.
