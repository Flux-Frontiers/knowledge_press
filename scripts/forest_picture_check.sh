#!/usr/bin/env bash
# © 2026 Eric G. Suchanek, PhD -- Flux-Frontiers -- SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
# The Knowledge Press. Not redistributable; see app/LICENSE.
#
# Checks that this checkout draws the Metal forest as BASE does, on this Mac's GPU, for
# `make forest-picture-check`. It builds Forest Viewer from BASE in a temporary worktree and
# from this checkout, renders the same export at Best, Balanced and Fast, and compares the
# pictures with forest_picture_diff.swift. BASE renders twice, so its noise is shown too.
#
#   scripts/forest_picture_check.sh EXPORT_DIR BASE OUT_DIR
#
# The pictures and logs stay in OUT_DIR. Exits 1 when a picture differs from BASE's or a
# render fails. It uses the GPU for about a minute; close anything heavy first.

set -euo pipefail

export_dir=$1 base=$2 out=$3
root=$(git rev-parse --show-toplevel)
product=build/Build/Products/Release/ForestViewer.app/Contents/MacOS/ForestViewer

test -f "$export_dir/manifest.json" || { echo "No export in $export_dir -- run 'make mac-stage-native' first."; exit 1; }
command -v xcodegen >/dev/null || { echo "xcodegen not found -- brew install xcodegen"; exit 1; }
export_dir=$(cd "$export_dir" && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)

worktree=$(mktemp -d "${TMPDIR:-/tmp}/forest-base.XXXXXX")
trap 'git -C "$root" worktree remove --force "$worktree" >/dev/null 2>&1 || true' EXIT
git -C "$root" worktree add --quiet --detach "$worktree" "$base"
echo "Base: $base at $(git -C "$worktree" log --oneline -1)"

build() {
    (cd "$1/app/ForestViewer" && xcodegen generate --quiet \
        && xcodebuild -project ForestViewer.xcodeproj -scheme ForestViewer -configuration Release \
            -derivedDataPath build CODE_SIGNING_ALLOWED=NO build -quiet)
}
echo "Building Forest Viewer from $base and from this checkout ..."
build "$worktree"
build "$root"

# A hung GPU frame must not hold the Mac: each render gets 30 seconds.
render() {
    local viewer=$1 quality=$2 name=$3
    if ! perl -e 'alarm 30; exec @ARGV' "$viewer" "$export_dir" --quality "$quality" --size 1920 1080 --frames 8 \
        --snapshot "$out/$name.png" >"$out/$name.log" 2>&1; then
        echo "$name: render failed, see $out/$name.log"
        exit 1
    fi
    echo "$name: $(grep -o 'GPU [0-9.]* ms median' "$out/$name.log" || echo 'no GPU time')"
}

failed=0
for quality in best balanced fast; do
    render "$worktree/app/ForestViewer/$product" "$quality" "$quality-base"
    render "$worktree/app/ForestViewer/$product" "$quality" "$quality-base-again"
    render "$root/app/ForestViewer/$product" "$quality" "$quality-head"
    echo "$quality, base against itself: $(swift "$root/scripts/forest_picture_diff.swift" "$out/$quality-base.png" "$out/$quality-base-again.png" || true)"
    if result=$(swift "$root/scripts/forest_picture_diff.swift" "$out/$quality-base.png" "$out/$quality-head.png"); then
        echo "$quality, base against this checkout: $result"
    else
        echo "$quality, base against this checkout: $result -- DIFFERS"
        failed=1
    fi
done

if [ "$failed" = 1 ]; then
    echo "The picture changed. Compare the PNGs in $out."
    exit 1
fi
echo "Same picture as $base at every level. PNGs and logs: $out"
