#!/usr/bin/env bash
# The game's sign fonts for the viewer: Cormorant Garamond and Source Sans 3 (SIL Open Font
# License), the weights Signposts.tsx uses, from Fontsource's CDN into a cache. Nothing is
# installed system-wide; Signs.swift reads them from the cache.
set -euo pipefail
dir="$HOME/Library/Caches/knowledge_press/fonts"
mkdir -p "$dir"
for f in cormorant-garamond/latin-600-normal cormorant-garamond/latin-600-italic cormorant-garamond/latin-500-italic \
         source-sans-3/latin-600-normal source-sans-3/latin-400-normal; do
  family=${f%%/*}
  curl -sfL -o "$dir/$family-${f#*/}.ttf" "https://cdn.jsdelivr.net/fontsource/fonts/$family@latest/${f#*/}.ttf"
  echo "fetched $family-${f#*/}.ttf"
done
