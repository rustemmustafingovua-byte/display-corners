#!/bin/bash
# Hands-on verification of the debug overlay. Screenshots land in tests/captures.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CAP="$ROOT/tests/captures"
BIN="$ROOT/.build/release/DisplayCorners"
RADIUS="${1:-14}"
DOMAIN="gui/$(id -u)"
LABEL="com.local.display-corners"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
mkdir -p "$CAP"
PASS=0
FAIL=0
PID=""
AGENT_STARTED=0
OLD_BOUNDS=""

ok()   { echo "PASS: $1"; PASS=$((PASS+1)); }
bad()  { echo "FAIL: $1"; FAIL=$((FAIL+1)); }

agent_pid() {
  launchctl print "$DOMAIN/$LABEL" 2>/dev/null | awk '/^[[:space:]]*pid = / { print $3; exit }'
}

cleanup() {
  [ -n "$PID" ] && kill "$PID" >/dev/null 2>&1 || true
  if [ "$AGENT_STARTED" = 1 ]; then
    launchctl bootout "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  fi
  if [ -n "$OLD_BOUNDS" ]; then
    osascript -e "tell application \"Safari\" to set bounds of front window to {$OLD_BOUNDS}" >/dev/null 2>&1 || true
  fi
  osascript -e 'tell application "Finder" to activate' >/dev/null 2>&1 || true
}
trap cleanup EXIT

count_pink() {
  python3 - "$1" <<'PY'
import sys
from PIL import Image
im=Image.open(sys.argv[1]).convert('RGB')
w,h=im.size
c=0
for y in range(h-200,h):
 for x in list(range(0,200))+list(range(w-200,w)):
  r,g,b=im.getpixel((x,y))
  if r>150 and g<150 and b>60 and r>g+50: c+=1
print(c)
PY
}

[ -x "$BIN" ] || (cd "$ROOT" && swift build -c release) || exit 1
osascript -e 'tell application "Finder" to activate' >/dev/null 2>&1 || true
if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
  launchctl bootout "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
fi
pkill -u "$(id -u)" -x DisplayCorners >/dev/null 2>&1 || true
sleep 0.5

echo "=== 1. Baseline (no overlay)"
screencapture -x "$CAP/00-baseline.png"
BASE=$(count_pink "$CAP/00-baseline.png")
[ "$BASE" -lt 50 ] && ok "no pink corners without the utility" || bad "baseline already has pink corners ($BASE)"

echo "=== 2. Debug overlay, shape and symmetry"
DISPLAY_CORNERS_DEBUG=1 DISPLAY_CORNERS_FORCE_RADIUS="$RADIUS" "$BIN" --debug >"$CAP/verify.log" 2>&1 &
PID=$!
sleep 1.5
screencapture -x "$CAP/01-normal.png"
python3 "$ROOT/tests/check.py" "$CAP/01-normal.png" "$RADIUS" 2 \
  && ok "debug wedges match Apple continuous curve and mirror" || bad "shape/symmetry check failed"

echo "=== 3. Full-screen covering window hides the corners"
open -a Safari >/dev/null 2>&1 || true
sleep 2
OLD_BOUNDS=$(osascript -e 'tell application "Safari" to get bounds of front window' 2>/dev/null || true)
osascript -e 'tell application "Safari" to set bounds of front window to {0, 0, 1440, 900}' >/dev/null 2>&1 || true
sleep 1
osascript -e 'tell application "Finder" to activate' >/dev/null 2>&1 || true
sleep 1
for _ in $(seq 1 8); do
  FRONT=$(osascript -e 'tell application "System Events" to get name of first process whose frontmost is true' 2>/dev/null || true)
  [ "$FRONT" = "Safari" ] && break
  osascript -e 'tell application "Safari" to activate' >/dev/null 2>&1 || true
  sleep 1
done
sleep 2
screencapture -x "$CAP/02-fullscreen.png"
FS=$(count_pink "$CAP/02-fullscreen.png")
[ "$FS" -lt 50 ] && ok "corners hidden while a full-size window is frontmost" || bad "corners still visible ($FS pink px)"

echo "=== 4. Corners return after leaving full-screen"
if [ -n "$OLD_BOUNDS" ]; then
  osascript -e "tell application \"Safari\" to set bounds of front window to {$OLD_BOUNDS}" >/dev/null 2>&1 || true
