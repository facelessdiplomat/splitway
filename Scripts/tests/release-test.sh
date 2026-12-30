#!/usr/bin/env bash
set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$repository_root/Scripts/lib/github-release.sh"

draft='{"isDraft":true,"isPrerelease":false,"tagName":"v1.2","targetCommitish":"abc","assets":[]}'
ready="$(jq '.assets = [{"name":"appcast.xml"},{"name":"Splitway.dmg"},{"name":"Splitway.dmg.sha256"}]' <<<"$draft")"

matches_release_draft "$draft" v1.2 abc
matches_release_draft "$ready" v1.2 abc Splitway.dmg Splitway.dmg.sha256 appcast.xml

reject_draft() {
    if matches_release_draft "$@"; then
        printf 'Unexpected release draft match\n' >&2
        exit 1
    fi
}

reject_draft "$(jq '.isDraft = false' <<<"$draft")" v1.2 abc
reject_draft "$(jq '.isPrerelease = true' <<<"$draft")" v1.2 abc
reject_draft "$draft" v1.3 abc
reject_draft "$draft" v1.2 xyz
reject_draft "$ready" v1.2 abc
reject_draft "$draft" v1.2 abc Splitway.dmg Splitway.dmg.sha256 appcast.xml
reject_draft "$ready" v1.2 abc Splitway.dmg appcast.xml

if ! matches_update_public_key expected expected; then
    printf 'A matching update key was rejected\n' >&2
    exit 1
fi
if matches_update_public_key expected previous || matches_update_public_key '' ''; then
    printf 'A missing or mismatched update key was accepted\n' >&2
    exit 1
fi

printf 'Release checks passed\n'
