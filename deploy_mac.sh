#!/usr/bin/env bash
# deploy.sh — Deploy Lorris on macOS as a distributable DMG
# Usage:
#   ./deploy.sh              # deploy the already-built app
#   ./deploy.sh --build      # build first, then deploy
#
# Prerequisites:
#   - Run ./build.sh first (or pass --build to do it automatically)
#   - Qt5 installed via Homebrew (brew install qt@5)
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
    step "Building Lorris (via build.sh)"
    bash "$SCRIPT_DIR/build.sh"
fi

# ── Verify app bundle exists ──────────────────────────────────────────────────
APP="$SCRIPT_DIR/bin/release/lorris.app"
if [[ ! -d "$APP" ]]; then
    die "App bundle not found at $APP\nRun ./build.sh first, or use ./deploy.sh --build"
fi
ok "App bundle found: $APP"

# ── Locate macdeployqt (Qt5) ──────────────────────────────────────────────────
step "Locating macdeployqt"
MACDEPLOYQT=""
candidates=(
    "/opt/homebrew/opt/qt@5/bin/macdeployqt"
    "/usr/local/opt/qt@5/bin/macdeployqt"
)
while IFS= read -r f; do candidates+=("$f"); done < <(
    find /opt/homebrew/Cellar/qt@5 /usr/local/Cellar/qt@5 \
         -maxdepth 3 -name macdeployqt -type f 2>/dev/null | sort -rV
)
path_mdqt=$(command -v macdeployqt 2>/dev/null || true)
[[ -n "$path_mdqt" ]] && candidates+=("$path_mdqt")

for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate" && -x "$candidate" ]]; then
        MACDEPLOYQT="$candidate"
        break
    fi
done

[[ -n "$MACDEPLOYQT" ]] || die "macdeployqt not found.\nInstall Qt5 with:  brew install qt@5"
ok "Using macdeployqt: $MACDEPLOYQT"

# ── Run macdeployqt ───────────────────────────────────────────────────────────
step "Running macdeployqt (bundling Qt frameworks)"
"$MACDEPLOYQT" "$APP" -verbose=1
ok "macdeployqt complete"

# ── Re-sign with ad-hoc signature ────────────────────────────────────────────
# macdeployqt modifies the bundle (copies frameworks), which invalidates the
# original signature. macOS 15+ will kill the app with SIGKILL (Code Signature
# Invalid) unless we re-sign after deployment.
step "Re-signing app bundle (ad-hoc)"
codesign --deep --force --sign - "$APP"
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

# ── Done ────────────────────────────────────────────────────────────���─────────
echo ""
echo -e "${GREEN}${BOLD}Deployment complete!${RESET}"
echo -e "  DMG: ${BOLD}$DMG_PATH${RESET}"
echo ""
echo "  To open:    open \"$DMG_PATH\""
echo "  To install: drag lorris.app to Applications inside the DMG"
