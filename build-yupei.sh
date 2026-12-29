#!/usr/bin/env bash
# Reproducible clean build of YupeiLinux GKI 6.6.118-4k with Clang 18.
set -Eeuo pipefail

HERE=$(cd -- "$(dirname -- "$0")" && pwd)
MAIN_REPO=${MAIN_REPO:-$(cd -- "$HERE/.." && pwd)/yupeilinux-research}
OUT=${OUT:-$HERE/out-p84-clean}
JOBS=${JOBS:-$(nproc)}
INITRAMFS_LIST_SRC="$MAIN_REPO/phases/phase8.4/initramfs/initramfs-persist.list"

die() { echo "error: $*" >&2; exit 1; }

[ -d "$MAIN_REPO" ] || die "main repo not found: $MAIN_REPO (set MAIN_REPO=/path/to/yupeilinux-research)"
[ -f "$INITRAMFS_LIST_SRC" ] || die "missing initramfs list: $INITRAMFS_LIST_SRC"
[ -f "$HERE/artifacts/config-p84" ] || die "missing artifacts/config-p84"
[ -f "$HERE/abi_symbollist.raw" ] || die "missing abi_symbollist.raw"

if [ -d /usr/lib/llvm-18/bin ]; then
    export PATH="/usr/lib/llvm-18/bin:$PATH"
fi
command -v clang >/dev/null || die "clang not found (install clang-18)"
command -v ld.lld >/dev/null || die "ld.lld not found (install lld-18)"
version=$(clang --version | head -n1)
echo "[build] $version"
echo "$version" | grep -Eq 'version 18\.' || die "Clang 18 is required for this recipe (found: $version)"

if [ -e "$OUT" ]; then
    die "output directory already exists: $OUT (use a fresh OUT=... or remove it)"
fi
mkdir -p "$OUT"

cp "$HERE/artifacts/config-p84" "$OUT/.config"
cp "$HERE/abi_symbollist.raw" "$OUT/abi_symbollist.raw"

MAIN_ABS=$(realpath "$MAIN_REPO")
OUT_ABS=$(realpath "$OUT")
# The archived list embeds /home/lucas/yupeilinux_research absolute paths.
sed "s|/home/lucas/yupeilinux_research|$MAIN_ABS|g" "$INITRAMFS_LIST_SRC" \
    > "$OUT/initramfs-persist.list"

"$HERE/scripts/config" --file "$OUT/.config" \
    --set-str INITRAMFS_SOURCE "$OUT_ABS/initramfs-persist.list"
# Imported repo has no upstream tag history; keep the stable -4k suffix.
"$HERE/scripts/config" --file "$OUT/.config" --disable LOCALVERSION_AUTO

echo "[build] olddefconfig (ARCH=arm64 LLVM=1 LLVM_IAS=1)"
make -C "$HERE" O="$OUT_ABS" ARCH=arm64 LLVM=1 LLVM_IAS=1 olddefconfig

echo "[build] compiling Image with -j$JOBS into $OUT_ABS"
time make -C "$HERE" O="$OUT_ABS" ARCH=arm64 LLVM=1 LLVM_IAS=1 -j"$JOBS" Image

echo "[build] done:"
ls -lh "$OUT_ABS/arch/arm64/boot/Image" "$OUT_ABS/vmlinux" "$OUT_ABS/Module.symvers"
echo "[build] KMI check:"
awk '{print $1, $2}' "$HERE/artifacts/Module.symvers" | sort > "$OUT_ABS/ref.symvers"
awk '{print $1, $2}' "$OUT_ABS/Module.symvers" | sort > "$OUT_ABS/new.symvers"
if diff -u "$OUT_ABS/ref.symvers" "$OUT_ABS/new.symvers"; then
    echo "[build] Module.symvers symbols/CRCs match artifacts/Module.symvers"
else
    echo "[build] WARNING: Module.symvers differs from the reference above" >&2
fi
