#!/usr/bin/env bash
# deploy_mac.sh — Deploy Lorris on macOS as a distributable DMG
# Usage:
#   ./deploy_mac.sh              # deploy the already-built app
#   ./deploy_mac.sh --build      # build first, then deploy
#
# Prerequisites:
#   - Run ./build_mac.sh first (or pass --build to do it automatically)
#   - Qt6 installed via Homebrew (brew install qt)
#
# Output:
#   bin/release/Lorris.dmg

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_FIRST=0
DMG_NAME="Lorris"

# ── Parse arguments ──────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
    case "$1" in
        --build) BUILD_FIRST=1; shift ;;
        *) echo "Unknown argument: $1"; exit 1 ;;
    esac
done

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
step()  { echo -e "\n${CYAN}${BOLD}==> $*${RESET}"; }
ok()    { echo -e "${GREEN}✓ $*${RESET}"; }
die()   { echo -e "${RED}✗ $*${RESET}" >&2; exit 1; }

# ── Optionally build first ────────────────────────────────────────────────────
if [[ "$BUILD_FIRST" -eq 1 ]]; then
    step "Building Lorris (via build_mac.sh)"
    bash "$SCRIPT_DIR/build_mac.sh"
fi

# ── Verify app bundle exists ──────────────────────────────────────────────────
APP="$SCRIPT_DIR/bin/release/lorris.app"
if [[ ! -d "$APP" ]]; then
    die "App bundle not found at $APP\nRun ./build_mac.sh first, or use ./deploy_mac.sh --build"
fi
ok "App bundle found: $APP"

# ── Locate macdeployqt — must match the Qt version used to build ──────────────
# The app is built with Qt6 (build_mac.sh prefers Qt6). Using a Qt5
# macdeployqt against a Qt6 bundle silently omits the platform plugin
# (libqcocoa.dylib) and QtDBus, causing an abort() at startup.
#
# macdeployqt has no --version flag. We determine its Qt version by running
# the sibling qmake in the same bin/ directory, which does report its version.
# We search Qt6 paths first, then fall back to Qt5.
step "Locating macdeployqt (Qt6 preferred)"

# Helper: given a macdeployqt path, return its Qt major version (5 or 6)
# by running the sibling qmake in the same directory.
qt_major_for_macdeployqt() {
    local mdqt="$1"
    local bindir
    bindir="$(dirname "$mdqt")"
    local qmake="$bindir/qmake"
    [[ -f "$qmake" && -x "$qmake" ]] || return 1
    "$qmake" --version 2>&1 | grep -oE 'Qt version [0-9]+' | grep -oE '[0-9]+$'
}

MACDEPLOYQT=""
MACDEPLOYQT_QT_VERSION=""

# Build candidate list — Qt6 Cellar paths first, then Qt5, then PATH
candidates=()

# Homebrew opt symlinks (Qt6)
candidates+=(
    "/opt/homebrew/opt/qt/bin/macdeployqt"
    "/opt/homebrew/opt/qt6/bin/macdeployqt"
    "/usr/local/opt/qt/bin/macdeployqt"
    "/usr/local/opt/qt6/bin/macdeployqt"
)
# Homebrew Cellar — Qt6 packages (qt, qtbase, qttools all ship macdeployqt)
# Use -maxdepth 4 to reach Cellar/<pkg>/<version>/bin/macdeployqt
while IFS= read -r f; do candidates+=("$f"); done < <(
    find /opt/homebrew/Cellar/qt \
         /opt/homebrew/Cellar/qtbase \
         /opt/homebrew/Cellar/qttools \
         /usr/local/Cellar/qt \
         /usr/local/Cellar/qtbase \
         /usr/local/Cellar/qttools \
         -maxdepth 4 -name macdeployqt -type f 2>/dev/null | sort -rV
)
# Homebrew opt symlinks (Qt5)
candidates+=(
    "/opt/homebrew/opt/qt@5/bin/macdeployqt"
    "/usr/local/opt/qt@5/bin/macdeployqt"
)
# Homebrew Cellar — Qt5
while IFS= read -r f; do candidates+=("$f"); done < <(
    find /opt/homebrew/Cellar/qt@5 /usr/local/Cellar/qt@5 \
         -maxdepth 4 -name macdeployqt -type f 2>/dev/null | sort -rV
)
# Whatever is on PATH last
path_mdqt=$(command -v macdeployqt 2>/dev/null || true)
[[ -n "$path_mdqt" ]] && candidates+=("$path_mdqt")

