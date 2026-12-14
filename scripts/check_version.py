#!/usr/bin/env python3
"""Check that every file declaring the release version agrees with it.

The apps and the web forest carry the version in several files with no single
source to derive it from. release.yml runs this against the pushed tag so a
release cannot ship with one of them stale; run it locally before tagging:

    python3 scripts/check_version.py 1.23.0

With no argument it checks the other sites against web/package.json, which is
how pre-commit and ci.yml keep them in step between releases.

Between releases develop carries the next version with a -dev suffix, such as
2.1.0-dev, in the files the apps and the forest are built from (BUILD_SITES).
The files that name the published release (RELEASE_SITES) stay at that release
and must agree with each other. A tag never matches a -dev version.
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# (file, regex whose first group is the declared version)
BUILD_SITES = [
    ("web/package.json", r'^  "version": "([^"]+)"'),
    ("web/package-lock.json", r'^  "version": "([^"]+)"'),
    ("web/package-lock.json", r'^      "version": "([^"]+)"'),
    ("app/ios/project.yml", r'MARKETING_VERSION: "([^"]+)"'),
    ("app/macos/project.yml", r'MARKETING_VERSION: "([^"]+)"'),
    (
        "app/GutenbergKGKit/Sources/KnowledgePressUI/AppVersion.swift",
        r'static let fallback = "([^"]+)"',
    ),
]
RELEASE_SITES = [
    ("CITATION.cff", r'^version: "([^"]+)"'),
    ("README.md", r"badge/version-([0-9][^-]*)-"),
    ("README.md", r"\(Version ([^)]+)\) \[Software\]"),
    ("README.md", r"version\s+= \{([^}]+)\}"),
    ("CHANGELOG.md", r"^## \[([0-9][^\]]*)\] - "),
    ("release-notes.md", r"^# Release Notes -- v(\S+)"),
    # The copy the apps show once after an update (WhatsNew.swift).
    (
        "app/GutenbergKGKit/Sources/KnowledgePressUI/Resources/ReleaseNotes.md",
        r"^# Release Notes -- v(\S+)",
    ),
]
SITES = BUILD_SITES + RELEASE_SITES


def check(version: str, sites: list[tuple[str, str]] = SITES) -> list[str]:
    """Return one message per site that does not declare ``version``.

    :param version: The expected version, without a leading ``v``.
    :param sites: The sites to check.
    :return: Mismatch messages; empty when every site agrees.
    """
    problems = []
    for rel, pattern in sites:
        path = ROOT / rel
        if not path.exists():
            problems.append(f"{rel}: missing")
            continue
        match = re.search(pattern, path.read_text(), re.M)
        if match is None:
            problems.append(f"{rel}: no version found for /{pattern}/")
        elif match.group(1) != version:
            problems.append(f"{rel}: {match.group(1)} (want {version})")
    return problems


def main() -> int:
    if len(sys.argv) > 2:
        print("usage: check_version.py [X.Y.Z]", file=sys.stderr)
        return 2
    if len(sys.argv) == 2:
        version = sys.argv[1].removeprefix("v")
    else:
        version = json.loads((ROOT / "web/package.json").read_text())["version"]
    if len(sys.argv) == 1 and version.endswith("-dev"):
        changelog = (ROOT / "CHANGELOG.md").read_text()
        released = re.search(r"^## \[([0-9][^\]]*)\] - ", changelog, re.M).group(1)
        problems = check(version, BUILD_SITES) + check(released, RELEASE_SITES)
        summary = (
            f"{len(BUILD_SITES)} build sites declare {version}, "
            f"{len(RELEASE_SITES)} release sites declare {released}"
        )
    else:
        problems = check(version)
        summary = f"all {len(SITES)} version sites declare {version}"
    for p in problems:
        print(f"version mismatch: {p}", file=sys.stderr)
    if not problems:
        print(summary)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
