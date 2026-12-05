#!/usr/bin/env bash
# Build the *optional* Droidspaces-enabled kernel variant.
#
# Same sources, same toolchain, same APatch requirements as the normal build.
# The only difference is the extra config fragment configs/droidspaces.fragment,
# which enables the namespaces, cgroup controllers, overlayfs, devtmpfs,
# veth/bridge and netfilter NAT that Droidspaces (Droidspaces-OSS) needs to run
# containers natively on the device (no proot, no chroot).
#
# Everything is kept apart from the normal build:
#
#   out-droidspaces/                                     variant build tree
#   output/droidspaces/03-droidspaces-boot.img           variant boot image
#   output/droidspaces/03-droidspaces-boot.zip           sideload zip (full image)
#   output/anykernel3/03-droidspaces-anykernel3-<stamp>.zip   kernel-only (optional)
#   output/SHA256SUMS.txt                                regenerated for all files
#
# so out/, output/apatch/02-apatch-boot.img and the other normal files are never
# modified.  Removing out-droidspaces/ only discards the variant's build cache;
# it does not touch the main build.
#
# Usage:
#   scripts/build-droidspaces-variant.sh                    configure + build + package
#   SKIP_BUILD=1 scripts/build-droidspaces-variant.sh       repack/zip an existing build
#   TEMPLATE=/path/to/stock.img scripts/build-droidspaces-variant.sh
#   TARGET=Image.gz scripts/build-droidspaces-variant.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$ROOT/out-droidspaces"
TARGET="${TARGET:-Image.gz}"
TEMPLATE="${TEMPLATE:-$ROOT/output/main/01-stock-boot.img}"
IMG="$OUT_DIR/arch/arm64/boot/${TARGET}"

log() { printf '\n\033[1;32m[droidspaces]\033[0m %s\n' "$*"; }
die() { echo "[droidspaces] $*" >&2; exit 1; }

command -v zip >/dev/null || die "zip is required (install it with your package manager)"
[[ -d "$ROOT/android_kernel_xiaomi_earth" ]] || die "kernel source tree is missing"

# ---------------------------------------------------------------------------
# 1. build (inside the same Docker image as the normal kernel)
# ---------------------------------------------------------------------------
if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
	log "configure: earth_defconfig + apatch.fragment + droidspaces.fragment"
	OUT="$(basename "$OUT_DIR")" "$ROOT/build.sh" defconfig \
		configs/apatch.fragment configs/droidspaces.fragment

	log "build: $TARGET (tree: $(basename "$OUT_DIR"))"
	OUT="$(basename "$OUT_DIR")" "$ROOT/build.sh" build "$TARGET"
else
	log "SKIP_BUILD=1: reusing $IMG"
fi

[[ -f "$IMG" ]] || die "missing $IMG (run without SKIP_BUILD=1)"
[[ -f "$OUT_DIR/.config" ]] || die "missing $OUT_DIR/.config"

# ---------------------------------------------------------------------------
# 2. the Droidspaces options must really be on, and APatch must still work
# ---------------------------------------------------------------------------
log "checking the merged config"
missing=0
while read -r sym; do
	if ! grep -qx "CONFIG_${sym}=y" "$OUT_DIR/.config"; then
		echo "  MISSING: CONFIG_${sym}=y" >&2
		missing=$((missing + 1))
	fi
done < <(grep -oP '^CONFIG_\K[A-Z0-9_]+(?==y)' "$ROOT/configs/droidspaces.fragment")

for sym in KALLSYMS KALLSYMS_ALL DEBUG_KERNEL; do
	grep -qx "CONFIG_${sym}=y" "$OUT_DIR/.config" \
		|| { echo "  MISSING: CONFIG_${sym}=y" >&2; missing=$((missing + 1)); }
done
if grep -qx 'CONFIG_RANDOMIZE_BASE=y' "$OUT_DIR/.config"; then
	echo "  CONFIG_RANDOMIZE_BASE=y: the image would be PIE and kptools could not patch it" >&2
	missing=$((missing + 1))
fi
(( missing == 0 )) || die "config check failed ($missing problem(s)); see configs/droidspaces.fragment"
log "config OK: Droidspaces options on, APatch patchability intact"

# ---------------------------------------------------------------------------
# 3. boot image + zips
# ---------------------------------------------------------------------------
KREL="$(cat "$OUT_DIR/include/config/kernel.release" 2>/dev/null || echo unknown)"
mkdir -p "$ROOT/output/droidspaces"

BOOT="$ROOT/output/droidspaces/03-droidspaces-boot.img"
if [[ -f "$TEMPLATE" ]]; then
	log "repack $BOOT from $(basename "$TEMPLATE")"
	python3 "$ROOT/scripts/repack-boot.py" \
		--template "$TEMPLATE" \
		--kernel "$IMG" \
		--output "$BOOT"
else
	cat >&2 <<EOF

[droidspaces] stock boot image not found: $TEMPLATE
  output/droidspaces/03-droidspaces-boot.img and .zip are skipped.
  Extract boot.img from the LineageOS package (payload-dumper-go) or dump
  boot_a from the device, then rerun with:
    TEMPLATE=/path/to/stock-boot.img scripts/build-droidspaces-variant.sh

EOF
	BOOT=""
fi

# AnyKernel3 (kernel only) goes to output/anykernel3/ so it never mixes with
# the simple image + zip set in output/.
log "pack AnyKernel3 zip"
OUT="$OUT_DIR" PREFIX=03-droidspaces bash "$ROOT/scripts/make-zip.sh"

if [[ -n "$BOOT" ]]; then
	log "pack full-image sideload zip"
	bash "$ROOT/scripts/make-bootimg-zip.sh" \
		"$BOOT" \
		"$ROOT/output/droidspaces/03-droidspaces-boot.zip"
fi

# ---------------------------------------------------------------------------
# 4. summary
# ---------------------------------------------------------------------------
log "done"
{
	echo
	echo "kernel release : $KREL"
	echo "build tree     : out-droidspaces/"
	[[ -n "$BOOT" ]] && echo "boot image     : ${BOOT#$ROOT/}  (patch this with APatch)"
	[[ -n "$BOOT" ]] && echo "sideload zip   : output/droidspaces/03-droidspaces-boot.zip"
	echo "kernel-only zip: output/anykernel3/ (optional, non-APatch)"
	echo
	echo "APatch order: patch output/droidspaces/03-droidspaces-boot.img in APatch, then flash"
	echo "the patched image (fastboot) or put it into"
	echo "output/droidspaces/03-droidspaces-boot.zip as boot.img."
	echo "Do not flash the AnyKernel3 zip after patching with APatch."
	echo
} >&2

bash "$ROOT/scripts/checksums.sh"
