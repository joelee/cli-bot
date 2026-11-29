#!/usr/bin/env bash
# Decides whether a pushed version tag may be released, and fails, naming
# every reason, when it may not. The Release workflow runs this first on
# every `v*` tag; nothing is built or published unless it passes.
#
# A tag is released only when all of these hold:
#   - scripts/check-release-tag.sh passes: the tag is `v` plus the crate
#     version, and CHANGELOG.md, docs/release/<tag>.md and README.md are
#     final;
#   - it is an annotated tag carrying a signature. Inside GitHub Actions the
#     signature must also be one GitHub has verified against the signer's
#     account, which a bare signature block does not prove;
#   - the commit it points at is on origin/main, so only code that went
#     through a reviewed pull request is released.
#
# Prints `tag=<vX.Y.Z>` and appends it to $GITHUB_OUTPUT when that is set.
#
# Usage: scripts/release-gate.sh <tag> [path/to/Cargo.toml]
set -euo pipefail

tag="${1:-}"
manifest="${2:-Cargo.toml}"
if [ -z "$tag" ]; then
    echo "usage: release-gate.sh <tag> [path/to/Cargo.toml]" >&2
    exit 2
fi
root="$(cd "$(dirname "$manifest")" && pwd)"

# Every problem is reported before giving up.
problems=0
fail() {
    echo "error: $*" >&2
    problems=1
}

if ! "$root/scripts/check-release-tag.sh" "$tag" "$manifest"; then
    problems=1
fi

# Asked of the repository this runs in, not of wherever the manifest sits.
kind="$(git cat-file -t "refs/tags/$tag" 2>/dev/null || true)"
if [ -z "$kind" ]; then
    fail "there is no tag $tag in this repository"
elif [ "$kind" != tag ]; then
    fail "$tag is not an annotated tag; create it signed with: git tag -s $tag -m \"cli-bot $tag\""
elif ! git cat-file tag "refs/tags/$tag" | grep -Eq -- '^-----BEGIN (PGP|SSH) SIGNATURE-----$'; then
    fail "$tag is not signed; delete it and create it again with: git tag -s $tag -m \"cli-bot $tag\""
elif [ -n "${GITHUB_ACTIONS:-}" ]; then
    object="$(git rev-parse "refs/tags/$tag")"
    verified="$(gh api "repos/$GITHUB_REPOSITORY/git/tags/$object" \
        --jq '.verification.verified, .verification.reason' 2>/dev/null || true)"
    if [ "$(printf '%s\n' "$verified" | head -n 1)" != true ]; then
        reason="$(printf '%s\n' "$verified" | sed -n 2p)"
        fail "GitHub does not verify the signature on $tag (${reason:-no answer}); is the signing key on the tagger's GitHub account?"
    fi
fi

if ! git rev-parse -q --verify "origin/main^{commit}" >/dev/null; then
    fail "origin/main is not available to check $tag against; fetch it first"
elif ! git merge-base --is-ancestor "refs/tags/$tag^{commit}" origin/main 2>/dev/null; then
    fail "$tag does not point at a commit on main; tag the merge commit of the release pull request"
fi

if [ "$problems" -ne 0 ]; then
    echo "error: $tag will not be released" >&2
    exit 1
fi

echo "releasing $tag: signed, on main, and its release records are final"
printf 'tag=%s\n' "$tag"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf 'tag=%s\n' "$tag" >> "$GITHUB_OUTPUT"
fi