# First pass: prefer Qt6
for candidate in "${candidates[@]}"; do
    [[ -f "$candidate" && -x "$candidate" ]] || continue
    ver=$(qt_major_for_macdeployqt "$candidate" 2>/dev/null || true)
    if [[ "$ver" == "6" ]]; then
        MACDEPLOYQT="$candidate"
        MACDEPLOYQT_QT_VERSION="6"
        break
    fi
done

# Second pass: fall back to Qt5 if no Qt6 found (warn loudly)
if [[ -z "$MACDEPLOYQT" ]]; then
    for candidate in "${candidates[@]}"; do
        [[ -f "$candidate" && -x "$candidate" ]] || continue
        ver=$(qt_major_for_macdeployqt "$candidate" 2>/dev/null || true)
        if [[ "$ver" == "5" ]]; then
            MACDEPLOYQT="$candidate"
            MACDEPLOYQT_QT_VERSION="5"
            echo -e "${RED}WARNING: Only Qt5 macdeployqt found, but the app was built with Qt6.${RESET}" >&2
            echo -e "${RED}         The bundle will be missing libqcocoa.dylib and will crash on launch.${RESET}" >&2
            echo -e "${RED}         Install Qt6:  brew install qt${RESET}" >&2
            break
        fi
    done
fi

[[ -n "$MACDEPLOYQT" ]] || die "macdeployqt not found.\nInstall Qt6 with:  brew install qt"
ok "Using macdeployqt: $MACDEPLOYQT  (Qt${MACDEPLOYQT_QT_VERSION})"

# ── Run macdeployqt ───────────────────────────────────────────────────────────
step "Running macdeployqt (bundling Qt frameworks)"
"$MACDEPLOYQT" "$APP" -verbose=1
ok "macdeployqt complete"

# ── Verify the platform plugin was bundled ────────────────────────────────────
# If macdeployqt was the wrong Qt version (or failed silently), the platform
# plugin will be absent and the app will abort() at QGuiApplication init with:
#   "This application failed to start because no Qt platform plugin could be
#    initialized."
step "Verifying platform plugin"
PLATFORM_PLUGIN="$APP/Contents/PlugIns/platforms/libqcocoa.dylib"
if [[ ! -f "$PLATFORM_PLUGIN" ]]; then
    die "Platform plugin missing: $PLATFORM_PLUGIN\n\
macdeployqt did not bundle libqcocoa.dylib — this is almost always caused by\n\
using a Qt5 macdeployqt against a Qt6 build (or vice-versa).\n\
Make sure the Qt version of macdeployqt matches the Qt version used to build:\n\
  brew install qt        # installs Qt6\n\
  brew unlink qt@5       # avoid Qt5 taking precedence on PATH"
fi
ok "Platform plugin present: $PLATFORM_PLUGIN"

