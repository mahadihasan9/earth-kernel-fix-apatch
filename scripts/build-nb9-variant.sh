#!/usr/bin/env bash
# Build the two dedicated boot images that carry the clean-room NB9/QX drivers
# *inside* the kernel:
#
#   output/apatch/04-apatch-nb9-boot.img          standard APatch + drivers
#   output/droidspaces/05-droidspaces-nb9-boot.img Droidspaces + drivers
#
# The drivers are also available as unloadable .ko packages from the sibling
# nb9-hook repository.  Use these images only when init_module is blocked by
# SELinux, when the driver must exist before the first app starts, or as the
# flashable fallback when the module route does not work.
#
# Unlike a normal build, the two variant trees are kept next to the originals:
#
#   out-nb9/                 standard APatch + drivers
#   out-droidspaces-nb9/     Droidspaces + drivers
#
# out/ and out-droidspaces/ are copied once and then only reconfigured, so the
# normal 02/03 images are never touched and the build stays incremental.
#
# Usage:
#   scripts/build-nb9-variant.sh                  build both images + zips
#   SKIP_BUILD=1 scripts/build-nb9-variant.sh     repack existing images
#   ONLY=04 scripts/build-nb9-variant.sh          only the standard variant
#   ONLY=05 scripts/build-nb9-variant.sh          only the droidspaces variant
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${TARGET:-Image.gz}"
STOCK="${STOCK:-$ROOT/output/main/01-stock-boot.img}"
ONLY="${ONLY:-both}"

log() { printf '\n\033[1;32m[nb9]\033[0m %s\n' "$*"; }
die() { echo "[nb9] $*" >&2; exit 1; }

command -v zip >/dev/null || die "zip is required"
[[ -d "$ROOT/android_kernel_xiaomi_earth" ]] || die "kernel source tree is missing"

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
check_config() {
	local cfg="$1" missing=0

	while read -r sym; do
		if ! grep -qx "CONFIG_${sym}=y" "$cfg"; then
			echo "  MISSING: CONFIG_${sym}=y" >&2
			missing=$((missing + 1))
		fi
	done < <(grep -oP '^CONFIG_\K[A-Z0-9_]+(?==y)' "$ROOT/configs/nb9.fragment")

	for sym in KALLSYMS KALLSYMS_ALL DEBUG_KERNEL KPROBES; do
		grep -qx "CONFIG_${sym}=y" "$cfg" \
			|| { echo "  MISSING: CONFIG_${sym}=y" >&2; missing=$((missing + 1)); }
	done
	# A PIE link (RANDOMIZE_BASE on arm64) zero-fills the kallsyms address
	# table, so kptools cannot patch the image.
	if grep -qx 'CONFIG_RANDOMIZE_BASE=y' "$cfg"; then
		echo "  CONFIG_RANDOMIZE_BASE=y: image would be PIE, kptools could not patch it" >&2
		missing=$((missing + 1))
	fi
	(( missing == 0 ))
}

build_variant() {
	local src="$1"       # out / out-droidspaces
	local tree="$2"       # out-nb9 / out-droidspaces-nb9
	local extra="$3"      # extra config fragment(s), space separated
	local prefix="$4"     # 04-apatch-nb9 / 05-droidspaces-nb9
	local destdir="$5"    # output/apatch / output/droidspaces
	local img="$ROOT/output/.nb9-tmp/${prefix}-${TARGET}"
	local boot="$ROOT/$destdir/${prefix}-boot.img"
	local bzip="$ROOT/$destdir/${prefix}-boot.zip"

	[[ -d "$ROOT/$src" ]] || die "missing $ROOT/$src (build the normal variant first)"
	mkdir -p "$ROOT/output/.nb9-tmp" "$ROOT/$destdir"

	if [[ "${SKIP_BUILD:-0}" == "1" ]]; then
		log "SKIP_BUILD=1: reusing $img"
		[[ -f "$img" ]] || die "missing $img"
	else
		if [[ ! -f "$ROOT/$tree/.config" ]]; then
			log "seeding $tree from $src (incremental object cache)"
			rm -rf "$ROOT/$tree"
			cp -a "$ROOT/$src" "$ROOT/$tree"
		fi

		log "configure $tree: ${extra:+$extra + }nb9.fragment"
		# shellcheck disable=SC2086
		OUT="$tree" "$ROOT/build.sh" defconfig \
			configs/apatch.fragment $extra configs/nb9.fragment

		grep -qx 'CONFIG_NB9_DRIVER=y' "$ROOT/$tree/.config" \
			|| die "CONFIG_NB9_DRIVER was not merged into $tree/.config"

		log "checking the merged config"
		check_config "$ROOT/$tree/.config" \
			|| die "config check failed; APatch prerequisites are not intact"

		log "build $TARGET (tree: $tree)"
		OUT="$tree" "$ROOT/build.sh" build "$TARGET"
		cp -f "$ROOT/$tree/arch/arm64/boot/${TARGET}" "$img"
	fi

	[[ -f "$img" ]] || die "missing $img"

	if [[ -f "$STOCK" ]]; then
		log "repack $boot"
		python3 "$ROOT/scripts/repack-boot.py" \
			--template "$STOCK" --kernel "$img" --output "$boot"

		log "full-image sideload zip"
		bash "$ROOT/scripts/make-bootimg-zip.sh" "$boot" "$bzip"
	else
		echo "[nb9] stock boot image not found: $STOCK" >&2
		echo "[nb9] skipping ${boot#$ROOT/} and its sideload zip" >&2
	fi

	log "AnyKernel3 zip (kernel only)"
	OUT="$tree" PREFIX="$prefix" bash "$ROOT/scripts/make-zip.sh"
}

# ---------------------------------------------------------------------------
# variants
# ---------------------------------------------------------------------------
bash "$ROOT/scripts/sync-nb9.sh" || die "cannot copy driver sources"

case "$ONLY" in
	04)
		build_variant out out-nb9 "" 04-apatch-nb9 output/apatch
		;;
	05)
		build_variant out-droidspaces out-droidspaces-nb9 \
			configs/droidspaces.fragment 05-droidspaces-nb9 output/droidspaces
		;;
	both)
		build_variant out out-nb9 "" 04-apatch-nb9 output/apatch
		build_variant out-droidspaces out-droidspaces-nb9 \
			configs/droidspaces.fragment 05-droidspaces-nb9 output/droidspaces
		;;
	*)
		die "ONLY must be 04, 05 or both"
		;;
esac

log "done"
for f in "$ROOT"/output/apatch/*04-apatch-nb9* \
         "$ROOT"/output/droidspaces/*05-droidspaces-nb9*; do
	[[ -f "$f" ]] && ls -lh "$f"
done

bash "$ROOT/scripts/checksums.sh"
