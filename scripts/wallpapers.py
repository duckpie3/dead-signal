#!/usr/bin/env python3
"""Fast wallpaper scanner, metadata cache, and parallel thumbnail generator.

Commands:
  wallpapers.py [scan] <dir> [cache_dir]
      Prints tab-separated lines:  path <TAB> bytes <TAB> "width height" <TAB> thumb_path
      where thumb_path is non-empty when an up-to-date cached thumbnail already exists.
  wallpapers.py thumbs <dir> <cache_dir> [focus_path]
      Generates missing thumbnails in parallel, prioritized outward from focus_path,
      streaming each finished line as:  path <TAB> thumb_path
"""

import hashlib
import json
import os
import struct
import sys
import time

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".gif", ".avif", ".jxl"}
THUMB_MAX = 768
CACHE_VERSION = "v1"


def expand_dir(path: str) -> str:
    if path.startswith("~"):
        return os.path.expanduser(path)
    return path


def default_cache_dir() -> str:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(base, "deadsignal", "wallpapers")


def find_images(root_dir: str) -> list[str]:
    """Match `find -L "$dir" -maxdepth 2 -type f` for supported image extensions."""
    if not root_dir or not os.path.isdir(root_dir):
        return []

    found: list[str] = []

    def scan_level(directory: str, depth: int) -> None:
        try:
            with os.scandir(directory) as it:
                entries = list(it)
        except OSError:
            return
        for entry in entries:
            try:
                if entry.is_file(follow_symlinks=True):
                    _, ext = os.path.splitext(entry.name)
                    if ext.lower() in IMAGE_EXTS:
                        found.append(entry.path)
                elif depth < 2 and entry.is_dir(follow_symlinks=True):
                    scan_level(entry.path, depth + 1)
            except OSError:
                continue

    scan_level(root_dir.rstrip("/") or "/", 1)
    found.sort(key=lambda p: (p.lower(), p))
    return found


def make_key(path: str, mtime_ns: int, size: int) -> str:
    raw = f"{CACHE_VERSION}\0{path}\0{mtime_ns}\0{size}".encode("utf-8", "surrogateescape")
    return hashlib.sha1(raw).hexdigest()[:24]


def _parse_exif_orientation(data: bytes) -> int:
    """Return EXIF orientation (1..8) from an APP1 Exif payload, or 1 on failure."""
    if len(data) < 14 or not data.startswith(b"Exif\x00\x00"):
        return 1
    tiff = data[6:]
    if tiff[:2] == b"II":
        endian = "<"
    elif tiff[:2] == b"MM":
        endian = ">"
    else:
        return 1
    if len(tiff) < 8 or struct.unpack(endian + "H", tiff[2:4])[0] != 42:
        return 1
    ifd_off = struct.unpack(endian + "I", tiff[4:8])[0]
    if ifd_off + 2 > len(tiff):
        return 1
    count = struct.unpack(endian + "H", tiff[ifd_off : ifd_off + 2])[0]
    pos = ifd_off + 2
    for _ in range(count):
        if pos + 12 > len(tiff):
            break
        tag, typ, cnt = struct.unpack(endian + "HHI", tiff[pos : pos + 8])
        if tag == 0x0112 and typ == 3 and cnt >= 1:
            return struct.unpack(endian + "H", tiff[pos + 8 : pos + 10])[0]
        pos += 12
    return 1


def _parse_jpeg_dims(f) -> tuple[int, int] | None:
    orientation = 1
    f.seek(2)
    # Cap header walk at 512 KB so pathological files can't stall scanning.
    while f.tell() < 524288:
        b = f.read(1)
        if not b:
            return None
        while b == b"\xff":
            b = f.read(1)
            if not b:
                return None
        marker = b[0]
        if marker in (0xD8, 0xD9, 0xDA):
            return None
        if marker == 0x01 or 0xD0 <= marker <= 0xD7:
            continue
        seg_len_b = f.read(2)
        if len(seg_len_b) < 2:
            return None
        seg_len = struct.unpack(">H", seg_len_b)[0]
        if seg_len < 2:
            return None
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            sof = f.read(5)
            if len(sof) < 5:
                return None
            h, w = struct.unpack(">HH", sof[1:5])
            if w > 0 and h > 0:
                return (h, w) if orientation in (5, 6, 7, 8) else (w, h)
            return None
        if marker == 0xE1 and seg_len <= 65535:
            payload = f.read(seg_len - 2)
            if payload.startswith(b"Exif\x00\x00"):
                orientation = _parse_exif_orientation(payload)
        else:
            f.seek(seg_len - 2, os.SEEK_CUR)
    return None


