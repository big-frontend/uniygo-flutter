#!/usr/bin/env python3
"""Upload a local file or directory to Baidu Netdisk via bypy.

Usage:
    python upload_to_baidu.py <localpath> <remotepath>

Why not the bypy CLI directly:
- Baidu PCS slice upload (and rapidupload) has been unreliable, causing
  "Slice MD5 mismatch" / 31064 errors. Passing a very large slice size
  makes bypy use the non-sliced single-request upload path instead
  (same as the bypy CLI workaround `bypy -s 1T upload ...`).
- bypy 1.8.9's CLI does not propagate the upload result code (it exits 0
  even when upload fails), so this wrapper calls the Python API and exits
  non-zero on failure to let GitHub Actions fail properly.
"""

from __future__ import annotations

import sys

from bypy import ByPy, const


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(f"usage: {argv[0]} <localpath> <remotepath>", file=sys.stderr)
        return 2

    localpath, remotepath = argv[1], argv[2]
    try:
        # Larger than any release artifact: disables the broken sliced upload.
        bp = ByPy(slice_size=const.OneT, timeout=1800)
        result = bp.upload(localpath, remotepath)
    except Exception as exc:  # noqa: BLE001 - surface any error as non-zero exit
        print(f"Baidu Netdisk upload failed: {exc}", file=sys.stderr)
        return 1

    if result != const.ENoError:
        reason = const.ErrorExplanations.get(result, "unknown error")
        print(
            f"Baidu Netdisk upload failed: error {result} ({reason})",
            file=sys.stderr,
        )
        return 1

    print(f"Baidu Netdisk upload OK: {localpath} -> {remotepath}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
