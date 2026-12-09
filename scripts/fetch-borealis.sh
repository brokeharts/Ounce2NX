#!/usr/bin/env bash
# Clones borealis (xfangfang's fork, Apache 2.0), the settings app's UI
# library, to external/borealis at a fixed commit. bootstrap.sh runs it.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
URL=https://github.com/xfangfang/borealis
COMMIT=a130966b0f8069f38397ccde5c14b0e9d64ae63e
DIR="$ROOT/external/borealis"
if [ ! -d "$DIR/.git" ]; then
    mkdir -p "$ROOT/external"
    git clone --quiet "$URL" "$DIR"
fi
if [ "$(git -C "$DIR" rev-parse HEAD 2>/dev/null)" != "$COMMIT" ]; then
    git -C "$DIR" fetch --quiet origin "$COMMIT" 2>/dev/null || git -C "$DIR" fetch --quiet origin
    git -C "$DIR" checkout --quiet --force "$COMMIT"
fi
# Ounce2NX's change to borealis (third_party/borealis/o2n-borealis.patch):
# on macOS it leaves the working directory alone outside a ".app" bundle.
# Applied once; a checkout of another commit above starts from a clean tree.
PATCH="$ROOT/third_party/borealis/o2n-borealis.patch"
if ! git -C "$DIR" apply --reverse --check "$PATCH" 2>/dev/null; then
    git -C "$DIR" apply "$PATCH"
fi
# Off Linux the desktop app builds borealis's own SDL (src/gui/CMakeLists.txt,
# O2N_GUI_SYSTEM_SDL2), a submodule at the commit borealis pins.
if [ "$(uname -s)" != Linux ] && [ ! -f "$DIR/library/lib/extern/SDL/CMakeLists.txt" ]; then
    git -C "$DIR" submodule update --quiet --init --depth 1 library/lib/extern/SDL
fi
echo "  borealis:  $(git -C "$DIR" rev-parse --short HEAD) (external/borealis)"