def _parse_isobmff_ispe(data: bytes) -> tuple[int, int] | None:
    """Extract primary dimensions from AVIF/HEIF `ispe` box (taking largest extent)."""
    best: tuple[int, int] | None = None
    best_area = 0
    idx = 0
    end = len(data)
    while idx < end:
        pos = data.find(b"ispe", idx)
        if pos < 4 or pos + 16 > end:
            break
        box_size = struct.unpack(">I", data[pos - 4 : pos])[0]
        if box_size == 20:
            w, h = struct.unpack(">II", data[pos + 8 : pos + 16])
            if 0 < w <= 65536 and 0 < h <= 65536 and w * h > best_area:
                best = (w, h)
                best_area = w * h
        idx = pos + 4
    return best


def read_dimensions_fast(path: str) -> tuple[int, int] | None:
    """Read image (width, height) from binary headers without decoding pixel data."""
    try:
        with open(path, "rb") as f:
            head = f.read(32)
            if len(head) < 10:
                return None

            # PNG
            if head.startswith(b"\x89PNG\r\n\x1a\n") and len(head) >= 24 and head[12:16] == b"IHDR":
                w, h = struct.unpack(">II", head[16:24])
                return (w, h) if w > 0 and h > 0 else None

            # GIF
            if head[:6] in (b"GIF87a", b"GIF89a"):
                w, h = struct.unpack("<HH", head[6:10])
                return (w, h) if w > 0 and h > 0 else None

            # BMP
            if head[:2] == b"BM" and len(head) >= 26:
                dib_size = struct.unpack("<I", head[14:18])[0]
                if dib_size == 12:
                    w, h = struct.unpack("<HH", head[18:22])
                elif dib_size >= 40:
                    w, h = struct.unpack("<ii", head[18:26])
                    h = abs(h)
                else:
                    return None
                return (w, h) if w > 0 and h > 0 else None

            # WebP
            if head[:4] == b"RIFF" and head[8:12] == b"WEBP" and len(head) >= 30:
                chunk = head[12:16]
                if chunk == b"VP8X":
                    w = 1 + int.from_bytes(head[24:27], "little")
                    h = 1 + int.from_bytes(head[27:30], "little")
                    return (w, h)
                if chunk == b"VP8 " and head[23:26] == b"\x9d\x01\x2a":
                    w = struct.unpack("<H", head[26:28])[0] & 0x3FFF
                    h = struct.unpack("<H", head[28:30])[0] & 0x3FFF
                    return (w, h) if w > 0 and h > 0 else None
                if chunk == b"VP8L" and head[20] == 0x2F:
                    bits = struct.unpack("<I", head[21:25])[0]
                    w = (bits & 0x3FFF) + 1
                    h = ((bits >> 14) & 0x3FFF) + 1
                    return (w, h)

            # JPEG
            if head[:2] == b"\xff\xd8":
                return _parse_jpeg_dims(f)

            # AVIF / HEIF (ISO BMFF)
            if len(head) >= 12 and head[4:8] == b"ftyp" and head[8:12] in (
                b"avif", b"avis", b"mif1", b"msf1", b"heic", b"heix",
            ):
                rest = f.read(16384)
                return _parse_isobmff_ispe(head + rest)
    except OSError:
        return None
    return None


def read_dimensions_fallback(path: str, tools: dict[str, str | None]) -> tuple[int, int] | None:
    """Fallback dimension reader for JXL or unusual files (results are cached in meta.json)."""
    import re
    import subprocess

    if tools["vipsheader"]:
        env = dict(os.environ, VIPS_WARNING="0")
        try:
            r = subprocess.run(
                [tools["vipsheader"], "-f", "width", "-f", "height", path + "[]"],
                env=env, capture_output=True, text=True, timeout=5,
            )
            if r.returncode == 0:
                parts = r.stdout.split()
                if len(parts) >= 2:
                    w, h = int(parts[0]), int(parts[1])
                    if w > 0 and h > 0:
                        return (w, h)
        except (OSError, ValueError, subprocess.SubprocessError):
            pass

    if tools["ffprobe"]:
        try:
            r = subprocess.run(
                [tools["ffprobe"], "-v", "error", "-select_streams", "v:0",
                 "-show_entries", "stream=width,height", "-of", "csv=s= :p=0", path],
                capture_output=True, text=True, timeout=5,
            )
            if r.returncode == 0:
                parts = r.stdout.split()
                if len(parts) >= 2:
                    w, h = int(parts[0]), int(parts[1])
                    if w > 0 and h > 0:
                        return (w, h)
        except (OSError, ValueError, subprocess.SubprocessError):
            pass

    if tools["file"]:
        try:
            r = subprocess.run(
                [tools["file"], "-b", path], capture_output=True, text=True, timeout=5,
            )
            if r.returncode == 0:
                m = re.search(r",\s*(\d{2,5})\s*x\s*(\d{2,5})(?:,|\s|$)", r.stdout)
                if m:
                    return (int(m.group(1)), int(m.group(2)))
        except (OSError, ValueError, subprocess.SubprocessError):
            pass

    return None


