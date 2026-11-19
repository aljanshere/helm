#!/bin/bash
# Fetches the grammars pinned in Packages/Grammars/grammars.pins into the git-ignored Sources/TreeSitter* and
# Sources/Grammars/Queries folders: generated parser, scanner, Swift header, license, and highlights.scm.
# A grammar whose files already match its pinned commit is skipped.
set -euo pipefail
cd "$(dirname "$0")/../Packages/Grammars"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

download() {
    local url=$1 file=$2 attempt
    for attempt in 1 2 3; do
        if curl -sSfL -o "$file" "$url" 2> "$work/curl.err"; then return 0; fi
        echo "fetch-grammars: warning: attempt $attempt failed for $url: $(cat "$work/curl.err")" >&2
        [ "$attempt" = 3 ] || sleep "$attempt"
    done
    echo "fetch-grammars: giving up on $url after 3 attempts: $(cat "$work/curl.err")" >&2
    exit 1
}

grep -v '^#' grammars.pins | while read -r repo tag commit sha256 target query src header; do
    out=Sources/$target
    highlights=Sources/Grammars/Queries/$query/highlights.scm
    if [ "$(cat "$out/.pin" 2> /dev/null)" = "$commit" ] && [ -f "$highlights" ]; then continue; fi
    url=https://codeload.github.com/$repo/tar.gz/$commit
    archive=$work/$target.tar.gz
    download "$url" "$archive"
    actual=$(shasum -a 256 "$archive" | cut -d ' ' -f 1)
    if [ "$actual" != "$sha256" ]; then
        echo "fetch-grammars: sha256 mismatch for $url ($repo $tag): expected $sha256, got $actual" >&2
        exit 1
    fi
    in=$work/$target
    mkdir -p "$in"
    tar -xzf "$archive" -C "$in" --strip-components 1
    rm -rf "$out"
    mkdir -p "$out/$src" "$out/$(dirname "$header")" "$(dirname "$highlights")"
    cp "$in/LICENSE" "$out/LICENSE"
    cp -R "$in/$src/tree_sitter" "$out/$src/"
    for file in parser.c scanner.c tag.h; do
        if [ -f "$in/$src/$file" ]; then cp "$in/$src/$file" "$out/$src/$file"; fi
    done
    cp "$in/$header" "$out/$header"
    if [ -d "$in/common" ]; then mkdir -p "$out/common" && cp "$in/common/scanner.h" "$out/common/"; fi
    cp "$in/queries/highlights.scm" "$highlights"
    echo "$commit" > "$out/.pin"
    echo "fetched $repo $tag"
done
