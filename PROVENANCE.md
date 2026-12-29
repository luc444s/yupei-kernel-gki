# Provenance: device-specific changes vs inherited GKI code

Verification date: 2026-12-28. Compared the source imported in this repo with
the pristine AOSP `kernel/common` archive at commit
`0908354dac1b8a65a215da1ca0c9c78dcd83014f` (Linux 6.6.118, `android15-8`):

```bash
curl -fL "https://android.googlesource.com/kernel/common/+archive/0908354dac1b8a65a215da1ca0c9c78dcd83014f.tar.gz" -o common.tar.gz
mkdir gki-upstream && tar xzf common.tar.gz -C gki-upstream
diff -qr --exclude=.git --exclude=artifacts --exclude=README.md gki-upstream <this-repo>
```

Result:

```text
Sólo en <this-repo>: abi_symbollist.raw
```

**No kernel source file differs from upstream GKI.** There are no custom
drivers, DTS changes, or source patches in this tree. Everything device-specific
lives outside the upstream C source, in the build configuration, the ABI
whitelist, the embedded initramfs and the boot image wrapper.

## Inventory

| Item | Origin | Device-specific? | Where |
|---|---|---|---|
| Kernel C/headers/scripts (`82,268` upstream files) | AOSP `kernel/common` `0908354dac1b8a65a215da1ca0c9c78dcd83014f` (6.6.118) | No — inherited GKI | repo root |
| `abi_symbollist.raw` | Generated on host from the `__versions` of the 852 stock `.ko` modules (403 `vendor_dlkm` + 449 vendor_boot ramdisk); 5,555 unique imported symbols | Yes — device/ROM-derived (whitelist only) | repo root; copied into build output |
| `artifacts/config-p84` (`.config`) | Device `/proc/config.gz` (`/home/lucas/yupei-backup/hyperos3/config.gz`), processed with `olddefconfig`, plus documented KMI-safe options | Yes — device/ROM-derived | `artifacts/config-p84` |
| Embedded initramfs contents | YupeiLinux Phase 8.4: `/deb-init` (PARTUUID root discovery, ext4 mount, USB NCM recovery shell), BusyBox, `yupei-usb.list`, `yupei-watchdog` | Yes — YupeiLinux-specific | `yupeilinux-research/phases/phase8.4/initramfs/` |
| `Image-p84` | Original vendor `Image` (`85d9f93b…`) with **only** the compressed embedded initramfs block replaced | Yes — YupeiLinux-specific patch of vendor image | release asset / main repo `phases/phase8.4/kernel-build/` |
| `out-p84` archive | Archived build output tree (~1.9 GB) from the baseline build with `.config` later updated; `build-p84.log` is an interrupted rebuild (`Terminated`) | Build artifact, not a clean reproducible build | release asset `gki-6.6.118-p84` |

## Exact config delta vs stock device `/proc/config.gz`

`diff -u` between the stock config and `artifacts/config-p84` has 27 changed
lines, all from these groups:

1. **Compiler version strings** (overwritten by `olddefconfig` on the host):
   `CONFIG_CC_VERSION_TEXT` (Google clang 18.0.0 → Ubuntu clang 18.1.3),
   `CONFIG_CLANG_VERSION` (180000 → 180103), `CONFIG_AS_VERSION`,
   `CONFIG_LLD_VERSION`.
2. **Phase 1 Docker/LXC KMI-safe experiment options:**
   - `CONFIG_POSIX_MQUEUE=y`, `CONFIG_POSIX_MQUEUE_SYSCTL=y`
   - `CONFIG_IPC_NS=y` (auto-selected by `POSIX_MQUEUE`)
   - `CONFIG_USER_NS=y`
   - `CONFIG_PID_NS=y`
   - `CONFIG_UAPI_HEADER_TEST` disabled (`# ... is not set`)
   These were validated in `reports/YUPEI_DOCKER_FEASIBILITY.md` /
   `reports/YUPEI_KMI_BASELINE.md` as KMI-preserving (0 CRC/layout changes;
   `USER_NS` adds 6 additive exports).
3. **Embedded initramfs:**
   - `CONFIG_INITRAMFS_SOURCE` changed from `""` to the Phase 8.4
     `initramfs-persist.list`
   - `CONFIG_INITRAMFS_ROOT_UID=0`, `CONFIG_INITRAMFS_ROOT_GID=0`
   - `CONFIG_INITRAMFS_COMPRESSION_GZIP=y` (LZ4/ZSTD/NONE disabled)
4. **`CONFIG_ARM64_ERRATUM_4118414=y`** (already present in the later stock
   config and in Phase 1 `config`; listed by the diff against the older
   `/home/lucas/yupei-backup/hyperos3/config.gz`).

`CONFIG_LOCALVERSION="-4k"`, `CONFIG_TRIM_UNUSED_KSYMS=y` and
`CONFIG_UNUSED_KSYMS_WHITELIST="abi_symbollist.raw"` are already present in the
stock config. The whitelist file itself is the only file absent from the public
upstream source.

## Reproducibility caveats

- `Image-original-85d9f93b` is the stock vendor image (`85d9f93b…`). The shipped
  `Image-p84` (`c5131bb9…`) was produced by rewriting only its compressed
  embedded initramfs block; see `BUILDING.md`.
- `out-p84` is preserved for inspection and KMI/reference work, but its
  `build-p84.log` shows a terminated rebuild; treat a fresh clean build from
  `BUILDING.md` as the reproducible build path. Fresh builds can differ in
  build timestamp/paths/BTF metadata and therefore in the final `Image` hash;
  the KMI table (`Module.symvers` symbols/CRCs) is the functional invariant to
  verify.
