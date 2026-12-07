#!/usr/bin/env bash
#
# install.sh - put the hooks in dev/githooks/ into this clone's hooks directory.
#
# Copies rather than links, and does not point core.hooksPath here:
#   - core.hooksPath would switch off the Git LFS hooks already in .git/hooks.
#   - A PR branch only carries dev/githooks/ once main is merged into it, so a link would dangle on
#     exactly the branches whose reports are cited, and git skips a missing hook without a word.
# Run it again after changing a hook.

set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOKS_DIR="$(git -C "$SRC_DIR" rev-parse --path-format=absolute --git-common-dir)/hooks"
mkdir -p "$HOOKS_DIR"

for src in "$SRC_DIR"/*; do
    name="$(basename "$src")"
    [[ "$name" == install.sh ]] && continue
    dst="$HOOKS_DIR/$name"
    # Never overwrite a hook that did not come from here (Git LFS installs its own).
    if [[ -e "$dst" ]] && ! grep -q 'Install with dev/githooks/install.sh' "$dst"; then
        echo "[ERROR] $dst exists and was not installed from dev/githooks/; leaving it alone." >&2
        exit 1
    fi
    install -m 755 "$src" "$dst"
    echo "[INFO] Installed $name -> $dst"
done
