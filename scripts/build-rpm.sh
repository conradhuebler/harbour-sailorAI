#!/bin/bash
# Claude Generated
# Build the noarch RPM on a plain Linux host, without the Sailfish SDK
# (same approach as harbour-tidalplayer/scripts/build-rpm.sh).
# The app is QML/JS only, so the package is a file tree:
#   qml/, translations (*.qm), .desktop, icons, D-Bus service.
# Needs: rpmbuild (Manjaro: rpm-tools) and lrelease (lrelease-qt5 or lrelease6).
# Usage: scripts/build-rpm.sh [outdir]      default outdir: ./rpm-out
#        RUN_TESTS=1 scripts/build-rpm.sh   run scripts/run-tests.sh first, no RPM if a check fails
# Run the checks before every build (scripts/run-tests.sh, see tests/README.md).
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
# Claude Generated: optional test gate. Without RUN_TESTS=1 the build does not run the checks
# (it only reminds of them at the end), so a missing qml6/Pillow never blocks a build silently.
if [ "${RUN_TESTS:-0}" = 1 ]; then
  "$SRC/scripts/run-tests.sh" || { echo "run-tests.sh failed: no RPM built" >&2; exit 1; }
fi
OUT="$(mkdir -p "${1:-$SRC/rpm-out}" && cd "${1:-$SRC/rpm-out}" && pwd)"
NAME=harbour-sailorAI
SPEC="$SRC/rpm/$NAME.spec"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/stage"
SHARE="$STAGE/usr/share/$NAME"

command -v rpmbuild >/dev/null || { echo "rpmbuild fehlt (Manjaro: sudo pacman -S rpm-tools)" >&2; exit 1; }
LRELEASE=$(command -v lrelease-qt5 || command -v lrelease6 || command -v lrelease || true)
[ -n "$LRELEASE" ] || { echo "lrelease fehlt" >&2; exit 1; }

# 1. What the .pro does at build time: the shared JS files are copied into qml/js
#    (POST_LINK). Both copies are kept in lockstep; fail loudly if they drifted.
for f in ApiAbstraction AliasManager EndpointBuilder ConfigLoader; do
  cmp -s "$SRC/api-abstraction-layer/src/js/$f.js" "$SRC/qml/js/$f.js" \
    || { echo "$f.js: api-abstraction-layer und qml/js weichen ab" >&2; exit 1; }
done

# 2. The file tree sailfishapp_qml + sailfishapp_i18n would install.
mkdir -p "$SHARE/translations" "$STAGE/usr/share/applications" "$STAGE/usr/share/dbus-1/services"
cp -r "$SRC/qml" "$SHARE/"
for ts in "$SRC"/translations/$NAME-*.ts; do
  "$LRELEASE" -silent "$ts" -qm "$SHARE/translations/$(basename "${ts%.ts}").qm"
done
cp "$SRC/$NAME.desktop" "$STAGE/usr/share/applications/"
cp "$SRC/dbus/harbour.harbour-sailorAI.service" "$STAGE/usr/share/dbus-1/services/"
for d in "$SRC"/icons/*x*; do
  mkdir -p "$STAGE/usr/share/icons/hicolor/$(basename "$d")/apps"
  cp "$d/$NAME.png" "$STAGE/usr/share/icons/hicolor/$(basename "$d")/apps/"
done

# 3. Spec for this staged tree: header, description and %files of the real spec.
VERSION=$(awk '/^Version:/{print $2}' "$SPEC")
RELEASE=$(awk '/^Release:/{print $2}' "$SPEC")
{
  sed -n '/^Name:/,/^%prep/p' "$SPEC" | sed '/^%prep/d;/^Source/d;/^BuildRequires/d;/^%{?qtc_builddir/d'
  echo "AutoReqProv: no"
  echo "%define __os_install_post %{nil}"
  echo "%define debug_package %{nil}"
  echo "%install"
  echo "mkdir -p %{buildroot}"
  echo "cp -a $STAGE/. %{buildroot}/"
  sed -n '/^%files/,$p' "$SPEC"
} > "$WORK/$NAME.spec"

# Sailfish ships an old rpm: gzip payload, no zstd.
rpmbuild -bb "$WORK/$NAME.spec" \
  --define "_topdir $WORK/top" \
  --define "_rpmdir $OUT" \
  --define "_binary_payload w9.gzdio" \
  --define "_build_id_links none" >/dev/null

ls -l "$OUT"/noarch/$NAME-$VERSION-$RELEASE.noarch.rpm
[ "${RUN_TESTS:-0}" = 1 ] || echo "Checks not run: scripts/run-tests.sh (or RUN_TESTS=1 $0)"