def load_meta(cache_dir: str) -> dict[str, str]:
    meta_path = os.path.join(cache_dir, "meta.json")
    try:
        with open(meta_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            return {k: v for k, v in data.items() if isinstance(k, str) and isinstance(v, str)}
    except (OSError, ValueError, TypeError):
        pass
    return {}


def save_meta(cache_dir: str, meta: dict[str, str]) -> None:
    try:
        os.makedirs(cache_dir, exist_ok=True)
        tmp = os.path.join(cache_dir, f".meta.{os.getpid()}.tmp")
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(meta, f, separators=(",", ":"))
        os.replace(tmp, os.path.join(cache_dir, "meta.json"))
    except OSError:
        pass


def cmd_scan(root_dir: str, cache_dir: str) -> int:
    root_dir = expand_dir(root_dir)
    if not os.path.isdir(root_dir):
        return 0

    cache_dir = expand_dir(cache_dir) if cache_dir else default_cache_dir()
    images = find_images(root_dir)

    meta = load_meta(cache_dir)
    meta_dirty = False

    existing_thumbs: set[str] = set()
    stale_files: list[str] = []
    now = time.time()
    if os.path.isdir(cache_dir):
        try:
            with os.scandir(cache_dir) as it:
                for entry in it:
                    name = entry.name
                    if name.startswith(".tmp."):
                        try:
                            if now - entry.stat().st_mtime > 60:
                                stale_files.append(entry.path)
                        except OSError:
                            pass
                    elif name.endswith(".jpg"):
                        existing_thumbs.add(name)
        except OSError:
            pass

    tools: dict[str, str | None] | None = None

    active_keys: set[str] = set()
    out_lines: list[str] = []

    for path in images:
        try:
            st = os.stat(path)
        except OSError:
            continue
        size = st.st_size
        key = make_key(path, st.st_mtime_ns, size)
        active_keys.add(key)

        dim_str = meta.get(key)
        if dim_str is None:
            dims = read_dimensions_fast(path)
            if dims is None:
                if tools is None:
                    import shutil

                    tools = {
                        "vipsheader": shutil.which("vipsheader"),
                        "ffprobe": shutil.which("ffprobe"),
                        "file": shutil.which("file"),
                    }
                dims = read_dimensions_fallback(path, tools)
            dim_str = f"{dims[0]} {dims[1]}" if dims else ""
            meta[key] = dim_str
            meta_dirty = True

        thumb_name = f"{key}.jpg"
        thumb_path = os.path.join(cache_dir, thumb_name) if thumb_name in existing_thumbs else ""
        out_lines.append(f"{path}\t{size}\t{dim_str}\t{thumb_path}\n")

    sys.stdout.write("".join(out_lines))
    sys.stdout.flush()

    # Prune thumbnails and metadata entries for deleted/modified wallpapers.
    for name in existing_thumbs:
        if name[:-4] not in active_keys:
            stale_files.append(os.path.join(cache_dir, name))
    for p in stale_files:
        try:
            os.unlink(p)
        except OSError:
            pass

    pruned_meta = {k: v for k, v in meta.items() if k in active_keys}
    if meta_dirty or len(pruned_meta) != len(meta):
        save_meta(cache_dir, pruned_meta)

    return 0


def generate_thumbnail(
    src: str,
    dst: str,
    key: str,
    cache_dir: str,
    backends: dict[str, str | None],
    vips_threads: int,
) -> bool:
    import subprocess
    import threading

    tmp = os.path.join(cache_dir, f".tmp.{os.getpid()}.{threading.get_ident()}.{key}.jpg")
    env = dict(os.environ, VIPS_WARNING="0")
    try:
        ok = False
        if backends["vips"]:
            r = subprocess.run(
                [
                    backends["vips"], "thumbnail",
                    f"--vips-concurrency={vips_threads}",
                    src + "[]",
                    f"{tmp}[Q=84,optimize_coding,strip]",
                    str(THUMB_MAX), "--height", str(THUMB_MAX), "--size", "down",
                ],
                env=env, capture_output=True, timeout=30,
            )
            ok = r.returncode == 0 and os.path.isfile(tmp) and os.path.getsize(tmp) > 0

        if not ok and backends["magick"]:
            r = subprocess.run(
                [
                    backends["magick"], src + "[0]",
                    "-auto-orient", "-thumbnail", f"{THUMB_MAX}x{THUMB_MAX}>",
                    "-background", "#0d0e11", "-flatten",
                    "-strip", "-quality", "84", tmp,
                ],
                capture_output=True, timeout=30,
            )
            ok = r.returncode == 0 and os.path.isfile(tmp) and os.path.getsize(tmp) > 0

        if not ok and backends["ffmpeg"]:
            vf = (
                f"scale='min({THUMB_MAX},iw)':'min({THUMB_MAX},ih)'"
                ":force_original_aspect_ratio=decrease,format=yuvj420p"
            )
            r = subprocess.run(
                [
                    backends["ffmpeg"], "-hide_banner", "-loglevel", "error", "-y",
                    "-i", src, "-frames:v", "1", "-vf", vf, "-q:v", "4", tmp,
                ],
                capture_output=True, timeout=30,
            )
            ok = r.returncode == 0 and os.path.isfile(tmp) and os.path.getsize(tmp) > 0

        if ok:
            os.replace(tmp, dst)
            return True
    except (OSError, subprocess.SubprocessError):
        pass
    finally:
        if os.path.exists(tmp):
            try:
                os.unlink(tmp)
            except OSError:
                pass
    return False


def cmd_thumbs(root_dir: str, cache_dir: str, focus_path: str) -> int:
    from concurrent.futures import ThreadPoolExecutor, as_completed
    import shutil

    root_dir = expand_dir(root_dir)
    if not os.path.isdir(root_dir):
        return 0

    cache_dir = expand_dir(cache_dir) if cache_dir else default_cache_dir()
    os.makedirs(cache_dir, exist_ok=True)

    backends = {
        "vips": shutil.which("vips"),
        "magick": shutil.which("magick"),
        "ffmpeg": shutil.which("ffmpeg"),
    }
    if not any(backends.values()):
        return 0

    images = find_images(root_dir)
    if not images:
        return 0

    focus_idx = 0
    if focus_path:
        try:
            focus_idx = images.index(focus_path)
        except ValueError:
            focus_idx = 0

    existing: set[str] = set()
    try:
        with os.scandir(cache_dir) as it:
            for entry in it:
                if entry.name.endswith(".jpg"):
                    existing.add(entry.name)
    except OSError:
        pass

    entries: list[tuple[str, str, str] | None] = []
    for path in images:
        try:
            st = os.stat(path)
        except OSError:
            entries.append(None)
            continue
        key = make_key(path, st.st_mtime_ns, st.st_size)
        thumb_name = f"{key}.jpg"
        if thumb_name in existing:
            entries.append(None)
        else:
            entries.append((path, os.path.join(cache_dir, thumb_name), key))

    # Reorder across the full circular carousel index space, then filter to missing ones.
    n = len(entries)
    ordered_missing: list[tuple[str, str, str]] = []
    seen: set[int] = set()
    for d in range(n):
        for cand in ((focus_idx + d) % n, (focus_idx - d) % n):
            if cand not in seen:
                seen.add(cand)
                item = entries[cand]
                if item is not None:
                    ordered_missing.append(item)

    if not ordered_missing:
        return 0

    cpus = os.cpu_count() or 2
    if backends["vips"]:
        workers = max(1, min(4, cpus // 2 or 1))
        vips_threads = max(1, min(2, cpus // workers))
    else:
        workers = max(1, min(6, cpus))
        vips_threads = 1

    def run_job(item: tuple[str, str, str]) -> tuple[str, str] | None:
        src, dst, key = item
        if generate_thumbnail(src, dst, key, cache_dir, backends, vips_threads):
            return (src, dst)
        return None

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futures = [pool.submit(run_job, item) for item in ordered_missing]
        for fut in as_completed(futures):
            res = fut.result()
            if res is not None:
                sys.stdout.write(f"{res[0]}\t{res[1]}\n")
                sys.stdout.flush()

    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        return 0
    cmd = argv[1]
    if cmd == "scan":
        if len(argv) < 3:
            return 0
        return cmd_scan(argv[2], argv[3] if len(argv) > 3 else "")
    if cmd == "thumbs":
        if len(argv) < 3:
            return 0
        return cmd_thumbs(
            argv[2],
            argv[3] if len(argv) > 3 else "",
            argv[4] if len(argv) > 4 else "",
        )
    # Backwards-compatible invocation: wallpapers.py <dir> [cache_dir]
    return cmd_scan(argv[1], argv[2] if len(argv) > 2 else "")


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
