#!/usr/bin/env bash
# build.sh — Build Lorris on macOS
# Usage:
#   ./build.sh              # incremental build
#   ./build.sh --clean      # clean everything and rebuild from scratch
#   ./build.sh -j 8         # use 8 parallel jobs (default: number of CPUs)
#
# See BUILDING.md for details on the changes required to build this project.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JOBS=$(sysctl -n hw.logicalcpu 2>/dev/null || echo 4)
CLEAN=0

# ── Parse arguments ──────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
    case "$1" in
        --clean) CLEAN=1; shift ;;
        -j) JOBS="$2"; shift 2 ;;
        -j*) JOBS="${1#-j}"; shift ;;
        *) echo "Unknown argument: $1"; exit 1 ;;
    esac
done

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
step()  { echo -e "\n${CYAN}${BOLD}==> $*${RESET}"; }
ok()    { echo -e "${GREEN}✓ $*${RESET}"; }
die()   { echo -e "${RED}✗ $*${RESET}" >&2; exit 1; }

# ── Locate qmake (Qt6 preferred, Qt5 fallback) ───────────────────────────────
QMAKE=""
# Build a list of candidates: Qt6 first, then Qt5, then PATH
candidates=(
    "/opt/homebrew/opt/qt/bin/qmake"
    "/opt/homebrew/opt/qt6/bin/qmake"
    "/usr/local/opt/qt/bin/qmake"
    "/usr/local/opt/qt6/bin/qmake"
    "/opt/homebrew/opt/qt@5/bin/qmake"
    "/usr/local/opt/qt@5/bin/qmake"
)
# Also search Homebrew Cellar directly (handles broken opt symlinks) — Qt6 first
while IFS= read -r f; do candidates+=("$f"); done < <(
    find /opt/homebrew/Cellar/qt /opt/homebrew/Cellar/qtbase /usr/local/Cellar/qt /usr/local/Cellar/qtbase \
         -maxdepth 3 -name qmake -type f 2>/dev/null | sort -rV
)
while IFS= read -r f; do candidates+=("$f"); done < <(
    find /opt/homebrew/Cellar/qt@5 /usr/local/Cellar/qt@5 \
         -maxdepth 3 -name qmake -type f 2>/dev/null | sort -rV
)
# Finally fall back to whatever is on PATH
path_qmake=$(command -v qmake 2>/dev/null || true)
[[ -n "$path_qmake" ]] && candidates+=("$path_qmake")

# First pass: prefer Qt6
for candidate in "${candidates[@]}"; do
    [[ -f "$candidate" && -x "$candidate" ]] || continue
    version=$("$candidate" --version 2>&1 | grep -oE 'Qt version [0-9]+' | grep -oE '[0-9]+$' || true)
    if [[ "$version" == "6" ]]; then
        QMAKE="$candidate"
        QT_VERSION="$version"
        break
    fi
done
# Second pass: fall back to Qt5 if no Qt6 found
if [[ -z "$QMAKE" ]]; then
    for candidate in "${candidates[@]}"; do
        [[ -f "$candidate" && -x "$candidate" ]] || continue
        version=$("$candidate" --version 2>&1 | grep -oE 'Qt version [0-9]+' | grep -oE '[0-9]+$' || true)
        if [[ "$version" == "5" ]]; then
            QMAKE="$candidate"
            QT_VERSION="$version"
            break
        fi
    done
fi

if [[ -z "$QMAKE" ]]; then
    die "Qt6 or Qt5 qmake not found.\nInstall Qt6 with:  brew install qt\nThen re-run this script."
fi
ok "Using qmake: $QMAKE  ($("$QMAKE" --version | head -1))"

