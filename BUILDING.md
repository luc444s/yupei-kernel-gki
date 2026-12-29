# Reproducible build from a clean clone

This documents how to build the YupeiLinux GKI `6.6.118-4k` kernel from this
repository on an x86_64 Linux host using Clang 18, the device-derived config
and the Phase 8.4 embedded initramfs.

## 1. Prerequisites

Host tools (Debian/Ubuntu package names):

```bash
sudo apt-get update
sudo apt-get install -y \
  clang-18 lld-18 llvm-18 \
  flex bison bc libssl-dev libelf-dev dwarves cpio gzip \
  python3 git curl make
```

The original build used **Ubuntu clang 18.1.3** + `ld.lld` 18.1.3
(`/usr/lib/llvm-18/bin`), with `ARCH=arm64 LLVM=1 LLVM_IAS=1`.
The stock device kernel was built with Google clang r510928 (18.0.0); KMI
verification showed zero CRC/symbol differences from the clang 18.1.3 builds
(see the main repository `reports/YUPEI_KMI_BASELINE.md`).

Check the toolchain:

```bash
export PATH=/usr/lib/llvm-18/bin:$PATH
clang --version      # Ubuntu clang version 18.1.3 (or another 18.x)
ld.lld --version
```

You also need the main YupeiLinux repository (for the Phase 8.4 initramfs
files referenced by the initramfs list):

```bash
git clone https://github.com/luc444s/yupei-kernel-gki.git
git clone https://github.com/luc444s/yupeilinux-research.git
```

Default layout expected by the helper script:

```text
parent/
  yupei-kernel-gki/          # this repo (kernel source)
  yupeilinux-research/       # main repo (phases/phase8.4/initramfs + initramfs-persist.list)
```

## 2. What is needed

- **Kernel source:** this repo, exact upstream AOSP `kernel/common` commit
  `0908354dac1b8a65a215da1ca0c9c78dcd83014f` (6.6.118), plus
  `abi_symbollist.raw` at the repo root (see `PROVENANCE.md`).
- **Config:** `artifacts/config-p84` (verbatim from the original `out-p84`),
  derived from the device `/proc/config.gz` plus the documented Phase 1/8.4
  changes. `CONFIG_INITRAMFS_SOURCE` in the archived config contains the old
  absolute host path `/home/lucas/...`; the build script rewrites it.
- **ABI whitelist:** `abi_symbollist.raw` — required by
  `CONFIG_TRIM_UNUSED_KSYMS=y` and `CONFIG_UNUSED_KSYMS_WHITELIST`, containing
  the 5,555 symbols imported by the 852 stock vendor modules. It is copied to
  the build output directory.
- **Initramfs:** `yupeilinux-research/phases/phase8.4/initramfs/initramfs-persist.list`
  (CPIO file list for `/deb-init`, BusyBox, `yupei-usb.list` and
  `yupei-watchdog`; it embeds the PARTUUID root discovery + USB NCM recovery
  shell). The archived list uses absolute `/home/lucas/...` paths; the script
  rewrites them to your local main-repo path. Ensure `initramfs-persist.list`
  in your main-repo clone points at existing files (`phases/phase8.4/initramfs/`).

## 3. Clean build

Use either the helper script:

```bash
# from this repo, with sibling ../yupeilinux-research
./build-yupei.sh
```

or run the equivalent commands manually:

```bash
export PATH=/usr/lib/llvm-18/bin:$PATH
OUT=$PWD/out-p84-clean
MAIN=$(realpath ../yupeilinux-research)

mkdir -p "$OUT"
cp artifacts/config-p84 "$OUT/.config"
cp abi_symbollist.raw "$OUT/abi_symbollist.raw"

# Rewrite the embedded-initramfs file list to this clone's paths.
sed "s|/home/lucas/yupeilinux_research|$MAIN|g" \
  "$MAIN/phases/phase8.4/initramfs/initramfs-persist.list" \
  > "$OUT/initramfs-persist.list"

./scripts/config --file "$OUT/.config" \
  --set-str INITRAMFS_SOURCE "$OUT/initramfs-persist.list"
# Keep the stable "-4k" suffix from the device config; avoid a git-describe
# suffix being appended to this imported source tree.
./scripts/config --file "$OUT/.config" --disable LOCALVERSION_AUTO

make -C "$PWD" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 olddefconfig
make -C "$PWD" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 -j"$(nproc)" Image
```

Optional deterministic build metadata:

```bash
export KBUILD_BUILD_TIMESTAMP="2026-08-20 09:40:32 UTC"
export KBUILD_BUILD_USER=kleaf
export KBUILD_BUILD_HOST=build-host
```

Output:

- `$OUT/vmlinux`, `$OUT/System.map`, `$OUT/Module.symvers`
- `$OUT/arch/arm64/boot/Image`

Notes:

- The build requires ~1.5 GB free in `$OUT` (debug info/BTF, no LTO) and
  roughly 30–60 minutes on a 4-vCPU host.
- The original `out-p84` build tree (release asset) is an archived working
  tree, not a pristine clean build: its `vmlinux`/`Image` originated from the
  baseline build, `.config` was updated later for the Phase 8.4 initramfs,
  and `build-p84.log` records a rebuild attempt that was terminated. The
  shipped `Image-p84` is the original vendor `Image` with only its compressed
  embedded initramfs block patched (see `artifacts/Image-original-85d9f93b` and
  the main repo `phases/phase8.4/README.md`); it is not byte-identical to a
  fresh clang 18.1.3 build. A clean build from the steps above is expected to
  preserve KMI and boot behavior, not to reproduce the vendor image byte for
  byte.
- `LOCALVERSION_AUTO` differs from the archived config (`=y` there, disabled
  by the helper script) because this repo is an imported git tree without the
  upstream kernel tag history. Enable it manually only if you add a matching
  `g0908354dac1b` identity.

## 4. Verify KMI after building

The exported symbol/CRC table must match the archived `Module.symvers`:

```bash
awk '{print $1, $2}' artifacts/Module.symvers | sort > /tmp/ref.symvers
awk '{print $1, $2}' "$OUT/Module.symvers" | sort > /tmp/new.symvers
diff -u /tmp/ref.symvers /tmp/new.symvers
```

Expected: no differences in symbol names/CRCs (the known `USER_NS`/`PID_NS`/
`POSIX_MQUEUE` config already accounts for the six additive `kuid/kgid`
exports in the archived table). Then boot the resulting `Image` via the main
repo tooling and verify stock vendor modules load (`852/852`), Wi-Fi/BT/display/
audio work, and `uname -r` shows `6.6.118-4k`.

To verify the surface against AOSP upstream:

```bash
curl -fL "https://android.googlesource.com/kernel/common/+archive/0908354dac1b8a65a215da1ca0c9c78dcd83014f.tar.gz" \
  -o /tmp/common-upstream.tar.gz
mkdir -p /tmp/gki-upstream && tar xzf /tmp/common-upstream.tar.gz -C /tmp/gki-upstream
diff -qr --exclude=.git --exclude=artifacts --exclude=README.md \
  /tmp/gki-upstream .
# Expected: only "Sólo en .: abi_symbollist.raw"
```
