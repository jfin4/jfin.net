#!/bin/sh
# Builds the site and copies it to the server.
#
#   ./deploy.sh              deploys the site
#   ./deploy.sh --dry-run    lists what would change on the server
#
# Files on the server that are not part of the site are DELETED.

set -eu

case "$*" in
    ""|--dry-run) ;;
    *) echo "usage: ./deploy.sh [--dry-run]" >&2; exit 1 ;;
esac

cd "$(dirname "$0")"

# The site must match the main branch on GitHub, so that "Suggest an Edit"
# shows readers the same text as the page. Git prints only this line if nothing
# is uncommitted, unpushed, or unpulled.
git fetch --quiet origin main
if [ "$(git status --porcelain --branch)" != "## main...origin/main" ]; then
    echo "error: this does not match main on GitHub; commit, push, or pull" >&2
    git status --short --branch >&2
    exit 1
fi

./build.lua

# Every build makes new files, so compare contents (--checksum), not dates.
# --delete-after removes old files only once the new ones are in place.
# "server" is an SSH alias.
rsync --recursive --checksum --delete-after --chmod=D755,F644 \
    --itemize-changes "$@" public/ server:/var/www/htdocs/jfin.net/
