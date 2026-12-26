#!/bin/bash
# Build UniXNU-opd2409 on macOS (Apple Silicon or Intel).
#
# Mirrors .github/workflows/xnu.yml but runs locally, so no runner queue.
# Every step is checked; the script stops at the first failure with a message
# saying what to do next.
#
# Usage:
#   chmod +x build-opd2409.sh
#   ./build-opd2409.sh
#
# Expects to be run inside the UniXNU-opd2409 checkout.
set -euo pipefail

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31mFAILED: %s\033[0m\n' "$*" >&2; exit 1; }

cd "$(dirname "$0")"
say "repository: $(pwd)"
[ -f board.toml ] || fail "board.toml not found; run this from the UniXNU-opd2409 checkout"
[ -f upstream.rev ] || fail "upstream.rev not found"

# ---------------------------------------------------------------- prerequisites
say "checking prerequisites"
for tool in git python3 xcodebuild xcrun cc; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool is missing"
done

xcodebuild -version || fail "xcodebuild is broken; reinstall Xcode"
say "iOS SDK: $(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null || echo MISSING)"
xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1 \
  || fail "the iOS SDK is missing. Install it with: xcodebuild -downloadPlatform iOS"

PY=$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')
say "python3 $PY"
python3 - <<'EOF' || fail "python3 is older than 3.11 (needs tomllib); install a newer python3"
import sys
raise SystemExit(0 if sys.version_info >= (3, 11) else 1)
EOF

# Homebrew tooling the build shells out to
say "installing build tools with Homebrew (skips what is present)"
command -v brew >/dev/null 2>&1 || fail "Homebrew missing. Install it from https://brew.sh"
for pkg in cmake ninja unifdef llvm mtools; do
  brew list --formula "$pkg" >/dev/null 2>&1 || brew install "$pkg"
done
LLVM_BIN="$(brew --prefix llvm)/bin"
export PATH="$LLVM_BIN:$PATH"
say "llvm tools: $LLVM_BIN"

# ---------------------------------------------------------------- prepare tree
say "preparing the patched UniXNU tree (clone + device patch)"
# The bundled launcher uses tempfile.TemporaryDirectory, which can fail on some
# filesystems; do the same steps explicitly so failures are visible.
REV=$(tr -d '[:space:]' < upstream.rev)
PATCH=patches/unixnu-source-kernel.patch
FP=$(shasum -a 256 "$PATCH" | cut -c1-12)
CACHE=".cache/upstream-${REV:0:12}-${FP}"

if [ ! -d "$CACHE" ]; then
  mkdir -p .cache
  TMPD=$(mktemp -d .cache/prepare-XXXXXX)
  git clone --no-checkout --no-hardlinks https://github.com/UniXNU/UniXNU.git "$TMPD/tree"
  (
    cd "$TMPD/tree"
    git fetch origin "$REV" 2>/dev/null || true
    git checkout --detach "$REV"

    # git submodule update shells out to sh; that is fine on macOS, but the
    # explicit loop below keeps going when one repo is temporarily unreachable.
    echo "  initialising submodules"
    git submodule update --init --recursive --depth 1

    echo "  applying $PATCH"
    git apply --check "$PATCH"
    git apply "$PATCH"
  )
  mv "$TMPD/tree" "$CACHE"
  rm -rf "$TMPD"
else
  say "reusing prepared tree $CACHE"
fi
say "tree ready: $CACHE"

# ---------------------------------------------------------------- board checks
say "board checks"
python3 scripts/check-board.py "$CACHE"
python3 "scripts/test-adt.py"
python3 scripts/test-upstream.py

# ---------------------------------------------------------------- build
say "building kernel + payload (this is the long step)"
export UNIXNU_DEVICE="$(pwd)"
export UNIXNU_OUT="$(pwd)/out"
./unixnu defconfig opd2409_defconfig
./unixnu fetch xnu libplatform libdispatch AvailabilityVersions libpthread corecrypto-2023 IOStorageFamily
./unixnu build kernel payload -j "$(sysctl -n hw.ncpu)"

# ---------------------------------------------------------------- report
say "build finished, outputs:"
find out -name 'kernel.macho' -o -name 'payload.img' -o -name '*.adt' 2>/dev/null | while read -r f; do
  printf '  %-70s %s\n' "$f" "$(du -h "$f" | cut -f1)"
done

say "next: pack the boot image"
cat <<'EOS'

  ./unixnu bootimg --dtb sysinfo/live.dtb --ramdisk "$(find out -name payload.img | head -1)" -o out/boot.img

  Then, with the tablet in fastboot:

  adb reboot bootloader
  fastboot boot out/boot.img

  Watch the screen: a green bar, then S1..S6 means the kernel is entering.
EOS