fi
osascript -e 'tell application "Finder" to activate' >/dev/null 2>&1 || true
sleep 2
screencapture -x "$CAP/04-after-fullscreen.png"
BACK=$(count_pink "$CAP/04-after-fullscreen.png")
[ "$BACK" -gt 50 ] && ok "corners restored after exiting full-screen" || bad "corners did not return ($BACK pink px)"

echo "=== 5. Fixed position across a sequence of frames (spaces / Mission Control)"
open -a "Mission Control" >/dev/null 2>&1 || true
for i in 1 2 3 4 5; do
  screencapture -x "$CAP/03-frame-$i.png"
  python3 "$ROOT/tests/check.py" "$CAP/03-frame-$i.png" "$RADIUS" 2 >/dev/null \
    && ok "frame $i: corners pinned" || bad "frame $i: corners moved or changed shape"
  sleep 0.25
done

echo "=== 6. Recovery after kill -9 (launchd KeepAlive)"
if [ -f "$PLIST" ]; then
  [ -n "$PID" ] && kill "$PID" >/dev/null 2>&1 || true
  PID=""
  launchctl bootstrap "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  AGENT_STARTED=1
  sleep 2
  OLDPID=$(agent_pid)
  if [ -n "$OLDPID" ]; then
    kill -9 "$OLDPID" >/dev/null 2>&1 || true
    NEWPID=""
    for _ in $(seq 1 40); do
      NEWPID=$(agent_pid)
      [ -n "$NEWPID" ] && [ "$NEWPID" != "$OLDPID" ] && break
      sleep 0.25
    done
    [ -n "$NEWPID" ] && [ "$NEWPID" != "$OLDPID" ] \
      && ok "launchd restarted after kill -9 ($OLDPID -> $NEWPID)" \
      || bad "no restart after kill -9"
  else
    bad "agent did not start before kill -9"
  fi
else
  echo "SKIP: LaunchAgent not installed (run scripts/ctl.sh install)"
fi

echo "=== 7. Idle CPU (launchd agent)"
AGENT_PID=$(agent_pid)
sleep 5  # let startup work settle
if [ -n "$AGENT_PID" ]; then
  A=$(ps -o time= -p "$AGENT_PID" | tr -d ' ')
  sleep 3
  B=$(ps -o time= -p "$AGENT_PID" | tr -d ' ')
  python3 - "${A:-0:00.00}" "${B:-0:00.00}" <<'PY' && ok "idle CPU below 1%" || bad "idle CPU too high"
import sys
def secs(v):
    parts = [float(x) for x in v.split(':')]
    t = 0.0
    for p in parts: t = t * 60 + p
    return t
used = secs(sys.argv[2]) - secs(sys.argv[1])
print("   CPU time used in 3s: %.2fs" % used)
sys.exit(0 if used < 0.03 else 1)
PY
else
  echo "SKIP: no launchd agent running"
fi

echo "=== 8. Window metadata (all displays)"
AGENT_PID=$(agent_pid)
if [ -n "$AGENT_PID" ]; then
  swiftc -O "$ROOT/tests/window_info.swift" -o "$CAP/window_info" 2>/dev/null
  INFO=$("$CAP/window_info" "$AGENT_PID")
  echo "$INFO"
  SCREENS=$(printf '%s\n' "$INFO" | awk '/^screens=/{split($1,a,"=");print a[2]}')
  WINDOWS=$(printf '%s\n' "$INFO" | awk '/^windows=/{split($1,a,"=");print a[2]}')
  BAD_SHARE=$(printf '%s\n' "$INFO" | grep -c 'sharing=0' || true)
  [ "$WINDOWS" = "$SCREENS" ] && ok "one overlay per attached display ($WINDOWS/$SCREENS)" || bad "overlay count $WINDOWS != displays $SCREENS"
  [ "$BAD_SHARE" -ge 1 ] && [ "$BAD_SHARE" = "$WINDOWS" ] \
    && ok "all overlays excluded from capture (sharing=0)" || bad "sharing state mismatch"
  printf '%s\n' "$INFO" | grep -q 'layer=1000' \
    && ok "overlay window level is screenSaver (1000)" || bad "unexpected window level"
else
  echo "SKIP: no launchd agent running"
fi

echo
echo "_RESULT: $PASS passed, $FAIL failed. Captures: $CAP"
exit $((FAIL > 0))
