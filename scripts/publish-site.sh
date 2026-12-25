#!/bin/bash
# Publishes site/ to emberkiln.prathamesh.dev by pushing it to the gh-pages branch, which GitHub Pages serves.
set -euo pipefail
cd "$(dirname "$0")/.."
git diff --quiet HEAD -- site || { echo "publish-site: commit your changes to site/ first" >&2; exit 1; }
git push origin "$(git subtree split --prefix site HEAD)":refs/heads/gh-pages --force
echo "publish-site: pushed. The site updates in a minute or so."
