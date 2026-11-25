#!/bin/bash
# DisplayCorners — install / uninstall / status / restart.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LABEL="com.local.display-corners"
APP="$HOME/Library/Application Support/DisplayCorners/DisplayCorners.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOGDIR="$HOME/.local/state/display-corners"
BIN="$ROOT/.build/release/DisplayCorners"
DOMAIN="gui/$(id -u)"

agent_pid() {
  launchctl print "$DOMAIN/$LABEL" 2>/dev/null | awk '/^[[:space:]]*pid = / { print $3; exit }'
}

build() {
  echo "== Build"
  (cd "$ROOT" && swift build -c release)
  mkdir -p "$APP/Contents/MacOS"
  local tmp
  tmp=$(mktemp "$APP/Contents/MacOS/.DisplayCorners.XXXXXX")
  cp "$BIN" "$tmp"
  chmod 755 "$tmp"
  mv -f "$tmp" "$APP/Contents/MacOS/DisplayCorners"
  cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
  echo "App bundle: $APP"
}

install() {
  echo "== Unload current agent (if any)"
  launchctl bootout "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  build
  mkdir -p "$LOGDIR"
  sed -e "s|@@APP@@|$APP|g" -e "s|@@LOGDIR@@|$LOGDIR|g" \
    "$ROOT/LaunchAgent/$LABEL.plist" > "$PLIST"
  launchctl bootstrap "$DOMAIN" "$PLIST"
  wait_for_agent
  echo "Installed and started. Status:"
  status
}

uninstall() {
  launchctl bootout "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  local pid
  pid=$(agent_pid || true)
  [ -n "$pid" ] && kill "$pid" 2>/dev/null || true
  rm -rf "$APP"
  rm -f "$PLIST"
  echo "Uninstalled. Logs kept at $LOGDIR"
}

restart() {
  if [ ! -f "$PLIST" ]; then
    echo "LaunchAgent not installed: run '$0 install' first" >&2
    exit 2
  fi
  launchctl kickstart -k "$DOMAIN/$LABEL" 2>/dev/null || {
    launchctl bootout "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
    launchctl bootstrap "$DOMAIN" "$PLIST"
  }
  wait_for_agent
  status
}

stop() {
  launchctl bootout "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  local pid
  pid=$(agent_pid || true)
  [ -n "$pid" ] && kill "$pid" 2>/dev/null || true
}

wait_for_agent() {
  for _ in $(seq 1 20); do
    local pid
    pid=$(agent_pid || true)
    [ -n "$pid" ] && return 0
    sleep 0.25
  done
  echo "Warning: agent did not report a PID within 5s" >&2
}

status() {
  echo "Label:   $LABEL"
  local pid
  pid=$(agent_pid || true)
  if [ -n "$pid" ]; then
    echo "LaunchAgent: loaded (pid $pid)"
    ps -o pid=,stat=,%cpu=,rss=,etime=,comm= -p "$pid"
  else
    echo "LaunchAgent: NOT loaded"
  fi
  [ -f "$PLIST" ] && echo "Plist:   $PLIST" || echo "Plist:   not installed"
  [ -d "$APP" ] && echo "App:     $APP" || echo "App:     not installed"
  echo "Log:     $LOGDIR/debug.log (only in debug mode)"
}

debug() {
  local radius="${1:-14}"
  echo "Running debug overlay with forced radius ${radius}pt (Ctrl-C to stop)."
  DISPLAY_CORNERS_DEBUG=1 DISPLAY_CORNERS_FORCE_RADIUS="$radius" "$BIN" --debug
}

case "${1:-status}" in
  build) build ;;
  install) install ;;
  uninstall) uninstall ;;
  restart) restart ;;
  start) restart ;;
  stop) stop ;;
  status) status ;;
  debug) shift; debug "$@" ;;
  verify) shift; "$ROOT/scripts/verify.sh" "$@" ;;
  *) echo "Usage: $0 {build|install|uninstall|status|restart|stop|debug [radius]|verify}" >&2; exit 2 ;;
esac
