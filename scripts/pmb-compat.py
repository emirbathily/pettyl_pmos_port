#!/usr/bin/env python3
"""Compatibility wrapper around pmbootstrap's CLI.

Alpine Edge's apk-tools splits `provides` (`p:`) lines in APKINDEX that exceed
32 KiB (e.g. `ocaml-compiler-libs`) across multiple `p:` lines within the same
package block. pmbootstrap 3.12.x raises:
    RuntimeError: Key provides specified twice in block: ...

This wrapper coalesces multiple `p:` lines in a block into one space-separated
`p:` line and delegates everything else untouched to the original
`ApkPackage.from_apkindex_block` and `pmb.main()`.
Set PMB_NO_COMPAT=1 in the calling shell to invoke `pmbootstrap` directly.
"""

from __future__ import annotations

import os
import sys

from pmb import main as pmb_main
from pmb.core.apk_package import ApkPackage

_orig_from_apkindex_block = ApkPackage.from_apkindex_block.__func__


def _coalesce_provides(block_lines: list[str]) -> list[str]:
    merged: list[str] = []
    provides_parts: list[str] = []
    provides_idx: int | None = None

    for line in block_lines:
        if line.startswith("p:"):
            val = line[2:]
            if val:
                provides_parts.append(val)
            if provides_idx is None:
                provides_idx = len(merged)
                merged.append("")
        else:
            merged.append(line)

    if provides_idx is not None:
        merged[provides_idx] = "p:" + " ".join(provides_parts)

    return merged


@classmethod  # type: ignore[misc]
def _compat_from_apkindex_block(cls: type[ApkPackage], block_lines: list[str]) -> ApkPackage:
    return _orig_from_apkindex_block(cls, _coalesce_provides(block_lines))


if __name__ == "__main__":
    if os.environ.get("PMB_NO_COMPAT") != "1":
        ApkPackage.from_apkindex_block = _compat_from_apkindex_block  # type: ignore[method-assign]
    sys.argv[0] = "pmbootstrap"
    sys.exit(pmb_main())
