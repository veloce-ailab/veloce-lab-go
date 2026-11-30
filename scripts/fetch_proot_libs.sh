#!/usr/bin/env bash
#
# Fetches prebuilt Android PRoot, libtalloc, and libandroid-shmem binaries from
# the official Termux APT repository and installs them into
# android/app/src/main/jniLibs/<abi>/ so Android extracts them into
# nativeLibraryDir (W^X compliant for Android 10+).
#
# Note: Android's APK packager only packages files ending with `.so` (dropping
# versioned names like `libtalloc.so.2`). We install `libtalloc.so` and patch
# the ELF `.dynstr` reference `libtalloc.so.2\0` -> `libtalloc.so\0\0\0`
# (same byte length) so Android's dynamic linker loads it directly from
# `nativeLibraryDir`.
#
set -euo pipefail

REPO_BASE="${TERMUX_REPO:-https://packages-cf.termux.dev/apt/termux-main}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
JNILIBS_DIR="$PROJECT_ROOT/android/app/src/main/jniLibs"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Error: required command '$1' not found." >&2
    exit 1
  }
}

need_cmd curl
need_cmd ar
need_cmd tar
need_cmd awk
need_cmd python3

fetch_pkg_filename() {
  local packages_file="$1"
  local pkg_name="$2"
  awk -v pkg="$pkg_name" '
    $0 == "Package: " pkg { in_pkg = 1; next }
    in_pkg && /^Package: / { in_pkg = 0 }
    in_pkg && /^Filename: / { print $2; exit }
  ' "$packages_file"
}

extract_deb() {
  local deb_file="$1"
  local dest_dir="$2"
  mkdir -p "$dest_dir"
  local tmp_deb="$WORK_DIR/deb_extract_$(basename "$deb_file")"
  mkdir -p "$tmp_deb"
  (cd "$tmp_deb" && ar x "$deb_file")
  local data_tar
  data_tar="$(find "$tmp_deb" -maxdepth 1 -name 'data.tar.*' | head -n 1)"
  if [ -z "$data_tar" ]; then
    echo "Error: no data.tar.* found in $deb_file" >&2
    exit 1
  fi
  tar -xf "$data_tar" -C "$dest_dir"
}

patch_talloc_soname() {
  local elf_file="$1"
  python3 - "$elf_file" <<'PY'
import sys
path = sys.argv[1]
data = open(path, "rb").read()
old = b"libtalloc.so.2\x00"
new = b"libtalloc.so\x00\x00\x00"
if old in data:
    data = data.replace(old, new)
    open(path, "wb").write(data)
PY
}

install_for_arch() {
  local termux_arch="$1"
  local android_abi="$2"

  echo "==> Fetching PRoot binaries for $android_abi (Termux arch: $termux_arch)..."
  local idx_file="$WORK_DIR/Packages_${termux_arch}"
  curl -fsSL "$REPO_BASE/dists/stable/main/binary-${termux_arch}/Packages" -o "$idx_file"

  local proot_rel talloc_rel shmem_rel
  proot_rel="$(fetch_pkg_filename "$idx_file" "proot")"
  talloc_rel="$(fetch_pkg_filename "$idx_file" "libtalloc")"
  shmem_rel="$(fetch_pkg_filename "$idx_file" "libandroid-shmem")"

  if [ -z "$proot_rel" ] || [ -z "$talloc_rel" ] || [ -z "$shmem_rel" ]; then
    echo "Error: failed to resolve proot/libtalloc/libandroid-shmem for $termux_arch" >&2
    exit 1
  fi

  local proot_deb="$WORK_DIR/proot_${termux_arch}.deb"
  local talloc_deb="$WORK_DIR/talloc_${termux_arch}.deb"
  local shmem_deb="$WORK_DIR/shmem_${termux_arch}.deb"
  curl -fsSL "$REPO_BASE/$proot_rel" -o "$proot_deb"
  curl -fsSL "$REPO_BASE/$talloc_rel" -o "$talloc_deb"
  curl -fsSL "$REPO_BASE/$shmem_rel" -o "$shmem_deb"

  local extract_root="$WORK_DIR/root_${termux_arch}"
  extract_deb "$proot_deb" "$extract_root"
  extract_deb "$talloc_deb" "$extract_root"
  extract_deb "$shmem_deb" "$extract_root"

  local out_dir="$JNILIBS_DIR/$android_abi"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"

  local proot_bin loader_bin talloc_so shmem_so
  proot_bin="$(find "$extract_root" -type f -path '*/bin/proot' | head -n 1)"
  loader_bin="$(find "$extract_root" -type f \( -path '*/libexec/proot/loader' -o -name 'loader' \) | head -n 1)"
  talloc_so="$(find "$extract_root" \( -type f -o -type l \) -name 'libtalloc.so.*' | head -n 1)"
  shmem_so="$(find "$extract_root" \( -type f -o -type l \) -name 'libandroid-shmem.so' | head -n 1)"

  if [ -z "$proot_bin" ] || [ -z "$talloc_so" ] || [ -z "$shmem_so" ]; then
    echo "Error: missing required binaries inside deb for $termux_arch" >&2
    exit 1
  fi

  cp -L "$proot_bin" "$out_dir/libproot.so"
  patch_talloc_soname "$out_dir/libproot.so"
  chmod 755 "$out_dir/libproot.so"

  if [ -n "$loader_bin" ]; then
    cp -L "$loader_bin" "$out_dir/libproot-loader.so"
    chmod 755 "$out_dir/libproot-loader.so"
  fi

  cp -L "$talloc_so" "$out_dir/libtalloc.so"
  patch_talloc_soname "$out_dir/libtalloc.so"
  chmod 755 "$out_dir/libtalloc.so"

  cp -L "$shmem_so" "$out_dir/libandroid-shmem.so"
  chmod 755 "$out_dir/libandroid-shmem.so"

  echo "    Installed to $out_dir:"
  ls -lh "$out_dir"
}

install_for_arch "aarch64" "arm64-v8a"
install_for_arch "x86_64" "x86_64"

TAWC_APK_URL="${TAWC_APK_URL:-https://github.com/wmww/tawc/releases/download/v7/tawc-v7.apk}"
echo ""
echo "==> Fetching prebuilt tawcroot binary from $TAWC_APK_URL ..."
TAWC_APK="$WORK_DIR/tawc.apk"
if curl -fsSL "$TAWC_APK_URL" -o "$TAWC_APK"; then
  python3 - "$TAWC_APK" "$JNILIBS_DIR" <<'PY'
import os, sys, zipfile
apk_path, jnilibs_dir = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(apk_path, "r") as zf:
    for name in zf.namelist():
        if name.endswith("/libtawcroot.so"):
            parts = name.split("/")
            if len(parts) >= 3:
                abi = parts[1]
                out_dir = os.path.join(jnilibs_dir, abi)
                os.makedirs(out_dir, exist_ok=True)
                out_path = os.path.join(out_dir, "libtawcroot.so")
                with zf.open(name) as src, open(out_path, "wb") as dst:
                    dst.write(src.read())
                os.chmod(out_path, 0o755)
                print(f"    Installed tawcroot to {out_path} ({os.path.getsize(out_path)} bytes)")
PY
else
  echo "Warning: failed to download tawcroot APK; PRoot fallback remains available." >&2
fi

echo ""
echo "Done! Container native libraries (tawcroot + PRoot) are ready in $JNILIBS_DIR"
