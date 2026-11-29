# crates.io Release

A release starts from a signed version tag that the owner pushes onto the
merge commit of a release pull request. Merging alone releases nothing. The
`Release` GitHub workflow then checks the tag, builds the binaries, and
publishes once its `release` deployment is approved, never by hand from a
developer machine. This document walks the flow defined in `AGENTS.md`
§ Release workflow; see also [Homebrew](homebrew.md).

## Who does what

| Step | Who |
|---|---|
| Write the release records, final, in the feature branch | Agent, in the plan's documentation step |
| Review and approve the work | Owner |
| Push the branch and open the pull request into `main` | Agent, after that approval |
| Merge the pull request | Owner |
| Create and push the signed version tag | Owner |
| Approve the pending `release` deployment, which publishes | Agent, once the tag's run reaches it |
| Update the Homebrew tap | Agent opens the tap pull request; owner merges it |

## One-time setup

In the GitHub repository settings:

1. Create a `release` environment with a required reviewer (the project
   owner). The workflow's publish job waits for that approval. It has no
   deployment branch policy, because it deploys tags; the gate decides which
   tag may be released.
2. Add a `CARGO_REGISTRY_TOKEN` secret to the `release` environment, holding
   an API token from `https://crates.io/settings/tokens`.
3. The `Main - PR Only` ruleset on `main` requires a pull request and the
   `Verify Rust Project` and `Unit Test Coverage` checks.
4. The owner's tag-signing key (GPG or SSH) is added to their GitHub account
   as a signing key, so GitHub can verify the tag's signature.

## Release order

1. The delivering plan bumps the version in `Cargo.toml` and `Cargo.lock`
   and writes the release records, final, in the feature branch
2. Local verification: `just ci` and `scripts/check-release-tag.sh vX.Y.Z`
3. The owner approves; the agent pushes and opens the pull request into
   `main`; its checks must pass
4. The owner merges the pull request
5. The owner tags the merge commit, signed, and pushes the tag
6. The Release workflow checks the tag, builds, and waits; the agent
   approves the pending `release` deployment, which publishes
7. The agent opens the Homebrew tap pull request with
   `scripts/update-homebrew-formula.sh vX.Y.Z --open-pr`

## Write the release records

In the plan's documentation step, in the feature branch:

- `Cargo.toml` and `Cargo.lock` at the new version.
- `CHANGELOG.md`: rename `Unreleased` to `## vX.Y.Z - <date>` and add a
  fresh `Unreleased` above it.
- `docs/release/vX.Y.Z.md`: no draft line; name the date, plan, and pull
  request, not a commit hash; use absolute links pinned to the tag, because
  the GitHub release page cannot resolve relative ones.
- `README.md` and other docs: no pre-release wording.

Then check the records locally:

```bash
just ci
scripts/check-release-tag.sh vX.Y.Z
```

## Tag the release

After merging, on the merge commit:

```bash
git switch main && git pull --ff-only
git tag -s vX.Y.Z -m "cli-bot vX.Y.Z"
git push origin vX.Y.Z
```

The Release workflow then:

- checks the tag with `scripts/release-gate.sh`: it must be an annotated tag
  whose signature GitHub verifies, point at a commit on `main`, match the
  crate version, and have final release records
  (`scripts/check-release-tag.sh`); otherwise the run fails, naming every
  problem
- verifies the package builds as a crates.io dependency
  (`cargo publish --dry-run --locked`)
- builds binaries for Linux and macOS
- waits for the pending `release` deployment to be approved
- publishes to crates.io with the `CARGO_REGISTRY_TOKEN` secret
- creates the GitHub release from `docs/release/vX.Y.Z.md` and attaches the
  binaries

To approve the deployment from the command line:

```bash
run=$(gh run list --workflow release.yml --branch vX.Y.Z --limit 1 --json databaseId --jq '.[0].databaseId')
env=$(gh api repos/joelee/cli-bot/environments/release --jq .id)
gh api -X POST "repos/joelee/cli-bot/actions/runs/$run/pending_deployments" \
  -F "environment_ids[]=$env" -f state=approved -f comment="Release vX.Y.Z"
```

A published crate version can only be yanked, never replaced. Never run
`cargo publish` by hand, and never create the GitHub release by hand: a
release is immutable once created, so its binaries must be attached by the
call that creates it.

If a run fails after the gate, fix the cause and re-run it from the same
tag:

```bash
gh workflow run release.yml --ref vX.Y.Z
```

A tag that fails the gate (unsigned, not on `main`, or with unfinished
records) has published nothing; delete it, fix the cause, and tag again:

```bash
git push origin :refs/tags/vX.Y.Z && git tag -d vX.Y.Z
```

## Verify the release

- `https://crates.io/crates/cli-bot`
- `https://github.com/joelee/cli-bot/releases`

## After publishing

Once crates.io has the version, run from this repository:

```bash
scripts/update-homebrew-formula.sh vX.Y.Z --open-pr
```

The script points `Formula/cli-bot.rb` in the tap (`../homebrew-oss`) at the
published crate and its crates.io checksum, then branches, commits, pushes,
and opens the pull request there, never on the tap's default branch. The
owner merges it once the tap's macOS formula test passes.

## Notes

- crates.io publishes source code, not prebuilt binaries; the GitHub release
  carries those
- users install from crates.io with `cargo install cli-bot`
- publish to crates.io before updating Homebrew
