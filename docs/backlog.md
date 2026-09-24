# Backlog

Future work not covered by an active plan. Completed items are removed.
Items here are candidates, not release promises. Shell command generation
stays the primary product behaviour.

## Candidate features

- **External dictionary and language tools.** Use dictionary, spelling, or
  thesaurus tools when available, to improve non-command requests such as
  spelling, definitions, and synonyms.
- **Better non-command result types.** Go beyond plain text and
  clarification: concise help, explanations, or command comparisons, without
  executing anything.
- **Platform-aware package helpers.** Richer prompt examples per platform,
  and stronger handling of package search, upgrade, and uninstall.
- **Session storage.** Move from JSON files to SQLite if captured command
  output becomes heavily used; finer-grained pruning than `retention_days`.
  See [Session Memory](session-memory.md).
- **Windows support.** The release workflow ships a Windows binary that
  cannot start (REV-00001-MED-08): config resolution needs `HOME`, the
  session store needs `HOME` or `XDG_STATE_HOME`, the default shell is
  `/bin/sh`, and `OperatingSystem` has no Windows value. Supporting it
  needs `USERPROFILE`/`APPDATA` paths, a Windows shell, an OS value, and a
  CI job.

## Agent suggested next steps

### Rules the code does not meet yet

These are the `Known deviations` of `AGENTS.md`. Each changes behaviour or
is large, so each needs its own plan.

- **Config lookup order.** Read `--config`, then `CLI_BOT_CONFIG_FILE`,
  `$XDG_CONFIG_HOME/cli-bot/config.toml`, `~/.config/cli-bot/config.toml`,
  `/etc/cli-bot/config.toml`, and `./config.toml`. Today only `--config`,
  `~/.config/cli-bot/cli-bot.toml`, and `/etc/cli-bot.toml` are read. Keep
  reading the old `cli-bot.toml` paths so existing installs still work.
- **Structured logging.** Replace the `[verbose]` `eprintln!` lines with a
  logger that has the levels Error, Warning, Info, Verbose, and Debug,
  timestamps, and a component name. Do not log full prompts or command
  output above Debug.
- **Rustdoc for the public API.** `Cli`, `run`, `OutputStyler`, and
  `ColorMode` are public; most items have no rustdoc.

### Review 00001 is closed

[Review 00001](reviews/00001-Main_Current_Code_State.md) has no open
findings. `MAJ-01` and `MED-06` were fixed in v0.4.0 (PLAN-00002);
`MED-01` to `MED-05`, `LOW-01` and `LOW-02` in v0.4.1 (PLAN-00003); and
`MED-07`, `LOW-03` to `LOW-07`, `INFO-01` and `INFO-02` in v0.5.0
(PLAN-00004). `MED-08`, Windows support, is a candidate feature above
rather than a fix.

Its `Open questions` remain worth answering: whether a thinking model breaks
`extract_json_document` through `/api/generate`, and the mixed action
versions across the four workflows.

A benchmark that measures whether a command is **correct**, not only how
fast it came back. Every report so far ranks on speed and on whether an
answer parsed, which is why none of them is on its own a reason to change
the default model. This needs its own idea and plan: a set of requests with
known-good answers, and a way to score a command against them.

### Settings only the repository owner can make

- **Protect `main`.** Require a pull request and passing checks. Since
  v0.5.0 a merge to `main` with final release records publishes to
  crates.io, so a direct push would publish with no pull request at all.
- **The `release` environment** has a required reviewer, which is what gates
  the publish, and no deployment branch policy. That is deliberate: the
  gate job decides what is released, not the environment.

### Tooling

- **A pseudo-terminal test harness.** `src/prompt.rs` sits at 71.65% line
  coverage because the bodies of `read_request`, `select`, and `confirm`
  call `dialoguer` and need a real terminal; a test that reached them would
  open a prompt and hang. A pty-backed harness, which needs a
  dev-dependency, would close the last uncovered part of the request flow.
  See PLAN-00002 STEP-08.
- **Duplicated helpers.** `is_executable_file` exists in `src/config.rs`
  and `src/environment.rs`; byte-limited truncation exists in
  `src/shell.rs` and `src/session.rs`.
- **macOS CI job.** cli-bot supports macOS, but CI runs on Linux only.
- **Release environment setup.** Create the `release` GitHub environment
  with a required reviewer and the `CARGO_REGISTRY_TOKEN` secret; the
  Release workflow needs both before the next version can publish.
