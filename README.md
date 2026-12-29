# YupeiLinux GKI kernel — 6.6.118-4k (`yupei` / Xiaomi Pad 8)

Kernel source tree and `out-p84` build artifacts used by
[YupeiLinux](https://github.com/luc444s/yupeilinux-research) on the Xiaomi Pad 8
(`yupei`, SM8735P).

- **Version:** Linux `6.6.118`, GKI common kernel source tree with the device
  tree/config used for YupeiLinux (`CONFIG_LOCALVERSION="-4k"`).
- **Toolchain:** Ubuntu clang 18.1.3 (LLVM), `LTO_NONE`, DWARF5 compressed
  debug info + BTF.
- **KMI preserved:** `Module.symvers` SHA-256
  `5fb33787e8a144b47344b532f18b3d9e5e885bc4b868630135afdb67bf82808c`
  (4274 exported symbols, compatible with the 852 stock vendor modules).

## Repository contents

- Kernel source code (top-level tree, excluding a duplicate nested
  `out-baseline/` build directory that was present in the original archive).
- `artifacts/` — key files extracted from `out-p84`:
  - `config-p84` (`.config`)
  - `System.map`
  - `Module.symvers`
  - `build-p84.log`
  - `Image-original-85d9f93b` — original unmodified kernel image

## `out-p84` full build tree

The complete `/home/lucas/yupei-kbuild-out-p84` tree (~1.9 GB, 16k files) is
published as a GitHub Release asset because it contains objects larger than
GitHub's 100 MB git file limit:

- `yupei-kbuild-out-p84.tar.zst` (782 MB)
  SHA-256 `508508ae587096752313db724e3ebe527fb307708b064ff6159c94d5c9cf58ff`

Extract it next to this repository:

```bash
tar --zstd -xf yupei-kbuild-out-p84.tar.zst -C out-p84
# optional: recreate the original source symlink
ln -s "$PWD" out-p84/source
```

The archive excludes the absolute symlink `source` that pointed to the
original host path; everything else (`.config`, `vmlinux`, `vmlinux.o`,
`System.map`, `Module.symvers`, modules/objects, BTF, `build-p84.log`, etc.) is
included. Some `.*.cmd` files retain absolute host paths from the original
build; a clean rebuild from this source only needs `make`/clang and a valid
`CONFIG_INITRAMFS_SOURCE` path (see the main repo
`phases/phase8.4/initramfs/initramfs-persist.list`).

## Kernel image hashes

| Artifact | SHA-256 |
|---|---|
| Original `arch/arm64/boot/Image` | `85d9f93b261c3776da4b97512bc4f0733ee2c62ae476a6ba61b2040a4831ad76` |
| `Image-p84` (patched embedded initramfs) | `c5131bb97a1ec90e6427117552d21864678d00da9bd172909fbe2b8f57e6ba97` |
| `Module.symvers` | `5fb33787e8a144b47344b532f18b3d9e5e885bc4b868630135afdb67bf82808c` |
| `out-p84.tar.zst` | `508508ae587096752313db724e3ebe527fb307708b064ff6159c94d5c9cf58ff` |

`Image-p84` replaces only the compressed embedded initramfs (PARTUUID root
discovery + USB NCM recovery shell); kernel code, modules and KMI are
unchanged. See the main repository under `phases/phase8.4/`,
`reports/YUPEI_KMI_BASELINE.md` and `reports/YUPEI_KABI_PRESERVATION.md` for
the full KMI preservation methodology and evidence.

## License

Kernel source is licensed under GPL-2.0 (see `COPYING`); vendor firmware and
other proprietary components are not part of this source repository.
