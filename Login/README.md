# Login.app — GNUstep graphical login for greetd

A NeXT-style login screen that starts **any installed desktop session,
Wayland or X11**. It is a greeter for [greetd](https://git.sr.ht/~kennylevinsen/greetd):
greetd does the privileged work (PAM, logind, starting the session), and
Login.app only draws the screen and relays the conversation.

```
systemd ─► greetd (root: PAM + logind)
             │  $GREETD_SOCK  (greetd-ipc(7): u32 length + JSON)
             ▼
           cage ─► Xwayland ─► Login.app        user _greetd, unprivileged
             │
             └─ after authentication greetd runs, as the user:
                  Wayland:  Exec= from /usr/share/wayland-sessions/*.desktop
                  X11:      x11-session "<Exec=>"  →  startx → Xsession
```

## Wayland and X11

There are two independent choices:

| | how |
|---|---|
| **What the login screen is drawn on** | `cage` (Wayland kiosk compositor) + Xwayland by default; `gnustep-login-greeter --xorg` uses a private, cookie-protected Xorg instead. Login.app itself is an X11 client either way: the GNUstep backend is X11. |
| **What the user logs into** | Session popup lists both `wayland-sessions/` and `xsessions/`. Wayland sessions are started directly; X11 sessions through `x11-session`, which runs `startx` on the greeter's VT and hands the command to Debian's `/etc/X11/Xsession` (so `~/.xsessionrc`, Xresources and ssh-agent work as usual). Same-named sessions get “(Wayland)”/“(X11)” added. |

`XDG_SESSION_TYPE`, `XDG_SESSION_DESKTOP` and `XDG_CURRENT_DESKTOP`
(from `DesktopNames=`) are passed to greetd and so reach logind.

## Security model

**What Login.app never does:** read `/etc/shadow`, call PAM, run as root,
or start the session itself. A crash or exploit in the GNUstep stack gives
an attacker the `_greetd` user on a screen that only it can see, and
greetd restarts the greeter.

**Authentication** is whatever `/etc/pam.d/greetd` says: passwords,
`pam_faillock` lockout, `pam_faildelay`, OTP (`pam_oath`, `pam_google_authenticator`),
fingerprint. Login.app makes no assumptions about the questions: the
password typed on the panel answers the *first* secret question; any further
question (visible or secret) is shown in place, info/error messages are
displayed and acknowledged.

**Kiosk hardening** (each is checked by the self-test or was verified by hand):

| escape route | closed by |
|---|---|
| Services menu (launches other apps) | no main menu items, `setServicesMenu:nil` |
| app icon, Info/Hide/Quit | `GSSuppressAppIcon`, empty menu, `applicationShouldTerminate:` → cancel |
| right-click menus | custom field editor and secure field return no menu (verified: no menu on fields or background) |
| pasteboard / X selection / drag & drop | field editor refuses copy, paste, yank, middle-click and drops |
| spell server (`GSspell`) | `GSDisableSpellCheckerServer`, no continuous spell checking |
| user bundles / themes / defaults | private `GNUstep.conf` in `$XDG_RUNTIME_DIR` (nothing from the greeter's home), `GSAppKitUserBundles = ()` |
| network | `NSPortIsMessagePort` (local sockets only); verified: no TCP/UDP listener |
| password in memory | answers go from the field into a fixed `mlock`ed buffer, the JSON request is built by hand in locked memory (no `NSJSONSerialization` copies), both are `explicit_bzero`ed after sending; the field and field editor are cleared at submit |
| core dumps / ptrace | `RLIMIT_CORE = 0`, `PR_SET_DUMPABLE = 0` (verified: `/proc/PID/fd` unreadable even for the same uid) |
| Xorg mode | own display, MIT cookie in the runtime dir, `-nolisten tcp` |
| state file | only the last user name and per-user session (`RememberLastUser = NO` turns user names off), written with umask 077 |
| power buttons | `systemctl poweroff/reboot` → logind + polkit; allowed only while no other user is logged in |

**Known limits**

* GNUstep starts `gpbs` (pasteboard server) when the app starts. It runs
  as `_greetd`, listens on a private UNIX socket only, and dies with the
  greeter's X server. Login.app never puts anything on the pasteboard.
* `NSSecureTextField` keeps its text in an `NSString` while you type; that
  copy can't be wiped by us, only released. (Same for every toolkit's
  password entry.) It is cleared at submit.
* `cage -s` keeps VT switching on, so a text console stays available to the
  admin if the greeter breaks. Remove `-s` in the launcher to disable it.
* **This is not a screen locker.** Locking a running session is a different
  problem; on Wayland it needs a compositor with `ext-session-lock-v1`, on
  X11 lockers are inherently weaker.

## Files

| file | |
|---|---|
| `main.m` | process hardening, forced defaults, kiosk menu |
| `LGLoginController.*` | the screen and the greetd conversation (state machine) |
| `LGGreetd.*` | greetd IPC client; requests run on a worker thread |
| `LGSessions.*` | `.desktop` session discovery, `Exec=` parsing, env |
| `LGConfig.*` | `/etc/GNUstep/Login.plist` + remembered user/session |
| `LGSelfTest.m` | scripted self-test (`make selftest=yes`) |
| `scripts/gnustep-login-greeter.in` | what greetd runs: cage / Xorg / plain |
| `scripts/x11-session`, `x11-client` | X11 session start through startx + Xsession |
| `tools/mock-greetd.py` | fake greetd with test accounts, for development |
| `data/` | default config, example greetd config, man page |

## Build, test, install

```sh
make                         # Login.app
make check                   # 36-check self-test against the mock greetd (private Xvfb)
dpkg-buildpackage -us -uc -b # gnustep-login_1.0_amd64.deb
```

Developing against the mock (no greetd needed):

```sh
tools/mock-greetd.py /tmp/g.sock &
GREETD_SOCK=/tmp/g.sock ./Login.app/Login
```

Accounts in the mock: `alice`/`secret`; `bob`/`hunter2` then code `123456`;
`carol` (no password); `dave`/`pw` (session fails to start).

Switching the real display manager is described in `debian/README.Debian`
— installing the package does not do it.

## Configuration

`/etc/GNUstep/Login.plist` (all optional, see the installed file):
`Title`, `Banner`, `BackgroundColor`, `RememberLastUser`, `DefaultSession`,
`HiddenSessions`, `WaylandSessionDirs`, `X11SessionDirs`, `X11Wrapper`,
`AllowPowerActions`, `PowerOffCommand`, `RestartCommand`, `StateFile`.

## GNUstep / GCC gotchas found while building it

* Debian's GCC Objective-C has no blocks: use function pointers.
* A default button with key equivalent `\r` fires *in addition* to a text
  field's action on Return → the password would be sent empty. Login.app has
  no Return key equivalent; the fields handle Return.
* Under Xvfb without a window manager, `xdotool click` moves X focus away;
  call `xdotool windowfocus` again before typing.
* Debian `startx` splits its client arguments into words while `Xsession`
  wants the session command as exactly one argument → passed in the
  environment (`GNUSTEP_LOGIN_X11_SESSION`).