# ── Re-sign with ad-hoc signature ────────────────────────────────────────────
# macdeployqt modifies the bundle (copies frameworks), which invalidates the
# original signature. macOS 15+ enforces that all frameworks inside the bundle
# share the same Team ID as the main executable.
#
# codesign --deep is unreliable for complex Qt bundles: it can leave individual
# frameworks with stale signatures that don't match the re-signed executable,
# causing a "different Team IDs" dyld error at launch.
#
# The correct approach is "inside-out" signing:
#   1. Sign all plain .dylib files (leaf dependencies with no bundle structure)
#   2. Sign each .framework bundle directory (sorted deepest-path-first so
#      nested frameworks are signed before their parents). Signing the bundle
#      directory — not just the inner binary — is critical: it re-seals the
#      _CodeSignature/CodeResources manifest, replacing the original Homebrew
#      Team ID with our ad-hoc signature. Signing only the inner binary leaves
#      the bundle's resource seal intact with the old Team ID, which dyld
#      rejects at load time with "different Team IDs".
#   3. Sign all plugin .dylib files
#   4. Sign the app bundle itself last
step "Re-signing app bundle (ad-hoc, inside-out: dylibs → frameworks → plugins → app)"

ENTITLEMENTS="$SCRIPT_DIR/entitlements.plist"
CODESIGN_FLAGS=(--force --sign - --options runtime --timestamp=none)

# Step 1: Sign plain .dylib files in Frameworks/ (not inside .framework bundles)
echo "  Signing plain dylibs in Frameworks/..."
while IFS= read -r -d '' f; do
    codesign "${CODESIGN_FLAGS[@]}" "$f"
    echo "    signed: $(basename "$f")"
done < <(find "$APP/Contents/Frameworks" -maxdepth 1 -name "*.dylib" -type f -print0)

# Step 2: Sign each .framework bundle directory, deepest path first
# (so e.g. QtQml.framework is fully signed before QtCore.framework which may
# reference it, and any framework nested inside another is signed first)
echo "  Signing .framework bundles (deepest first)..."
while IFS= read -r fw; do
    codesign "${CODESIGN_FLAGS[@]}" "$fw"
    echo "    signed: $(basename "$fw")"
done < <(find "$APP/Contents/Frameworks" -name "*.framework" -type d | awk '{ print length, $0 }' | sort -rn | cut -d' ' -f2-)

# Step 3: Sign plugin dylibs
echo "  Signing plugin dylibs..."
while IFS= read -r -d '' f; do
    codesign "${CODESIGN_FLAGS[@]}" "$f"
    echo "    signed: $(basename "$f")"
done < <(find "$APP/Contents/PlugIns" -name "*.dylib" -type f -print0)

# Step 4: Sign the app bundle itself (must be last).
# Pass the entitlements file so dyld does not enforce Team ID matching for
# bundled frameworks — required for ad-hoc signed Qt apps on macOS 15+.
echo "  Signing app bundle..."
if [[ -f "$ENTITLEMENTS" ]]; then
    codesign "${CODESIGN_FLAGS[@]}" --entitlements "$ENTITLEMENTS" "$APP"
    echo "    (entitlements: $(basename "$ENTITLEMENTS"))"
else
    codesign "${CODESIGN_FLAGS[@]}" "$APP"
    echo "    WARNING: entitlements.plist not found — app may crash on macOS 15+ when launched from DMG"
fi
ok "App bundle re-signed"

# ── Create DMG ────────────────────────────────────────────────────────────────
step "Creating DMG"
STAGING_DIR=$(mktemp -d)
trap 'rm -rf "$STAGING_DIR"' EXIT   # always clean up staging dir

cp -R "$APP" "$STAGING_DIR/"
ln -sf /Applications "$STAGING_DIR/Applications"

DMG_PATH="$SCRIPT_DIR/bin/release/${DMG_NAME}.dmg"
# Remove any existing DMG so hdiutil doesn't prompt
rm -f "$DMG_PATH"

hdiutil create \
    -volname "$DMG_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

ok "DMG created: $DMG_PATH ($(du -sh "$DMG_PATH" | cut -f1))"

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}Deployment complete!${RESET}"
echo -e "  DMG: ${BOLD}$DMG_PATH${RESET}"
echo ""
echo "  To open:    open \"$DMG_PATH\""
echo "  To install: drag lorris.app to Applications inside the DMG"
