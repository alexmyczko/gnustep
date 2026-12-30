#!/bin/sh
# Build Login with the self-test and run it against the mock greetd.
#   tools/selftest.sh [DISPLAY]     (default: a private Xvfb on :93)
set -e
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d /tmp/login-selftest.XXXXXX)
mock= xvfb=
cleanup() { kill $mock $xvfb 2>/dev/null; rm -rf -- "$t"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

disp=${1:-}
if [ -z "$disp" ]; then
    disp=:93
    while [ -e /tmp/.X11-unix/X${disp#:} ] || [ -e /tmp/.X${disp#:}-lock ]; do
        disp=:$(( ${disp#:} + 1 ))
    done
    Xvfb "$disp" -screen 0 1280x800x24 >/dev/null 2>&1 & xvfb=$!
    sleep 1
fi

# session fixtures
mkdir -p "$t/w1" "$t/w2" "$t/x"
printf '[Desktop Entry]\nName=Sway Local\nExec=sway\n' > "$t/w1/sway.desktop"
printf '[Desktop Entry]\nName=Sway\nExec=sway --old\n' > "$t/w2/sway.desktop"
printf '[Desktop Entry]\nName=GNOME\nExec=gnome-session\nDesktopNames=GNOME;\n' > "$t/w2/gnome.desktop"
printf '[Desktop Entry]\nName=Hidden\nExec=x\nHidden=true\n' > "$t/w2/hidden.desktop"
printf '[Desktop Entry]\nName=Secret WM\nExec=secretwm\n' > "$t/w2/secret.desktop"
printf '[Desktop Entry]\nName=GNOME\nExec=gnome-session --x\nDesktopNames=GNOME;Classic;\n' > "$t/x/gnome.desktop"
printf '[Desktop Entry]\nName=Missing\nExec=nope\nTryExec=/nonexistent/nope\n' > "$t/x/missing.desktop"
printf '# comment\n[Desktop Entry]\nName=Window Maker\nName[de]=Window Maker DE\nExec=wmaker\n[Other]\nName=Bad\n' > "$t/x/wmaker.desktop"

cat > "$t/Login.plist" <<EOP
{
  WaylandSessionDirs = ("$t/w1", "$t/w2");
  X11SessionDirs = ("$t/x");
  HiddenSessions = ("wayland/secret");
  StateFile = "$t/state.plist";
  Banner = "Self-test";
}
EOP
mkdir -p "$t/defaults"
cp /etc/GNUstep/GNUstep.conf "$t/GNUstep.conf"
echo "GNUSTEP_USER_DEFAULTS_DIR=$t/defaults" >> "$t/GNUstep.conf"

python3 -I "$here/tools/mock-greetd.py" "$t/greetd.sock" --log "$t/mock.log" & mock=$!
sleep 0.5

cd "$here"
# gnustep-make does not notice changed flags: always build from clean
make -s clean >/dev/null
make -s selftest=yes >/dev/null
rc=0
DISPLAY=$disp LANG=de_DE.UTF-8 GNUSTEP_CONFIG_FILE="$t/GNUstep.conf" \
  LOGIN_CONFIG="$t/Login.plist" GREETD_SOCK="$t/greetd.sock" LG_MOCK_LOG="$t/mock.log" \
  timeout 120 ./Login.app/Login -LGSelfTest YES 2>&1 | grep -v 'Failed to determine offsets' || rc=$?
# leave a normal build behind
make -s clean >/dev/null; make -s >/dev/null
exit $rc
