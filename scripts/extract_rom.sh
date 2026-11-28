#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

export PATH="${WORK_DIR}/tools_bin:${UPSTREAM_DIR}/BrinaOS/bin/Linux:${PATH}"

mkdir -p "$BASE_IMG_DIR" "$PORT_IMG_DIR" "${WORK_DIR}/tmp_extract"

unpack_super_if_present() {
  local img_dir="$1"
  if [ -f "${img_dir}/super.img" ]; then
    log "Found super.img in ${img_dir}; unpacking logical partitions..."
    unsparse_if_needed "${img_dir}/super.img"
    if command -v lpunpack >/dev/null 2>&1; then
      lpunpack "${img_dir}/super.img" "$img_dir"
    elif [ -f "${UPSTREAM_DIR}/BrinaOS/bin/lpunpack.py" ]; then
      python3 "${UPSTREAM_DIR}/BrinaOS/bin/lpunpack.py" "${img_dir}/super.img" "$img_dir"
    else
      die "Neither lpunpack nor BrinaOS/bin/lpunpack.py is available to unpack super.img"
    fi
    rm -f "${img_dir}/super.img"
    # Normalize _a suffix if present
    for f in "${img_dir}"/*_a.img; do
      [ -e "$f" ] || continue
      mv -f "$f" "${f%_a.img}.img"
    done
    rm -f "${img_dir}"/*_b.img
  fi
}

extract_rom_archive() {
  local archive="$1"
  local out_dir="$2"
  local tmp_dir="${WORK_DIR}/tmp_extract/$(basename "$out_dir")"
  rm -rf "$tmp_dir" "$out_dir"
  mkdir -p "$tmp_dir" "$out_dir"

  log "Unpacking archive: ${archive}"
  if [[ "$archive" == *.tgz || "$archive" == *.tar.gz ]]; then
    tar -xzf "$archive" -C "$tmp_dir"
    find "$tmp_dir" -type f -name '*.img' -exec mv -f {} "$out_dir/" \;
  else
    unzip -q -o "$archive" -d "$tmp_dir" || 7z x -y -o"$tmp_dir" "$archive" >/dev/null
    if [ -f "${tmp_dir}/payload.bin" ]; then
      log "Extracting payload.bin..."
      payload-dumper-go -c "$(nproc)" -o "$out_dir" "${tmp_dir}/payload.bin"
    else
      find "$tmp_dir" -type f -name '*.img' -exec mv -f {} "$out_dir/" \;
      # Handle brotli-compressed .new.dat.br images if present
      for br in "${tmp_dir}"/*.new.dat.br; do
        [ -e "$br" ] || continue
        local part
        part="$(basename "$br" .new.dat.br)"
        log "Decompressing ${part}.new.dat.br..."
        brotli -d "$br" -o "${tmp_dir}/${part}.new.dat"
        if [ -f "${UPSTREAM_DIR}/BrinaOS/bin/sdat2img.py" ]; then
          python3 "${UPSTREAM_DIR}/BrinaOS/bin/sdat2img.py" \
            "${tmp_dir}/${part}.transfer.list" "${tmp_dir}/${part}.new.dat" "${out_dir}/${part}.img"
        fi
      done
    fi
  fi

  unpack_super_if_present "$out_dir"
  rm -rf "$tmp_dir"
  log "Extracted images in ${out_dir}:"
  ls -lh "$out_dir"
}

if [ -f "${DOWNLOAD_DIR}/base_rom.tgz" ]; then
  extract_rom_archive "${DOWNLOAD_DIR}/base_rom.tgz" "$BASE_IMG_DIR"
else
  extract_rom_archive "${DOWNLOAD_DIR}/base_rom.zip" "$BASE_IMG_DIR"
fi

extract_rom_archive "${DOWNLOAD_DIR}/port_rom.zip" "$PORT_IMG_DIR"

# Delete downloaded archives to reclaim runner disk space immediately
rm -f "${DOWNLOAD_DIR}/base_rom."* "${DOWNLOAD_DIR}/port_rom."*
log "Extraction complete."
