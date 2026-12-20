#!/bin/sh
# Builds the site and copies it to the server.
#
#   ./deploy.sh              deploys
#   ./deploy.sh --dry-run    lists what would change on the server, and stops
#
# Files on the server that are not part of the site are DELETED.

set -eu

live=server:/var/www/htdocs/jfin/jfin.net/  # "server" is an SSH alias

cd "$(dirname "$0")"

# The site must match the main branch on GitHub, so that "Suggest an edit"
# shows readers the same text as the page.
if [ -n "$(git status --porcelain --untracked-files=normal)" ]; then
    echo "error: there are uncommitted changes" >&2
    exit 1
fi
git fetch --quiet origin main
if [ "$(git rev-parse HEAD)" != "$(git rev-parse FETCH_HEAD)" ]; then
    echo "error: this is not the same commit as main on GitHub; push or pull" >&2
    exit 1
fi

pandoc-lua build.lua

# Every build makes new files, so compare contents (--checksum), not dates.
# --delete-after removes old files only once the new ones are in place.
rsync --recursive --checksum --delete-after --chmod=D755,F644 \
    --itemize-changes "$@" staging/ "$live"
