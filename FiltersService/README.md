# gnustep-filters.services

A GNUstep service that puts the classic text filters from the Debian
[`filters`](http://joeyh.name/code/filters/) package into the **Services**
menu of every GNUstep application. Select some text, choose
**Services ▸ Filters ▸ Swedish Chef**, and the selection is replaced
with the filtered text.

## Filters offered

B1FF, Brooklyn (NYC), Censor, Cockney, Eleet, Elmer Fudd, German Accent
(Kraut), Hillbilly (Jethro), Jibberish (random mix), Jive, Ken (rhyming
slang), Kenny (encode/decode), Ky00te, LOLcat, NetHackify, Newspeak,
Pirate, Rasterman, Scottish, Scramble, Spammer, StudlyCaps, Swedish Chef,
Unicode Lookalikes, Upside Down.

`fanboy` is left out on purpose: it drops every word that isn't on its
topic list, so on ordinary text it would wipe out the selection.

## How it works

`Filters.service` is a small Objective-C tool. Its `Info-gnustep.plist`
has one `NSServices` entry per filter, all with the same message
(`filterText`) and port (`Filters`); `NSUserData` carries the filter's
command name. The provider:

* only runs commands that appear in its own `NSServices` list, as
  `/usr/games/<name>`, through NSTask (no shell);
* sets `PATH=/usr/games:/usr/bin:/bin`, so `jibberish` finds the other
  filters and not some other `nyc`;
* sets `PERL_UNICODE=SDA`, so byte-oriented filters (`upside-down`,
  `rasterman`, ...) don't break non-ASCII text;
* always sends a trailing newline (several filters drop a last line
  without one) and removes it again if the selection had none;
* leaves the selection unchanged, with an error, if a filter fails,
  produces no output, or runs longer than 20 seconds;
* quits after 10 idle minutes and is started again on demand.

To add a filter, add an entry to `FiltersInfo.plist`. The menu and the
whitelist both come from that file.

## Build and install

    make
    make check          # runs every filter through the service code path
    sudo make install   # GNUSTEP_INSTALLATION_DOMAIN=SYSTEM for /usr
    make_services       # as your user: refresh the Services menu cache

Command-line test modes (no GUI needed):

    Filters.service/Filters --list
    echo "Hello world" | Filters.service/Filters --filter chef
    Filters.service/Filters --self-test

`tests/svc-client.m` calls a service through `NSPerformService()`, the
same way the Services menu does:

    tests/obj/svc-client "Filters/Swedish Chef" "Hello world"

## Debian

    dpkg-buildpackage -us -uc -b

builds `gnustep-filters.services`, which depends on `filters` and
`gnustep-gui-runtime`. See `debian/README.Debian`.

## Notes

* AppKit/NSApplication.h declares `NSUnRegisterServicesProvider`, but
  libgnustep-gui exports `NSUnregisterServicesProvider`; `main.m`
  declares the exported name itself.
* gnustep-make's `service.make` wants `FiltersInfo.plist` *without* the
  outer braces; it wraps the contents itself.

License: GPL-2+.
