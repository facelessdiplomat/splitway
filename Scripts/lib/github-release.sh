#!/usr/bin/env bash

matches_release_draft() {
    local release="$1" tag="$2" commit="$3"
    shift 3
    jq -e --arg tag "$tag" --arg commit "$commit" --args '
        .isDraft == true and .isPrerelease == false and
        .tagName == $tag and .targetCommitish == $commit and
        (.assets | map(.name) | sort) == ($ARGS.positional | sort)
    ' "$@" <<<"$release" >/dev/null
}

release_metadata() {
    gh release view "$1" --json isDraft,isPrerelease,tagName,targetCommitish,assets
}

matches_update_public_key() {
    [[ -n "$1" && "$1" == "$2" ]]
}