# ── Clean ─────────────────────────────────────────────────────────────────────
if [[ "$CLEAN" -eq 1 ]]; then
    step "Cleaning build artifacts"
    rm -rf \
        "$SCRIPT_DIR/dep/qwt/obj" \
        "$SCRIPT_DIR/dep/qwt/moc" \
        "$SCRIPT_DIR/dep/qwt/lib" \
        "$SCRIPT_DIR/dep/lib/libqwt_lorris.a" \
        "$SCRIPT_DIR/dep/qscintilla2/lib" \
        "$SCRIPT_DIR/dep/qextserialport/lib" \
        "$SCRIPT_DIR/bin" \
        "$SCRIPT_DIR/moc" \
        "$SCRIPT_DIR/obj" \
        "$SCRIPT_DIR/qrc" \
        "$SCRIPT_DIR/ui"
    # Remove generated Makefiles so qmake re-runs
    find "$SCRIPT_DIR/dep/qwt" "$SCRIPT_DIR/dep/qscintilla2" "$SCRIPT_DIR/src" \
        -maxdepth 2 -name 'Makefile' -delete 2>/dev/null || true
    ok "Clean done"
fi

# ── Ensure config.pri exists ─────────────────────────────────────────────────
CONFIG_PRI="$SCRIPT_DIR/config.pri"
if [[ ! -f "$CONFIG_PRI" ]]; then
    step "Creating default config.pri"
    cat > "$CONFIG_PRI" <<'EOF'
# config.pri — local build configuration (not tracked in git)
# Uncomment the following line to enable Python scripting support
# (requires Python 2.7 development libraries)
# !win32|CONFIG(release, debug|release): CONFIG += python

python {
    win32:PYTHON_VERSION=27
    unix:PYTHON_VERSION=2.7
}

win32 {
    CONFIG += qsci_editor
}

unix {
    # Use the bundled Qwt (system Qwt 6.3+ has an incompatible API)
    # CONFIG += system_qwt

    CONFIG += qsci_editor
}

CONFIG += joystick
CONFIG += opengl
EOF
    ok "Created config.pri"
else
    ok "config.pri already exists — skipping"
fi

# ── Build bundled Qwt ─────────────────────────────────────────────────────────
QWT_LIB="$SCRIPT_DIR/dep/qwt/lib/libqwt_lorris.a"
step "Building bundled Qwt"
if [[ "$CLEAN" -eq 0 && -f "$QWT_LIB" ]]; then
    ok "libqwt_lorris.a already built — skipping (use --clean to rebuild)"
else
    cd "$SCRIPT_DIR/dep/qwt"
    "$QMAKE" -o Makefile qwt.pro
    make -j"$JOBS"
    cd "$SCRIPT_DIR"
    # The Qwt Makefile puts the lib one level up from dep/qwt → dep/lib/
    # but the qwt.pro may output to dep/qwt/lib/ — accept either location
    ALT_QWT_LIB="$SCRIPT_DIR/dep/lib/libqwt_lorris.a"
    if [[ -f "$ALT_QWT_LIB" && ! -f "$QWT_LIB" ]]; then
        QWT_LIB="$ALT_QWT_LIB"
    fi
    [[ -f "$QWT_LIB" ]] || die "Qwt build failed — library not found in dep/qwt/lib/ or dep/lib/"
    ok "Qwt built: $QWT_LIB"
fi

# ── Build bundled QScintilla2 ─────────────────────────────────────────────────
QSCI_LIB="$SCRIPT_DIR/dep/qscintilla2/lib/libqscintilla2_lorris.a"
step "Building bundled QScintilla2"
if [[ "$CLEAN" -eq 0 && -f "$QSCI_LIB" ]]; then
    ok "libqscintilla2_lorris.a already built — skipping (use --clean to rebuild)"
else
    cd "$SCRIPT_DIR/dep/qscintilla2"
    "$QMAKE" -o Makefile qscintilla2.pro
    make -j"$JOBS"
    cd "$SCRIPT_DIR"
    [[ -f "$QSCI_LIB" ]] || die "QScintilla2 build failed — $QSCI_LIB not found"
    ok "QScintilla2 built: $QSCI_LIB"
fi

# ── Build main project ────────────────────────────────────────────────────────
step "Building Lorris"
cd "$SCRIPT_DIR/src"
"$QMAKE" -o Makefile src.pro CONFIG+=release
make -j"$JOBS"
cd "$SCRIPT_DIR"

APP="$SCRIPT_DIR/bin/release/lorris.app"
[[ -d "$APP" ]] || die "Build failed — $APP not found"

echo ""
ok "Build successful!"
echo -e "  App bundle: ${BOLD}$APP${RESET}"
echo ""
echo "  To run:  open \"$APP\""
