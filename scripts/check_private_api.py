#!/usr/bin/env python3
"""Check that a built app holds none of the debug-only private WebKit calls.

A Mac debug build can lift WebKit's 60 fps cap (`ForestHost.liftFrameRateCap`,
app/RUNBOOK.md section 7). WebKit has no public setting for that, so the switch
calls private API, which the App Store does not allow. The code sits inside
`#if DEBUG && os(macOS)`, so a release build should hold none of it. This
proves it for the build in hand: it reads every Mach-O binary under the given
paths and fails if one holds a name from FORBIDDEN.

`make ios-archive` and `make mac-archive` run it on the archive they made, and
`make ios-upload` and `make mac-upload` run it again before anything is sent.

Usage: check_private_api.py PATH [PATH ...]
A path is an .xcarchive, an .app, a folder, or one binary. Exits 0 when clean,
1 when a name is found, 2 when no binary was found to check.
"""

from __future__ import annotations

import sys
from pathlib import Path

# Each is longer than 15 bytes: Swift stores shorter literals inline, where a
# byte search would not find them.
FORBIDDEN = {
    b"_setEnabled:forFeature:": "private WKPreferences method",
    b"PreferPageRenderingUpdatesNear60FPSEnabled": "WebKit feature flag",
    b"ForestFullFrameRate": "the debug switch's own key, so its code was compiled in",
}

# Thin and universal Mach-O files, either byte order.
MACHO_MAGIC = frozenset(
    bytes.fromhex(h)
    for h in (
        "feedface",
        "feedfacf",
        "cefaedfe",
        "cffaedfe",
        "cafebabe",
        "bebafeca",
        "cafebabf",
        "bfbafeca",
    )
)


def binaries(path: Path) -> list[Path]:
    """List the Mach-O files a path holds.

    :param path: An .xcarchive, an .app, a folder, or one file.
    :returns: Every Mach-O file under it. For an archive, only what ships
        (`Products`), not the debug symbols beside it.
    """
    if path.is_dir() and path.suffix == ".xcarchive" and (path / "Products").is_dir():
        path = path / "Products"
    files = (
        [path]
        if path.is_file()
        else (p for p in path.rglob("*") if p.is_file() and not p.is_symlink())
    )
    found = []
    for file in files:
        with file.open("rb") as handle:
            if handle.read(4) in MACHO_MAGIC:
                found.append(file)
    return sorted(found)


def findings(binary: Path) -> list[str]:
    """Name the forbidden strings a binary holds.

    :param binary: A Mach-O file.
    :returns: One line per forbidden name found, empty when clean.
    """
    data = binary.read_bytes()
    return [
        f"{name.decode()} ({why})" for name, why in FORBIDDEN.items() if name in data
    ]


def main(argv: list[str]) -> int:
    """Check each path and report.

    :param argv: The paths to check.
    :returns: The exit code: 0 clean, 1 a name found, 2 nothing to check.
    """
    if not argv:
        print("usage: check_private_api.py PATH [PATH ...]", file=sys.stderr)
        return 2
    checked = 0
    bad = 0
    for arg in argv:
        path = Path(arg)
        if not path.exists():
            print(f"check_private_api: {path} does not exist", file=sys.stderr)
            return 2
        for binary in binaries(path):
            checked += 1
            for line in findings(binary):
                bad += 1
                print(f"check_private_api: {binary}: holds {line}", file=sys.stderr)
    if checked == 0:
        print(
            f"check_private_api: no Mach-O binary under {', '.join(argv)}",
            file=sys.stderr,
        )
        return 2
    if bad:
        print(
            "check_private_api: FAILED. This build must not go to the App Store.",
            file=sys.stderr,
        )
        return 1
    print(f"check_private_api: OK, {checked} binaries hold no private WebKit names")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
