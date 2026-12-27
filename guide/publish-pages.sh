#!/bin/bash
# Put the interactive guide on GitHub Pages: guide/publish-pages.sh MEDIA_DIR
# Only the page goes to the gh-pages branch, as one commit without history, so Pages never carries the videos.
set -euo pipefail
cd "$(dirname "$0")/.."; media=${1:?name the folder that guide/media.sh filled}
site=$(mktemp -d); python3 guide/build.py --media "$media" --site "$site"
git -C "$site" init -q -b gh-pages; git -C "$site" add -A
git -C "$site" -c user.name="$(git log -1 --format=%an)" -c user.email="$(git log -1 --format=%ae)" commit -qm "docs: interactive guide"
git -C "$site" push -q --force "$(git remote get-url origin)" gh-pages
echo "published; GitHub needs a minute"
