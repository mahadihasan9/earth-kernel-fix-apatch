# earth-kernel-abuild

APatch-ready Linux 4.19 kernel build toolkit for the Xiaomi **earth**
(Redmi 12C / POCO C55, MediaTek MT6768), running LineageOS 24.0.

It builds the vendor kernel in a throw-away Docker container, verifies that
**APatch / KernelPatch** can patch the result, and repacks a stock-format
`boot.img` that keeps the original ramdisk, DTB and AVB tail. Flashable
packages are produced for `adb sideload` as well as for fastboot.

Prebuilt `boot.img` and zips are produced under [`output/`](output/) by the
build (they are not committed: a 64 MiB image per variant does not belong in
git). `./build.sh image` + `./build.sh defconfig` + `./build.sh build Image.gz`
recreate them, or press **Run workflow** in Actions and download the artifact;
pushing a `v*` tag makes the workflow attach them to a GitHub release for you.
An optional second image adds
[Droidspaces](https://github.com/ravindu644/Droidspaces-OSS) container support.

> **RT/NB9 (`ioctl 601..630`) or QX (`0x800..0x812`) driver for this kernel?**
> Prebuilt `.ko` files, one-file installers and APatch module zips live in the
> sibling [nb9-hook repository's `download/` folder](https://github.com/mahadihasan9/nb9-hook/tree/main/download)
> — the raw files there are directly downloadable, no release needed. Start
> with `install-rt.sh` or `install-qx.sh`. The `04`/`05` images below are the
> same drivers compiled into the kernel.

---

## Device / ROM

| | |
|---|---|
| Device | Xiaomi `earth` — Redmi 12C, POCO C55 (alias `aether`) |
| SoC | MediaTek MT6768 (Helio G85), arm64 |
| Kernel | Linux 4.19.325-cip136-st20 (`android_kernel_xiaomi_earth`, branch `lineage-24.0`) |
| ROM | LineageOS 24.0 |
| Boot layout | Android boot header v2, 2048-byte pages, separate DTB field, 64 MiB `boot` partition |
| Slots | A/B, **recovery-as-boot** (no separate recovery partition) |

---

## Download and install (no build required)

`output/` has **three folders, two files in each** — one image and one zip with
the same base name, so nothing is mixed:

| Folder | Image | Zip |
|---|---|---|
| `main/` | `01-stock-boot.img` — untouched LineageOS image (rollback + repack template) | `01-stock-boot.zip` — sideload zip that restores it |
| `apatch/` | `02-apatch-boot.img` — our kernel, stock layout (**this is what APatch patches**) | `02-apatch-boot.zip` — sideload zip that writes it |
| `droidspaces/` | `03-droidspaces-boot.img` — Droidspaces-enabled kernel (also APatch-patchable) | `03-droidspaces-boot.zip` — sideload zip that writes it |

The optional **04/05** images are the same two kernels with the clean-room
NB9/QX drivers **compiled into the kernel** (see “Built-in driver images”):

| Folder | Image | Zip |
|---|---|---|
| `apatch/` | `04-apatch-nb9-boot.img` — APatch kernel + RT/NB9 + QX built in | `04-apatch-nb9-boot.zip` |
| `droidspaces/` | `05-droidspaces-nb9-boot.img` — Droidspaces kernel + RT/NB9 + QX built in | `05-droidspaces-nb9-boot.zip` |

```
output/
├── main/        01-stock-boot.img   01-stock-boot.zip
├── apatch/      02-apatch-boot.img  02-apatch-boot.zip
│                04-apatch-nb9-boot.img  04-apatch-nb9-boot.zip
├── droidspaces/ 03-droidspaces-boot.img  03-droidspaces-boot.zip
│                05-droidspaces-nb9-boot.img  05-droidspaces-nb9-boot.zip
├── anykernel3/  optional kernel-only zips
└── SHA256SUMS.txt
```

`SHA256SUMS.txt` has the checksums. Every line starts with the full path, so it
is always clear which hash belongs to which file:

```
8d50dd35...  main/01-stock-boot.img
45a66d73...  apatch/02-apatch-boot.img
c20a375a...  droidspaces/03-droidspaces-boot.img
```

Verify with:

```sh
cd output && sha256sum -c SHA256SUMS.txt
```

A file ending in `-PATCHED.img` is **your own APatch output**, not something the
build produces: `apatch/02-apatch-boot-PATCHED.img` /
`droidspaces/03-droidspaces-boot-PATCHED.img` are created when you patch the
matching image in the APatch app.

> The zip packages contain the **unpatched** image as `boot.img`. For a rooted
> phone, patch the `.img` in APatch first, then put the patched file back into
> the zip (same name `boot.img`) or flash it with fastboot.

`output/anykernel3/` holds an optional **kernel-only** AnyKernel3 package
(`02-apatch-...`, `03-droidspaces-...`). It is only for a non-APatch setup: it
replaces just the kernel, so flashing it after APatch would erase the patch.

### Built-in driver images (04/05) — the flashable fallback

The clean-room **NB9/RT** (`ioctl 601..630`) and **QX** (`ioctl 0x800..0x812`)
drivers also ship as unloadable packages in the sibling `nb9-hook` repository:
download `install-rt.sh` / `install-qx.sh`, the `.ko` files or the APatch module
zips from
[nb9-hook/download](https://github.com/mahadihasan9/nb9-hook/tree/main/download)
(raw links work, no release needed). Loading them needs `init_module`, which
Android SELinux may deny even for root. The 04/05 images remove that dependency:
the drivers are linked into the kernel and active from boot.

| Image | Base | Drivers |
|---|---|---|
| `apatch/04-apatch-nb9-boot.img` | `02-apatch` | NB9/RT + QX |
| `droidspaces/05-droidspaces-nb9-boot.img` | `03-droidspaces` | NB9/RT + QX |

Use them only when:

- `install-rt.sh` / `install-qx.sh` fails with `EPERM`/SELinux even as root, or
- the driver must exist before the first app starts, or
- you want a single flash that cannot fail on module loading.

Because the code is built in, it **cannot be unloaded at runtime**; this is the
trade-off. To go back to a driverless kernel, flash `02`/`03` again (or `01` for
stock). The RT hook stays passive for every ioctl outside `601..630`.

For QX, the kernel side is already active, but the client still discovers the
device through a `/data/<six lowercase letters> (deleted)` helper holding the
node on fd 3. Run the `nb9-hook` QX installer once (`install-qx.sh`); it detects
the built-in device and only starts/stops the tiny helper.

Build them (the normal 02/03 trees are never touched; two extra build trees are
used):

```sh
scripts/build-nb9-variant.sh              # both images + zips
ONLY=04 scripts/build-nb9-variant.sh      # just the APatch variant
ONLY=05 scripts/build-nb9-variant.sh      # just the Droidspaces variant
SKIP_BUILD=1 scripts/build-nb9-variant.sh # repack existing Image.gz
```

The script copies the sibling `nb9-hook/src/` into
`android_kernel_xiaomi_earth/drivers/nb9/src/` (git-ignored), merges
`configs/nb9.fragment` (`CONFIG_NB9_DRIVER=y`) on top of the matching APatch
config, and re-checks that `KALLSYMS`, `KALLSYMS_ALL`, `DEBUG_KERNEL`, `KPROBES`
are on and `RANDOMIZE_BASE` is off before packaging.

### 1. Patch the boot image with APatch

1. Copy the image to the phone: `apatch/02-apatch-boot.img` (normal kernel)
   or `droidspaces/03-droidspaces-boot.img` (Droidspaces kernel).
2. Open **APatch** → *Patch Image* → select the image.
3. APatch writes a patched image (usually to `Download/`). Keep it.

Verified with KernelPatch **0.13.9** tools on a machine that supports x86-64-v3,
or **0.13.8** on an older CPU (0.13.9 refuses to start without AVX2/BMI2).
Any recent APatch that reports a successful patch is fine.

### 2. Flash it

Fastboot (recommended, both slots):

```sh
# run from the repo root; use droidspaces/03-droidspaces-boot-PATCHED.img for Droidspaces
fastboot flash boot_a output/apatch/02-apatch-boot-PATCHED.img
fastboot flash boot_b output/apatch/02-apatch-boot-PATCHED.img
fastboot reboot
```

or recovery sideload — put the patched image into the matching package as
`boot.img` (same file name), then:

```sh
adb reboot recovery
adb sideload output/apatch/02-apatch-boot.zip   # or output/droidspaces/03-droidspaces-boot.zip
```

The `update-binary` detects the active slot from `ro.boot.slot_suffix`
(with a `/proc/cmdline` fallback) and writes to `boot_a` / `boot_b`.

### 3. Rollback

Fastboot:

```sh
fastboot flash boot_a output/main/01-stock-boot.img
fastboot flash boot_b output/main/01-stock-boot.img
fastboot reboot
```

or from recovery:

```sh
adb reboot recovery
adb sideload output/main/01-stock-boot.zip
```

> **Never flash a file called `recovery.img`.** This device boots recovery from
> the `boot` partition; a separate recovery image does not exist.

> **Do not flash the AnyKernel3 zip after patching with APatch.** It replaces
> only the kernel and would erase the APatch patch. Use it only for
> kernel-only updates on a non-APatch setup.

### Publishing a release (maintainer)

You do not need to create a release or upload files by hand: push a `v*` tag
and the `release` job in `.github/workflows/build.yml` attaches everything the
run produced (all five boot images/zips that exist, the AnyKernel3 zips,
`kernel.config`, `kernel.release` and a combined `SHA256SUMS.txt`) to a new
release.

```sh
git tag v4.19.325-cip136-st20
git push origin v4.19.325-cip136-st20
```

For a release without building 04/05 (much faster), delete the `nb9` job from
the tag run, or publish the artifacts from a manual run instead.

Locally the same files are produced by `scripts/finalize.sh`,
`scripts/build-droidspaces-variant.sh` and `scripts/build-nb9-variant.sh`:

```
output/main/01-stock-boot.img
output/main/01-stock-boot.zip
output/apatch/02-apatch-boot.img
output/apatch/02-apatch-boot.zip
output/droidspaces/03-droidspaces-boot.img
output/droidspaces/03-droidspaces-boot.zip
output/apatch/04-apatch-nb9-boot.img
output/apatch/04-apatch-nb9-boot.zip
output/droidspaces/05-droidspaces-nb9-boot.img
output/droidspaces/05-droidspaces-nb9-boot.zip
output/SHA256SUMS.txt
```

`scripts/checksums.sh` regenerates `SHA256SUMS.txt` for whatever is present.
The optional kernel-only packages live in `output/anykernel3/` and can be
attached too. Suggested tag: the kernel version, e.g. `v4.19.325-cip136-st20`.

---

## Why this kernel is APatch-patchable

APatch patches the kernel image itself and needs the kernel's symbol table.
Two things are easy to get wrong on this vendor tree:

1. **`CONFIG_KALLSYMS_ALL`** must be enabled. With only function symbols,
   kptools cannot find its anchor symbols and aborts with

   ```
   analyze_kallsym_info error
   can't locate vectors
   ```

   Note that `KALLSYMS_ALL` depends on `CONFIG_DEBUG_KERNEL`, which this
   defconfig does not enable — without it `olddefconfig` silently drops
   `KALLSYMS_ALL` again. Both are set in `configs/apatch.fragment`.

2. **No PIE link.** On arm64 `CONFIG_RANDOMIZE_BASE` selects
   `CONFIG_RELOCATABLE`, which makes the linker emit
   `-shared -Bsymbolic -z notext --no-apply-dynamic-relocs`. GNU ld then leaves
   every relocated site at zero in the image and keeps the real values in
   `.rela.dyn`. `kallsyms_addresses` is one of those arrays, so the shipped
   `Image` contains zeros where kptools expects addresses:

   ```
   find approximate kallsyms_addresses error
   ```

   The stock kernel is not PIE, so the fragment disables
   `CONFIG_RANDOMIZE_BASE` and the build links like the stock kernel.
   KASLR is not available as a result; on this device the bootloader always
   loads the kernel at its link address anyway.

Also disabled: `LTO_CLANG`, `CFI_CLANG`, `SHADOW_CALL_STACK`, `DEBUG_INFO`
(clang-only or useless without debug info). There is **no KernelSU/SukiSU**
code in the tree — APatch brings its own hook engine.

`scripts/verify-patch.sh` re-checks all of this and runs the same patch
operation APatch performs, so a broken config fails the build pipeline
instead of the phone.

---

## Build from source

### Requirements

- Linux host with Docker (Engine 20+)
- ~14 GB free disk space (kernel source in this repo 1.4 GB, two ~600 MB
  build trees and the Docker image)
- 4 GB RAM or more (`make -j$(nproc)`)
- `git`, `bash`

Nothing is installed on the host: every tool lives in the build image.

### Steps

The vendor kernel source is **inside this repository** at
`android_kernel_xiaomi_earth/`, already carrying the GCC compatibility fixes.
No separate clone, checkout or patch step is needed.

```sh
# 1. this repository (~1.4 GB, the kernel source is included)
git clone <this-repo-url> earth-kernel-abuild
cd earth-kernel-abuild

# 2. stock boot image (also the 01-stock rollback file)
cp /path/to/stock/boot.img output/main/01-stock-boot.img

# 3. build the Docker image once
./build.sh image

# 4. configure and build
./build.sh defconfig configs/apatch.fragment
./build.sh build Image.gz

# 5. verify APatch compatibility (requires kptools, see tools/README.md)
scripts/verify-patch.sh

# 6. package: 01-stock + 02-apatch img/zip, AnyKernel3, SHA256SUMS.txt
scripts/finalize.sh
```

`scripts/full-build.sh` runs steps 3-5 in one go.

A shallow clone (`git clone --depth 1`) is fine and much faster for the
initial download.

Build time is roughly 20-40 minutes on a modern desktop CPU; the first run
also builds the Docker image.

### Stock template

`apatch/02-apatch-boot.img` is produced by swapping only the kernel inside a known-good
boot image, so a stock `boot.img` for the exact ROM version is required as
`output/main/01-stock-boot.img`. It is not shipped in git (`output/` is ignored),
because the ramdisk belongs to the ROM. The same file is the `01-stock` rollback
image, which is why it carries the first number.

Get it from the LineageOS install package with
[payload-dumper-go](https://github.com/ssut/payload-dumper-go):

```sh
payload-dumper-go -p boot -o extracted lineage-24.0-*-earth.zip
cp extracted/boot.img output/main/01-stock-boot.img
```

or dump it from the device (root shell, before flashing anything):

```sh
adb shell su -c 'dd if=/dev/block/by-name/boot_a of=/sdcard/stock-boot.img'
adb pull /sdcard/stock-boot.img output/main/01-stock-boot.img
```

Reusing a boot image from a different LineageOS build is not supported: the
ramdisk must match the ROM.

### Host commands

```sh
./build.sh image                 # build the toolchain image (once)
./build.sh defconfig [fragment]  # earth_defconfig + config fragment
./build.sh build [target ...]    # default target: Image.gz
./build.sh shell                 # interactive shell inside the container
```

Useful overrides: `IMAGE=`, `KERNEL_SRC=`, `OUT=`, `JOBS=`, `KCFLAGS=`.

### Optional: Droidspaces variant (native containers)

The normal kernel deliberately does not carry the container options. If you
want to run Linux containers natively on the phone with
[Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) (no proot, no
chroot), build the second variant — same sources and toolchain, plus
`configs/droidspaces.fragment`:

```sh
scripts/build-droidspaces-variant.sh
```

It builds into `out-droidspaces/` and produces the `03-droidspaces` group, so
the normal build is never touched:

| File | What it is |
|---|---|
| `output/droidspaces/03-droidspaces-boot.img` | Droidspaces-enabled kernel in the stock boot layout |
| `output/droidspaces/03-droidspaces-boot.zip` | sideload zip that writes `03-droidspaces-boot.img` |
| `output/anykernel3/03-droidspaces-anykernel3-<stamp>.zip` | optional kernel-only package |

`output/SHA256SUMS.txt` is regenerated after packaging. `SKIP_BUILD=1` repacks
an existing build, and `TEMPLATE=/path/to/stock.img` points at a different
stock boot image. Patch `droidspaces/03-droidspaces-boot.img` with APatch
exactly like `apatch/02-apatch-boot.img`.

The fragment follows the official
[non-GKI kernel configuration](https://github.com/ravindu644/Droidspaces-OSS/blob/main/Documentation/Kernel-Configuration.md):
namespaces (PID/UTS/IPC/net/user), the cgroup controllers (device, freezer,
net_prio, memory+swap, CFS bandwidth, pids, cpuset, cpuacct), devtmpfs,
overlayfs, tmpfs xattr/ACL, veth/bridge and the netfilter NAT targets, plus
macvlan. It also enables the optional UFW/Fail2Ban netfilter set. Symbols that
do not exist in this 4.19 tree are documented in the fragment instead of being
silently dropped; details are in `NOTES.txt` section 13.

The non-GKI cgroup patch from the documentation is applied to the kernel tree
(`patches/0002-droidspaces-cgroup-prefix.patch`). The `xt_qtaguid` patch is not
needed because this tree has no `net/netfilter/xt_qtaguid.c`.

## Droidspaces on the device (root, no proot)

With `droidspaces/03-droidspaces-boot.img` flashed, the phone can run a full
Linux userspace natively. Install the Droidspaces app/CLI from
[Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS), then:

1. Patch `output/droidspaces/03-droidspaces-boot.img` with APatch and flash the
   **patched** file to both slots (same rules as
   [Download and install](#download-and-install-no-build-required)).
2. Open **Droidspaces → Settings → Requirements → Check Requirements**.
   Everything under `[MUST HAVE]` and `[RECOMMENDED]` should pass.
3. Create/start a container from the app or the `droidspaces` CLI.

The standard `boot.img` does **not** have the container options. If the check
reports missing namespaces or cgroups, the wrong kernel is running — flash the
APatch-patched `droidspaces/03-droidspaces-boot.img` first.

Kernel-side notes:

- this is a 4.19 non-GKI kernel, so there is no GKI kABI to protect; enabling
  `CONFIG_CFS_BANDWIDTH` and `CONFIG_CGROUP_PIDS` is safe here and gives
  `--cpus` / `--pids-limit`;
- Android mounts cgroup v1 on this tree; systemd 258+ inside a container needs
  the [droidspaces-backports](https://github.com/Droidspaces/droidspaces-backports)
  patches listed in the documentation;
- the New mount API (`fsopen`) arrived in 5.2, so systemd 259+ uses fallbacks
  (Droidspaces handles this automatically);
- volatile mode uses overlayfs; NixOS needs the tmpfs xattr/ACL options, both
  enabled in the fragment.

Rollback is always the untouched `output/main/01-stock-boot.img`.

### GitHub Actions

`.github/workflows/build.yml` builds **both base variants automatically** in
the same Docker pipeline, and the built-in driver images on demand/tags:

| Job | Config | Build tree | Artifact |
|---|---|---|---|
| `build` / `standard` | `configs/apatch.fragment` | `out/` | `earth-kernel-standard-<run>-<attempt>` |
| `build` / `droidspaces` | + `configs/droidspaces.fragment` | `out-droidspaces/` | `earth-kernel-droidspaces-<run>-<attempt>` |
| `nb9` | base + `configs/nb9.fragment` (`ONLY=04` / `05`) | `out-nb9/`, `out-droidspaces-nb9/` | `earth-kernel-nb9-...` |
| `release` | attaches every artifact of a `v*` tag | — | GitHub release |

- `build` runs on every push to `master`/`main`, on `v*` tags, and manually
  (`workflow_dispatch`);
- `nb9` (04/05) runs on `v*` tags and manual runs only, because a cold run
  needs one more full kernel compile; it clones
  [nb9-hook](https://github.com/mahadihasan9/nb9-hook) for the driver sources,
  and builds the base tree itself when the cache is empty;
- inputs: `target` (default `Image.gz`), `clean_build` (from scratch),
  `stock_boot_url` (optional);
- reuses `build.sh`, `finalize.sh`, `make-zip.sh`,
  `build-droidspaces-variant.sh` and `build-nb9-variant.sh`, so a CI build and
  a local build are identical;
- caches the Docker layers and the build trees, so a rerun continues instead
  of starting over — `clean_build` forces a fresh one;
- uploads `Image.gz`, `Image`, `kernel.config`, `kernel.release`, whatever
  boot images/zips were produced, and a single `SHA256SUMS.txt`.

`boot.img` needs the stock boot template, which is not in the repository. Set
the repository variable `STOCK_BOOT_URL` (Settings → Secrets and variables →
Actions → Variables) or pass `stock_boot_url` on a manual run, and CI will
download it and build the `02-apatch` and `03-droidspaces` images plus all sideload zips.
Without it you only get `Image.gz`/`Image` and the AnyKernel3 zip.

### Source changes

The tree in `android_kernel_xiaomi_earth/` is the LineageOS
`android_kernel_xiaomi_earth` branch `lineage-24.0` at commit `5aea3a23c`,
with six minimal changes on top because the vendor tree is normally built with
AOSP clang while this toolkit uses GCC 11. They are already applied here; the
same changes are exported as `patches/0001-gcc-build-fixes.patch` so the build
can be reproduced from the pristine upstream tree:

```sh
git clone https://github.com/LineageOS/android_kernel_xiaomi_earth.git
git -C android_kernel_xiaomi_earth checkout 5aea3a23c
git -C android_kernel_xiaomi_earth apply ../patches/0001-gcc-build-fixes.patch
```

| File | Change |
|---|---|
| `include/linux/keyslot-manager.h`, `block/keyslot-manager.c` | drop bogus `inline` from `ksm_flock()` (always_inline with no body visible) |
| `include/linux/blk-crypto.h`, `block/blk-crypto.c` | same for `blk_crypto_flock()` |
| `.../mali-r32p1/.../midgard/Kbuild` | add `.NOTPARALLEL:` — a `modversions` `.ver` race in that subtree |
| `.../gen4m/chips/common/fw_dl.c` | `strncpy(dst, src, sizeof(src))` → `memcpy` (GCC false positive on `-Werror=sizeof-pointer-memaccess`) |

A second, Droidspaces-specific change is applied on top:

| File | Change |
|---|---|
| `kernel/cgroup/cgroup.c` | `cgroup_add_file()`: create the prefixed cgroup file link when the root has `CGRP_ROOT_NOPREFIX` (Droidspaces/LXC compatibility) |

It is exported as `patches/0002-droidspaces-cgroup-prefix.patch`. The
`xt_qtaguid` patch from the same documentation is not needed: this tree has no
`net/netfilter/xt_qtaguid.c`.

Because the kernel version string embeds the git hash, a rebuild from the
pristine tree produces a different `-g<hash>` suffix. That is cosmetic.

---

## Repository layout

```
android_kernel_xiaomi_earth/ vendor kernel source (GPL-2.0, no nested .git)
build.sh                     host entry point (docker wrapper)
Dockerfile                   Ubuntu 22.04 + aarch64 GCC toolchain
docker/kernel-build.sh       in-container make wrapper + KCFLAGS
configs/apatch.fragment      APatch-required kernel config
configs/droidspaces.fragment optional Droidspaces container options (variant)
patches/0001-gcc-build-fixes.patch  same fixes, for upstream users
patches/0002-droidspaces-cgroup-prefix.patch  Droidspaces non-GKI cgroup fix
scripts/repack-boot.py       boot image v2 repacker (kernel swap only)
scripts/make-zip.sh          AnyKernel3 kernel-only zip -> output/anykernel3/
scripts/make-bootimg-zip.sh  full boot image sideload zip
scripts/finalize.sh          02-apatch img/zip + 01-stock zip + checksums
scripts/build-droidspaces-variant.sh  Droidspaces variant (03-droidspaces, out-droidspaces/)
scripts/checksums.sh         regenerate output/SHA256SUMS.txt
scripts/verify-patch.sh      KernelPatch patchability gate
scripts/full-build.sh        image + defconfig + build + verify
.github/workflows/build.yml  CI: both variants, cached (Docker)
anykernel3/                  AnyKernel3 (osm0sis) with an earth config
tools/                       place kptools-linux / kpimg-linux here
output/                      deliverables (git-ignored):
  main/01-stock-boot.img/.zip   stock image + rollback zip
  apatch/02-apatch-boot.img/.zip  standard kernel + sideload zip
  droidspaces/03-droidspaces-boot.img/.zip  Droidspaces kernel + sideload zip
  anykernel3/                optional kernel-only zips
  SHA256SUMS.txt             one checksum file, full paths on every line
out/                         kernel build tree (git-ignored)
out-droidspaces/             Droidspaces variant build tree (git-ignored)
```

The kernel tree is committed as plain files (it has no `.git` of its own), so
this repository has exactly one remote — no submodule and no nested repository
to push separately.

Two small things keep the tree intact when it is committed from a GUI:

- the toplevel `.gitattributes` sets `* -text` so git does not rewrite CRLF
  line endings (54 vendor files use CRLF) under `core.autocrlf`;
- three `.gitignore` files inside the kernel tree got one-line negations
  (`!.gitattributes`, `!vmlinux.scr`, `!tools/...`) for files that upstream
  tracks but this tree's ignore rules would otherwise drop.

## Boot image handling

`scripts/repack-boot.py` replaces **only** the kernel in the stock image:

- header page copied verbatim (`header v2`, page size, load addresses, cmdline)
- new `kernel_size` written, legacy SHA-1 `id` recomputed like `mkbootimg`
- ramdisk, second stage, recovery DTBO and the separate DTB copied unchanged
- AVB `vbmeta` + footer preserved verbatim when the new kernel still fits in
  front of them (they are already invalid by definition because the signing
  key is not public, and the bootloader is unlocked)
- output is exactly 64 MiB

Repacking the stock image with the stock kernel reproduces the stock file
byte-for-byte, which is used as a self-test for the script.

## Components

| Component | Used for |
|---|---|
| Docker / Ubuntu 22.04 | isolated build environment |
| `gcc-aarch64-linux-gnu` 11.4.0, `binutils` 2.38 | kernel cross-compiler |
| Linux 4.19.325-cip136 vendor tree (LineageOS) | kernel source |
| Python 3 (stdlib only) | boot image repacker |
| [KernelPatch](https://github.com/bmax121/KernelPatch) 0.13.9 | `kptools` / `kpimg` — patchability verification and the hook engine APatch uses |
| [AnyKernel3](https://github.com/osm0sis/AnyKernel3) | kernel-only zip backend |
| [Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) | native container support (variant kernel + on-device app/CLI) |
| AOSP boot image format (header v2) | boot image layout |
| toybox / `ziptool` (`unzip`) from the stock recovery ramdisk | what the sideload `update-binary` relies on |

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| APatch: `Patch kernel error`, `analyze_kallsym_info error` | `CONFIG_KALLSYMS_ALL` (and `DEBUG_KERNEL`) missing — rebuild with `configs/apatch.fragment` |
| APatch: `find approximate kallsyms_addresses error` | kernel is PIE — `CONFIG_RANDOMIZE_BASE` must be off (see above) |
| `kptools` not found | download it into `tools/`, see `tools/README.md` |
| Sideload fails to run `update-binary` | the script uses `#!/system/bin/sh` on purpose; this recovery ramdisk has no `/sbin` |
| Device does not boot after flashing | flash `main/01-stock-boot.img` to both slots |
| Droidspaces check reports missing namespaces/cgroups | the standard kernel is running — flash the APatch-patched `droidspaces/03-droidspaces-boot.img` |
| Droidspaces: systemd 258+ container will not boot | cgroup v1 on 4.19 — apply the droidspaces-backports patches, or use systemd 257 or older |

## Credits and license

- Kernel source: [LineageOS/android_kernel_xiaomi_earth](https://github.com/LineageOS/android_kernel_xiaomi_earth) (GPL-2.0)
- APatch / KernelPatch: [bmax121/KernelPatch](https://github.com/bmax121/KernelPatch) (GPL-2.0)
- AnyKernel3: [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3) (BSD-3-Clause style, see `anykernel3/LICENSE`)
- Droidspaces: [ravindu644/Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) (kernel configuration and non-GKI cgroup patch)
- Build scripts and boot-image tooling in this repository: **GPL-2.0**, see [`LICENSE`](LICENSE)

This project is unofficial and not affiliated with Xiaomi, LineageOS, APatch,
Droidspaces or AnyKernel3. Flashing custom kernels can brick a device; you do
it at your own risk, and you need an unlocked bootloader.
