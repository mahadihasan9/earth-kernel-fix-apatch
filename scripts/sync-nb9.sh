#!/usr/bin/env bash
# Copy the clean-room driver sources from the sibling nb9-hook repository into
# the kernel tree so CONFIG_NB9_DRIVER can build them as built-in code.
#
# The copied src/ directory is git-ignored; the Kbuild wiring in
# drivers/nb9/{Kconfig,Makefile} is tracked, so a normal build (symbol N)
# never descends into it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${NB9_SRC:-$ROOT/../nb9-hook/src}"
DST="$ROOT/android_kernel_xiaomi_earth/drivers/nb9/src"

[[ -d "$SRC" ]] || {
	echo "[sync-nb9] missing $SRC (keep nb9-hook next to this repository)" >&2
	exit 1
}

mkdir -p "$DST"
rm -f "$DST"/*.c "$DST"/*.h "$DST"/*.S
for f in "$SRC"/*.c "$SRC"/*.h "$SRC"/*.S; do
	[[ -f "$f" ]] || continue
	cp -f "$f" "$DST/"
done

echo "[sync-nb9] copied $(ls "$DST" | wc -l) files to ${DST#$ROOT/}"
