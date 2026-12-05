# -*- coding: utf-8 -*-
import io
import os
import shutil
import subprocess
import sys
import tarfile


def _safe_extract(tar, out_dir):
    """Extract tar members safely while preventing path traversal & symlink escape (Python 3.9–3.14+)."""
    abs_out = os.path.abspath(out_dir)
    for member in tar.getmembers():
        member_path = os.path.abspath(os.path.join(abs_out, member.name))
        if not (member_path == abs_out or member_path.startswith(abs_out + os.sep)):
            raise ValueError(f"Unsafe tar member path rejected: {member.name}")
        if member.issym() or member.islnk():
            target = os.path.abspath(
                os.path.join(os.path.dirname(member_path) if member.issym() else abs_out, member.linkname)
            )
            if not (target == abs_out or target.startswith(abs_out + os.sep)):
                raise ValueError(f"Unsafe tar link target rejected: {member.name} -> {member.linkname}")
    try:
        tar.extractall(out_dir, filter="data")
    except TypeError:
        tar.extractall(out_dir)


def _decompress_zst(data):
    """Decompress zstd payload via stdlib/module or zstd CLI."""
    try:
        import zstandard  # type: ignore
        return zstandard.ZstdDecompressor().decompress(data)
    except Exception:
        pass
    zstd_bin = shutil.which("zstd")
    if zstd_bin:
        proc = subprocess.run([zstd_bin, "-d", "-q", "-c"], input=data, capture_output=True, check=True)
        return proc.stdout
    raise RuntimeError("data.tar.zst encountered but neither zstandard nor zstd CLI is available")


def extract_deb(deb_path, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    extracted_data = False

    with open(deb_path, "rb") as f:
        magic = f.read(8)
        if magic != b"!<arch>\n":
            raise ValueError(f"Not a valid ar/.deb archive: {deb_path}")

        while True:
            header = f.read(60)
            if len(header) < 60:
                break
            name = header[:16].decode("latin1").strip().rstrip("/")
            size = int(header[48:58].decode("latin1").strip())
            if name.startswith("data.tar"):
                data = f.read(size)
                if len(data) != size:
                    raise EOFError(f"Truncated {name} inside {deb_path}")
                if name.endswith(".zst"):
                    try:
                        with tarfile.open(fileobj=io.BytesIO(data), mode="r:*") as tar:
                            _safe_extract(tar, out_dir)
                    except tarfile.ReadError:
                        raw_tar = _decompress_zst(data)
                        with tarfile.open(fileobj=io.BytesIO(raw_tar), mode="r:") as tar:
                            _safe_extract(tar, out_dir)
                else:
                    with tarfile.open(fileobj=io.BytesIO(data), mode="r:*") as tar:
                        _safe_extract(tar, out_dir)
                extracted_data = True
                break
            f.seek(size + (size % 2), 1)

    if not extracted_data:
        raise RuntimeError(f"No data.tar.* member found in {deb_path}")

    print(f"Extracted {deb_path} into {out_dir}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(f"Usage: {sys.argv[0]} <deb_path> <out_dir>")
    extract_deb(sys.argv[1], sys.argv[2])
