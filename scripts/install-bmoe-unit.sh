#!/bin/bash
# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Claude Generated: creates the systemd user unit bmoe-server.service, which SailorAI starts and
# stops (docs/LOCAL_MODEL.md). Runs ON THE DEVICE as the normal user (not root), or from the computer:
#   ssh defaultuser@<phone> 'bash -s -- --ctx 8192' < scripts/install-bmoe-unit.sh
# No autostart: the unit is written and made known to systemd, neither enabled nor started.
set -eu

MODEL="Bienenelfe-Mini-Q6_K.gguf"
CTX=16384
PORT=8765
ACTION=install
UNIT=bmoe-server.service

usage() {
  cat <<USAGE
Usage: install-bmoe-unit.sh [--model FILE] [--ctx TOKENS] [--port PORT] [--print | --uninstall]
  --model FILE   model file name in ~/saillm/models   (default $MODEL)
  --ctx TOKENS   context window                       (default $CTX; Xperia 10 III: 8192)
  --port PORT    port on 127.0.0.1                    (default $PORT)
  --print        only print the unit, change nothing
  --uninstall    stop the service and remove the unit
USAGE
}
die() { echo "install-bmoe-unit.sh: $*" >&2; exit 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --model|--ctx|--port)
      [ $# -ge 2 ] || die "$1 needs a value"
      case "$1" in --model) MODEL="$2" ;; --ctx) CTX="$2" ;; --port) PORT="$2" ;; esac
      shift 2 ;;
    --print) ACTION=print; shift ;;
    --uninstall) ACTION=uninstall; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $1" ;;
  esac
done
case "$CTX" in ''|*[!0-9]*) die "--ctx must be a number" ;; esac
case "$PORT" in ''|*[!0-9]*) die "--port must be a number" ;; esac
# A plain file name: it goes into the unit's command line
case "$MODEL" in ''|-*|*[!A-Za-z0-9._+-]*) die "--model must be a file name (letters, digits, . _ + -)" ;; esac

unit_text() {   # %h = the user's home directory (systemd)
  cat <<UNITTEXT
[Unit]
Description=bmoe-server, local language model for SailorAI

[Service]
Type=simple
WorkingDirectory=%h/saillm
ExecStart=%h/saillm/bin/bmoe-server --chat-only --port $PORT --scan-dir %h/saillm/models --data-dir %h/saillm/data -m %h/saillm/models/$MODEL -c $CTX --log-file %h/saillm/server.log
Restart=no
UNITTEXT
}

if [ "$ACTION" = print ]; then unit_text; exit 0; fi

[ "$(id -u)" -ne 0 ] || die "run it as the normal user, not as root (a user unit is written)"
DIR="${HOME:?}/.config/systemd/user"
if [ "$ACTION" = uninstall ]; then
  systemctl --user stop "$UNIT" 2>/dev/null || true
  rm -f "${DIR:?}/${UNIT:?}"
  systemctl --user daemon-reload
  echo "Removed $DIR/$UNIT"
  exit 0
fi

[ -x "$HOME/saillm/bin/bmoe-server" ] || echo "Warning: ~/saillm/bin/bmoe-server not found or not executable" >&2
[ -f "$HOME/saillm/models/$MODEL" ] || echo "Warning: ~/saillm/models/$MODEL not found" >&2
mkdir -p "$DIR"
unit_text > "$DIR/$UNIT"
systemctl --user daemon-reload
echo "Written: $DIR/$UNIT (no autostart)"
echo "A server started by hand on port $PORT must be stopped first."
echo "Start: systemctl --user start $UNIT    or in SailorAI: Settings, the provider, Start server"
