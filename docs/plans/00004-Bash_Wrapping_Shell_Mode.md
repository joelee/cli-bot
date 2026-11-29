---
title: "Delivery Plan 00004: Bash Wrapping Shell Mode"
aliases:
  - "Plan 00004"
tags:
  - delivery-plan
  - implementation
  - claude-code
type: delivery-plan
plan_id: "PLAN-00004"
plan_status: draft                 # draft | approved | cancelled
plan_kind: initial                 # initial | superseding
created_at: "2026-11-29T07:47:34Z"
approved_at: null
planner_agent: "Claude Code"
planner_model: null
triggered_by: user                 # user | agent:<agent-name>
request_kind: direct               # idea | review | idea-and-review | direct | unplanned-query
repository: "joelee/cli-bot"
baseline_branch: "claude/bash-wrapper-error-detection-uzrv7v"
baseline_commit: "0c91dced3f8f93bcddb7104f646410bc98716770"
source_ideas: []
source_reviews: []
previous_plan: null
requirements_count: 13
steps_count: 9
acceptance_criteria_count: 24
blocking_decisions: 0
build_ready: false
web_research_used: false
confidence: medium                # high | medium | low

# Builder-maintained front matter. Builder may update only these keys after
# explicit user approval; Delivery Planner initializes them.
implementation_status: not-started # not-started | in-progress | blocked | completed | abandoned
builder_agent: null
builder_model: null
execution_branch: null
execution_started_at: null
execution_updated_at: null
execution_completed_at: null
current_step: null
---

# Delivery Plan 00004: Bash Wrapping Shell Mode

> [!abstract] Plan status: `draft`
> `cli-bot --shell` becomes a shell that wraps bash: a line that is a valid
> bash command goes straight to one long-lived bash process, any other line
> is translated from natural language as today, and a command that fails is
> explained, with an optional fix that always needs approval. One-shot
> requests and `-i` keep their behaviour. Sixteen decisions are resolved
> (section 7); none blocks, and the plan waits for user approval. Two of
> them, the release version (D-10) and the classifier model's exact tag
> (D-03), are the ones the user is most likely to want to change.

## 1. Objective and outcome

Today cli-bot translates one natural-language request into a command and
runs it in a fresh `/bin/sh -c`. Nothing carries over between requests, a
command the user already knows has to be phrased as a request, and a failed
command is reported by its exit status only.

After this plan, `cli-bot --shell` opens a prompt the user can live in:

- `ls -la`, `cd src`, `export FOO=1`, `git status | head` run in bash
  exactly as typed, with no model call and no confirmation, and their
  effects persist for the next line.
- `show the five largest files here` is not a bash command, so it goes
  through the existing planner, selection, and safety flow, and the chosen
  command runs in the same bash process.
- `rm all the temp files` starts with a real command but reads like a
  sentence. A light classifier model gives a verdict; a verdict of "shell"
  for anything that is not read-only is put to the user before it runs.
- When a command exits non-zero, cli-bot sends the command, its status, and
  its error output to the model and prints what went wrong, with a
  suggested fix the user can accept or refuse.

## 2. Source traceability

| Requirement | Source | Source location | Interpretation |
|---|---|---|---|
| PLAN-00004-REQ-01 | User | Request of 2026-11-29; answer "New `--shell` flag" | A new mode behind `--shell`; every existing mode unchanged |
| PLAN-00004-REQ-02 | User | Request: "a shell that wraps around bash"; answer "cli-bot owns the prompt" | One long-lived bash process keeps state between lines |
| PLAN-00004-REQ-03 | User | Request: "take valid bash command and pass it through"; answer "Local check, ask when unsure" | A local, offline check settles the clear cases |
| PLAN-00004-REQ-04 | User | Answer: "in addition to passing the input to a fast light model ... to determine if it is a valid shell command" | A classifier model decides lines the local check cannot |
| PLAN-00004-REQ-05 | User; Repository | Request: "behave as it is now, taking natural language commands"; `AGENTS.md`, `Product rules` | The existing planner, selection, and approval flow, run in the same bash |
| PLAN-00004-REQ-06 | User | Request: "detecting any error" | Exit status and error output of every command are observed |
| PLAN-00004-REQ-07 | User | Request: "provide advise"; answer "Automatic, configurable" | Advice after a failure; `auto`, `ask`, `off` |
| PLAN-00004-REQ-08 | User; Repository | Answer "a suggested fix command you can accept"; `AGENTS.md`, `Product rules`, safety model | A fix never runs without approval |
| PLAN-00004-REQ-09 | Repository | `src/prompt.rs`, `Prompter::read_request`; `AGENTS.md`, `Non-negotiables`, no terminal prompt in a test | A line editor with history, behind a trait a test can drive |
| PLAN-00004-REQ-10 | Repository | `AGENTS.md`, `Product rules` and `Config and secrets`; `src/config.rs`, `AppConfig` | A `[shell]` section; old config files still load |
| PLAN-00004-REQ-11 | Repository | `src/session.rs`, `SessionTurn`; `AGENTS.md`, `Non-negotiables`, no secrets | Typed lines join session memory, with an opt-out |
| PLAN-00004-REQ-12 | Repository | `AGENTS.md`, `Docs to maintain` and `Release workflow` step 1 | Documents, version, release draft |
| PLAN-00004-REQ-13 | Repository | `AGENTS.md`, `Non-negotiables`, `Commands`, `Known deviations`; `deny.toml` | Gates held; no deviation made worse |

## 3. Repository baseline

| Field | Value |
|---|---|
| Repository | `joelee/cli-bot` |
| Branch | `claude/bash-wrapper-error-detection-uzrv7v` |
| HEAD | `0c91dced3f8f93bcddb7104f646410bc98716770` (`docs(changelog): record PLAN-00004 under Unreleased`), one commit after `main` at `fc27809` |
| Working tree at publication | Clean |
| Applicable instructions | `AGENTS.md`; `docs/plans/AGENTS.md` |
| Version | `0.4.1` in `Cargo.toml` |
| Toolchain | `1.98.1` (`rust-toolchain.toml`); bash `5.2.21` in the planning container |
| Tooling not present in the planning container | `just`, `cargo-llvm-cov`, `cargo-deny`, `cargo-nextest`, `actionlint`. The baseline `just ci` was therefore not run by the planner; STEP-01 installs them and records it |

Evidence gathered while planning, all outside the repository:

- **Long-lived bash.** A bash loop that reads commands from a FIFO and runs
  each with `eval` was driven from a second process. `cd`, `export`, an
  alias, and a function set on one line were visible on the next; `$?` of
  the previous line was restored; exit statuses 0, 1, 2, and 7 came back
  correctly; error output was collected through a second FIFO, ended by a
  marker; `type -t` returned `alias`, `function`, `builtin`, `file`,
  `keyword`, and nothing for `show` and `list`.
- **Ctrl-C.** With `trap ':' INT` in the loop, `SIGINT` sent to the process
  group ended a running `sleep` with status 130 and the loop took the next
  command. A background job did not delay the next status.
- **`exit`.** An `EXIT` trap reported `exit 3` while a background job still
  held the FIFOs open. Closing the status descriptor for the `eval` broke
  that trap, so the descriptors stay open.
- **Syntax check.** `LC_ALL=C bash -n -c '<line>'` accepts
  `show files > 100MB`, reports `unexpected EOF` for an unclosed quote and
  `unexpected end of file` for `if true; then`. The first shows that a
  syntax check alone is not a detector: run as bash, that sentence would
  create a file named `100MB`.
- **Dependencies.** `rustyline 19.0.0` without default features and
  `ctrlc 3.5.3` were added to a scratch copy. `cargo tree -d --target all`
  listed the same duplicates before and after (`getrandom`, `windows-sys`,
  both already in `deny.toml`). Both crates are MIT-licensed.

## 4. Scope

### In scope

- A `--shell` flag and the loop behind it.
- A long-lived bash process, driven over FIFOs, with state that persists.
- Local line detection, a classifier model for unsettled lines, and a
  question to the user as the last resort.
- Natural-language requests inside the shell, through the existing flow.
- Error advice with three modes, a `??` command, and an approved fix.
- A line editor with history, a prompt that shows the working directory,
  and continuation of an unfinished line.
- A `[shell]` configuration section.
- Typed lines in session memory.
- Documents, version, release draft.

### Out of scope

- Bash tab completion, `PS1`, and bash's own history file. cli-bot owns the
  prompt (D-01); file-name completion is a backlog item.
- Job control: `Ctrl-Z`, `fg`, `bg`. Background jobs with `&` do work.
- Use as a login shell (`chsh`), and sourcing `~/.bashrc` by default.
- A pseudo-terminal. Error output is collected through a pipe (D-07).
- Windows. `--shell` reports that it is unsupported there.
- Any change to one-shot requests, `-i`, `--check`, `--models-benchmark`,
  or the session commands, beyond the shared seam in REQ-05.
- The `Known deviations` of `AGENTS.md`: config lookup order, structured
  logging, rustdoc for existing items.

## 5. Constraints and preserved decisions

- The v0.4.0 safety model is unchanged for commands the model produces:
  read-only runs, state-changing is confirmed, destructive is confirmed
  with "no" as the default (PLAN-00002).
- A line the user typed and the local check recognises as bash runs without
  confirmation. That is what a shell does, and it is the only new path
  that runs without asking.
- Typed errors stay the way interactive mode decides what is fatal
  (`src/error.rs`, PLAN-00003).
- No `unsafe` in this crate. No test calls a real Ollama, opens a terminal
  prompt, or runs anything but a harmless command.
- New dependencies must pass `just audit` with `multiple-versions = "deny"`.
- The agent does not open a pull request, tag, or publish.

## 6. Assumptions

None. Unresolved matters are recorded as decisions and block approval when
material.

## 7. Decisions and blockers

D-01 to D-05 record the user's answers of 2026-11-29. The rest are resolved
by the planner from the code and the evidence in section 3. The user may
overturn any of them at approval; none blocks.

| ID | Decision or blocker | Resolution | Owner | Status |
|---|---|---|---|---|
| D-01 | How cli-bot wraps bash | cli-bot owns the prompt and feeds lines to one long-lived bash. Bash completion, `PS1`, and job control are given up | User | Resolved |
| D-02 | How a line is recognised | A local check first. The user added a classifier model. Planner's reading: the model is asked only for lines the local check cannot settle, so `ls` never waits on a model call | User; Planner | Resolved |
| D-03 | Which model classifies | `[shell] classifier_model`; empty means `[ollama] model`. The user named "Jev"; the planner could not confirm that Ollama tag, so the default is empty and the user sets the exact tag | Planner | Resolved |
| D-04 | When advice is given | Automatically after a failure, with a fix; `[shell] advise_on_error` is `auto`, `ask`, or `off` | User | Resolved |
| D-05 | How the mode starts | `cli-bot --shell`, short `-s` | User | Resolved |
| D-06 | How cli-bot talks to bash | Three FIFOs in an owner-only temporary folder: commands in, statuses out, error output out. bash keeps the terminal as standard input and output, so editors, pagers, and `sudo` work. `std` alone can open a FIFO, so no `unsafe` and no extra crate | Planner | Resolved |
| D-07 | How error output is seen | bash's standard error goes through the third FIFO and is copied to the terminal as it arrives. Cost: a program that colours its errors only on a terminal prints them plain. `[shell] capture_stderr = false` restores the terminal and leaves advice with the command and status only. Terminal programs run uncaptured, by the existing `needs_terminal` | Planner | Resolved |
| D-08 | A model verdict of "shell" | Runs at once only when `safety::classify` says read-only. Otherwise the user chooses: run as typed, translate, or cancel. A model that fails or answers neither word leads to the same question. Without a terminal the line is not run | Planner | Resolved |
| D-09 | Approval of a suggested fix | Always asked, whatever its tier, and `--yes` and `assume_yes` do not skip it: the user did not ask for that command. A fix that fails gets advice with no further fix, so there is no loop | Planner | Resolved |
| D-10 | Release version | `v0.4.2`, by `AGENTS.md`, `Release workflow` step 1: no version was given, so PATCH. A new mode would normally be `v0.5.0`; the user may name it at approval | Planner | Resolved |
| D-11 | New dependencies | `rustyline` for line editing and history, because `dialoguer` cannot tell Ctrl-C from Ctrl-D; `ctrlc` so Ctrl-C ends the running command and not cli-bot. Evidence in section 3 | Planner | Resolved |
| D-12 | When advice is skipped | Status 130 and above 128 (a signal, usually the user's own Ctrl-C), and status 1 from a last program in `advice_ignore_commands`, where 1 means "no match" or "different" | Planner | Resolved |
| D-13 | Typed lines in session memory | Saved as turns, so "do that again for /var" works. `[shell] remember_typed_commands = false` turns it off, and a line that starts with a space is kept out of history and memory | Planner | Resolved |
| D-14 | How the shell's end is reported | A new `CliBotError::ShellExited { status }`. The process exits with bash's status and `main` prints no `Error:` line for it | Planner | Resolved |
| D-15 | Branch name | `claude/bash-wrapper-error-detection-uzrv7v`, which the hosted session requires, in place of `feature/00004-...` | Planner | Resolved |
| D-16 | Plan number and draft commit | `.agents/skills/allocating-report-numbers/allocate-report.sh` is absent (`REV-00001-MED-07`), so `00004` was allocated by hand as highest plus one. The draft is committed by the agent as `docs(plan): draft PLAN-00004 - ...`, as `21cd6df` did for PLAN-00003, because the hosted container is discarded | Planner | Resolved |

## 8. Affected architecture and components

| Component | Today | After |
|---|---|---|
| `src/lib.rs`, `Cli` | No shell mode | `--shell`, conflicting with `--interactive`, `--check`, `--models-benchmark`, `--dry-run`, and the three `--session-*` commands |
| `src/lib.rs`, `run_single_request` | Always runs through `shell::execute` | Runs through a `CommandRunner` passed in the context: `shell::execute` outside the shell, the bash session inside it |
| `src/bash.rs` (new) | — | `BashSession`: start, run a line, look up a word, end |
| `src/classify.rs` (new) | — | Pure line detection |
| `src/repl.rs` (new) | — | The shell loop, the `LineEditor` trait, the `rustyline` adapter |
| `src/llm.rs` | Plan and text answer | Also a classifier call and an advice call |
| `src/config.rs` | No `[shell]` | `ShellConfig`, every key defaulted |
| `src/error.rs` | Three kinds | Adds `ShellExited { status }` |
| `src/session.rs`, `SessionTurn` | Planner turns | Adds a defaulted `typed` flag |
| `src/main.rs` | Prints every error | Asks a tested helper whether to print |
| `cli-bot.toml` | No `[shell]` | The section, with comments |
| `Cargo.toml`, `Cargo.lock`, `deny.toml` | — | `rustyline`, `ctrlc`; `deny.toml` only if `just audit` requires it |

### The bash session

cli-bot creates a folder with mode `0700`, makes three FIFOs in it with
`mkfifo`, and starts `bash --noprofile --norc -c <loop> cli-bot <fifos>`
with the terminal as standard input and output. The loop reads a kind and a
line, both ended by a NUL byte:

| Kind | bash does | bash replies on the status FIFO |
|---|---|---|
| run, captured | Restores `$?`, then `eval "$line" 2>&5` | `done`, the status, `$PWD` |
| run, terminal | Restores `$?`, then `eval "$line"` | `done`, the status, `$PWD` |
| type | `type -t -- "$word"` | The kind of word, or nothing |

After a captured run bash writes an end marker to the error FIFO, so the
reader knows the output is complete. An `EXIT` trap writes the same marker
and `exit` with the status. The marker carries a random token made at
start, so error output that happens to contain a NUL byte cannot end a
read early. The loop sets `shopt -s expand_aliases` and `trap ':' INT`, and
sources `[shell] init_file` when it is set. It uses nothing newer than bash
3.2, which is what macOS ships.

### Line detection

`classify_line` is a pure function of the line, the kind of its first word,
and the result of `bash -n`. Rules, first match wins:

| # | The line | Result |
|---|---|---|
| 1 | Is empty | Nothing to do |
| 2 | Is `/quit`, `/help`, or `??` | A built-in |
| 3 | Starts with `!` followed by a non-space | Bash, without the `!` |
| 4 | Starts with `?` | Natural language, without the `?` |
| 5 | First word is a command, builtin, alias, function, or keyword, and the line reads like prose | Unsettled |
| 6 | As 5, not prose, and `bash -n` reports an unfinished line | Unfinished: ask for the next line |
| 7 | As 5, not prose | Bash, even with a syntax error, which bash then reports |
| 8 | First word is an assignment, or the line opens with `(`, `{`, `$`, or a path, and `bash -n` accepts it | Bash |
| 9 | Anything else | Natural language |

"Reads like prose" means at least three words, at least one word from a
built-in list of common English words (`the`, `all`, `my`, `me`, `please`,
and so on), and no token that looks like bash: an option, a path, a quote,
or an operator.

## 9. Requirement catalogue

### PLAN-00004-REQ-01 — A `--shell` mode that leaves the others alone

- **Requirement:** `cli-bot --shell` starts the shell. Trailing words are
  run as its first line, as `-i` does. It is rejected together with
  `--interactive`, `--check`, `--models-benchmark`, `--dry-run`,
  `--session-show`, `--session-list`, or `--session-clear`. On a platform
  that is not Unix it fails with a message that says so. Without
  `--shell`, behaviour is unchanged.
- **Rationale:** the user chose a new flag so nothing existing changes.
- **Source:** D-05.
- **Acceptance evidence:** AC-01, AC-02, AC-23.

### PLAN-00004-REQ-02 — One bash process, for the whole session

- **Requirement:** every command in the shell, typed or planned, runs in
  the same bash process, so the working directory, variables, aliases, and
  functions persist. Commands keep the terminal as standard input and
  output. Ctrl-C ends the running command and returns to the prompt.
  `exit`, `/quit`, and end of input end the shell with bash's status, with
  a background job still running or not. If bash dies, the shell ends with
  an error; it does not hang.
- **Rationale:** without persistent state it is not a shell.
- **Source:** D-01, D-06; section 3 evidence.
- **Acceptance evidence:** AC-03, AC-04, AC-05, AC-06.

### PLAN-00004-REQ-03 — Clear lines are settled locally

- **Requirement:** the rules of section 8 decide each line with no network
  call. The first word is looked up in the live bash session, so an alias
  or function defined earlier counts.
- **Rationale:** a shell that waits on a model for `ls` is not usable.
- **Source:** D-02.
- **Acceptance evidence:** AC-07, AC-08.

### PLAN-00004-REQ-04 — Unsettled lines go to a classifier model, then the user

- **Requirement:** an unsettled line is sent to the classifier model, which
  answers `shell` or `natural_language`. `natural_language` continues as a
  request. `shell` follows D-08. With `classify_with_model = false`, or
  when the call fails, times out, or answers neither, the user is asked.
  When no question can be shown, the line is not run and the shell
  continues.
- **Rationale:** the user asked for a light model here; D-08 keeps a wrong
  verdict from running `rm`.
- **Source:** D-02, D-03, D-08.
- **Acceptance evidence:** AC-09, AC-10, AC-11.

### PLAN-00004-REQ-05 — Natural language works as it does today, in the same bash

- **Requirement:** a natural-language line goes through
  `run_single_request` unchanged in planning, selection, risk
  classification, approval, session memory, and the text fallback. Only
  the execution differs: the selected command runs in the bash session.
- **Rationale:** "go to my downloads folder" must leave the user there.
- **Source:** user request; `AGENTS.md`, `Product rules`.
- **Acceptance evidence:** AC-12, AC-23.

### PLAN-00004-REQ-06 — Every failure is seen

- **Requirement:** each run returns its exit status and, when
  `capture_stderr` is true and the command is not a terminal program, the
  last `advice_max_stderr_bytes` of its error output. That output still
  reaches the terminal as it is produced.
- **Rationale:** advice needs the error text.
- **Source:** D-07.
- **Acceptance evidence:** AC-13.

### PLAN-00004-REQ-07 — Advice after a failure

- **Requirement:** after a non-zero exit that D-12 does not skip: in `auto`
  mode the model is sent the command, status, error output, working
  directory, and environment, and its explanation is printed; in `ask`
  mode one line says that `??` gives advice; in `off` mode nothing is
  printed. `??` gives advice for the last failure in every mode. An advice
  call that fails prints one warning line and the shell continues.
- **Rationale:** the user asked for automatic, configurable advice.
- **Source:** D-04, D-12.
- **Acceptance evidence:** AC-14, AC-15, AC-16.

### PLAN-00004-REQ-08 — A fix never runs unapproved

- **Requirement:** advice may carry one fix command. It is shown, and run
  only after the user approves it, by D-09. Without a terminal it is shown
  and not run.
- **Rationale:** the safety model.
- **Source:** D-09.
- **Acceptance evidence:** AC-17, AC-18.

### PLAN-00004-REQ-09 — A prompt worth typing at

- **Requirement:** the prompt shows the working directory from
  `[shell] prompt`. Lines can be edited and recalled; history is kept in
  an owner-only file under the state folder, up to `history_size`. Ctrl-C
  at the prompt clears the line; Ctrl-D ends the shell. An unfinished line
  asks for more and is run as one. All of it sits behind a `LineEditor`
  trait, and `run_shell_with` accepts a scripted one.
- **Rationale:** usability, and the rule that no test opens a prompt.
- **Source:** D-11; `AGENTS.md`, `Non-negotiables`.
- **Acceptance evidence:** AC-19, AC-20.

### PLAN-00004-REQ-10 — `[shell]` configuration

- **Requirement:** these keys, each with a serde default, so a config file
  from v0.4.1 loads unchanged:

  | Key | Default | Meaning |
  |---|---|---|
  | `bash_path` | `"bash"` | The bash to run |
  | `init_file` | `""` | A file sourced at start; empty for none |
  | `prompt` | `"{cwd} cli-bot> "` | `{cwd}` is the working directory, with home as `~` |
  | `history_size` | `1000` | Lines kept; `0` keeps no file |
  | `classify_with_model` | `true` | Ask the classifier model about unsettled lines |
  | `classifier_model` | `""` | Its Ollama tag; empty for `[ollama] model` |
  | `classifier_timeout_seconds` | `10` | Its time limit; `0` for none |
  | `advise_on_error` | `"auto"` | `auto`, `ask`, or `off` |
  | `advice_ignore_commands` | `grep`, `egrep`, `fgrep`, `rg`, `diff`, `cmp`, `test`, `[`, `false` | Status 1 from these is not a failure |
  | `capture_stderr` | `true` | Collect error output for advice |
  | `advice_max_stderr_bytes` | `4096` | How much of it is sent |
  | `remember_typed_commands` | `true` | Save typed lines in session memory |

  An unknown `advise_on_error` value is a config error that names the key.
- **Rationale:** `AGENTS.md`: behaviour is config-driven, defaults
  deterministic.
- **Source:** `AGENTS.md`, `Product rules`, `Config and secrets`.
- **Acceptance evidence:** AC-21.

### PLAN-00004-REQ-11 — Typed lines in session memory

- **Requirement:** when session memory is in use and
  `remember_typed_commands` is true, a typed line is saved as a turn marked
  `typed`, with its status and, under the existing capture keys, its
  output. A line that starts with a space is saved to neither history nor
  memory. A session file from v0.4.1 loads unchanged.
- **Rationale:** follow-up requests need to know what was just run; the
  space rule gives a way to keep a secret out of both stores.
- **Source:** D-13.
- **Acceptance evidence:** AC-22.

### PLAN-00004-REQ-12 — Documents, version, release draft

- **Requirement:** update `README.md`, `docs/architecture.md`,
  `docs/configuration.md`, `docs/usage.md`, `docs/session-memory.md`,
  `docs/testing.md`, `docs/backlog.md`, and the `Project layout` of
  `AGENTS.md`. `docs/usage.md` states what the shell does not do (section
  4) and what is sent to the model: unsettled lines, and after a failure
  the command and its error output. Bump `Cargo.toml` and `Cargo.lock` to
  the version of D-10 and write `docs/release/v<version>.md` as a draft.
- **Rationale:** `AGENTS.md`, `Docs to maintain`.
- **Source:** `AGENTS.md`.
- **Acceptance evidence:** AC-24.

### PLAN-00004-REQ-13 — Gates held, nothing unrelated changed

- **Requirement:** `just ci` passes. Line coverage stays at or above 80%
  and no more than one point under the STEP-01 baseline. Every new public
  item has rustdoc. New verbose lines follow the existing `[verbose]`
  form. No `unsafe`.
- **Rationale:** `AGENTS.md`, `Non-negotiables`, `Known deviations`.
- **Source:** `AGENTS.md`.
- **Acceptance evidence:** AC-24.

## 10. Delivery strategy

Bottom-up, so each step is tested before anything depends on it: baseline,
configuration, the pure detector, the bash session, the two model calls,
then the loop that joins them, then advice, then memory, then documents.
Until STEP-06 adds the flag, no user-visible behaviour changes, so every
earlier commit is safe to ship or revert alone.

Each step is test-first: failing unit tests, then code, then integration
tests in `tests/mock_ollama.rs` against the mock server, with a scripted
`LineEditor` and the existing `ScriptedPrompter`. Integration tests start a
real bash and run only `printf`, `cd` into a temporary folder, `true`,
`false`, `exit`, and `sleep` in the background. Each step ends with
`just check` and one commit, `build: complete PLAN-00004-STEP-<NN> -
<title>`.

## 11. Detailed implementation steps

### PLAN-00004-STEP-01 — Baseline

- **Objective:** confirm the starting state and lock the references.
- **Requirements:** `PLAN-00004-REQ-13`
- **Depends on:** None
- **Affected components:** this plan's Builder fields only
- **Preconditions:** plan approved; worktree clean; on the branch of D-15.
- **Test or evidence first:** install `just`, then `just setup`; run
  `just ci`; save `cargo run -- --help` outside the repository as the
  AC-23 reference.
- **Implementation tasks:**
  1. Set the Builder front-matter fields.
  2. Record the `just ci` result and the coverage figure in the work log.
- **Documentation/configuration/operations:** none.
- **Verification:** `just ci` exits 0.
- **Completion criteria:** the baseline is recorded and committed.
- **Rollback or recovery:** none needed.
- **Builder stop conditions:** `just ci` fails on the untouched baseline
  for a reason other than a tool this container cannot install; in that
  case record which recipe could not run and continue with the rest.

### PLAN-00004-STEP-02 — `[shell]` configuration

- **Objective:** the keys of REQ-10, loaded and defaulted.
- **Requirements:** `PLAN-00004-REQ-10`
- **Depends on:** STEP-01
- **Affected components:** `src/config.rs` (`AppConfig`, new `ShellConfig`,
  `AdviceMode`); `cli-bot.toml`; `docs/configuration.md`
- **Preconditions:** none.
- **Test or evidence first:** unit tests: a v0.4.1 config without
  `[shell]` gets every default; each key round-trips; the shipped template
  parses; `advise_on_error = "sometimes"` fails and names the key.
- **Implementation tasks:**
  1. Add `ShellConfig` with `#[serde(default)]` on the field in `AppConfig`.
  2. Add the commented section to `cli-bot.toml`.
- **Documentation/configuration/operations:** `docs/configuration.md`.
- **Verification:** `just check`.
- **Completion criteria:** AC-21.
- **Rollback or recovery:** revert the commit.
- **Builder stop conditions:** an existing config test fails.

### PLAN-00004-STEP-03 — Line detection

- **Objective:** `classify_line`, pure and fully tested.
- **Requirements:** `PLAN-00004-REQ-03`
- **Depends on:** STEP-01
- **Affected components:** new `src/classify.rs`; `src/lib.rs` (`mod`)
- **Preconditions:** none.
- **Test or evidence first:** a table test with at least one line per rule
  of section 8, including: `ls -la`; `cd src && ls`; `FOO=1 make`;
  `./run.sh`; `! grep -q x f`; `!ls`; `?ls files`; `show files > 100MB`;
  `what's my ip`; `rm all the temp files`; `find all large files`;
  `echo "unclosed`; `if true; then`; `ls )`; `gti status`.
- **Implementation tasks:**
  1. `LineKind` and `classify_line(line, first_word_kind, syntax)`.
  2. `first_word(line)` and the prose test, with the word list as a
     constant.
  3. `SyntaxCheck::from_bash_n(status, stderr)`, which reads the two
     "unfinished" messages of section 3.
- **Documentation/configuration/operations:** none.
- **Verification:** `just check`; `src/classify.rs` at 95% line coverage
  or more.
- **Completion criteria:** the table passes.
- **Rollback or recovery:** revert the commit.
- **Builder stop conditions:** a rule in section 8 cannot be met without
  changing another; report the conflicting lines.

### PLAN-00004-STEP-04 — The bash session

- **Objective:** `BashSession`, as section 8 describes it.
- **Requirements:** `PLAN-00004-REQ-02`, `PLAN-00004-REQ-06`
- **Depends on:** STEP-02
- **Affected components:** new `src/bash.rs`; `src/shell.rs`
  (`needs_terminal` and `ExecutionResult` shared); `Cargo.toml`,
  `Cargo.lock` (`ctrlc`)
- **Preconditions:** bash on `PATH`.
- **Test or evidence first:** unit tests against a real bash, standard
  input null: state persists across runs; `$?` carries over; statuses 0,
  1, and 7; error output captured and bounded; a terminal program runs
  uncaptured; `type_of` for an alias, a function, a builtin, a file, and
  an unknown word; `exit 3` with `sleep 5 &` running returns within a
  second; a bash that is killed gives an error, not a hang; a missing
  `bash_path` gives an error that names it; the folder is `0700` and is
  removed on drop.
- **Implementation tasks:**
  1. The loop script as a constant, with a comment for each line that is
     not obvious.
  2. `BashSession::start`, `run`, `type_of`, `syntax_check`, and `Drop`.
     FIFOs are opened in a fixed order on both sides. Replies are read on
     threads and received with the child's exit, so a dead bash cannot
     block a read.
  3. Install the `ctrlc` handler once per process, behind `std::sync::Once`,
     since the integration tests start several shells in one process.
  4. A `CommandRunner` trait with two implementations: `shell::execute` and
     `BashSession`.
- **Documentation/configuration/operations:** none.
- **Verification:** `just check`; the tests of this step three times in a
  row with the same result.
- **Completion criteria:** AC-03 to AC-06 and AC-13 at unit level.
- **Rollback or recovery:** revert the commit.
- **Builder stop conditions:** a FIFO cannot be driven without `unsafe` or
  a crate beyond D-11; `just audit` rejects `ctrlc` for a reason a
  `deny.toml` entry with a stated reason cannot answer.

### PLAN-00004-STEP-05 — Classifier and advice calls

- **Objective:** two new `OllamaClient` methods.
- **Requirements:** `PLAN-00004-REQ-04`, `PLAN-00004-REQ-07`,
  `PLAN-00004-REQ-08`
- **Depends on:** STEP-02
- **Affected components:** `src/llm.rs`; new `Advice` type in
  `src/planner.rs`
- **Preconditions:** none.
- **Test or evidence first:** unit tests: the classifier prompt contains
  the line and both answers; `{"kind":"shell"}` and
  `{"kind":"natural_language"}` parse; anything else is "no verdict", not
  an error; the advice prompt contains the command, status, error output,
  and working directory; advice parses with and without a fix; an empty
  explanation is an error.
- **Implementation tasks:**
  1. `classify_line_kind(line)` returning `Option<ModelVerdict>`.
  2. `advise_on_failure(...)` returning `Advice { explanation, fix }`.
  3. A client for the classifier built from `[ollama]` with the model and
     request timeout of `[shell]`, as `run_models_benchmark` already does
     per model.
- **Documentation/configuration/operations:** none.
- **Verification:** `just check`.
- **Completion criteria:** the tests pass.
- **Rollback or recovery:** revert the commit.
- **Builder stop conditions:** none expected.

### PLAN-00004-STEP-06 — The shell loop and `--shell`

- **Objective:** the mode exists: typed bash, natural language, unsettled
  lines, built-ins, and the end of the shell.
- **Requirements:** `PLAN-00004-REQ-01`, `PLAN-00004-REQ-02`,
  `PLAN-00004-REQ-03`, `PLAN-00004-REQ-04`, `PLAN-00004-REQ-05`,
  `PLAN-00004-REQ-09`
- **Depends on:** STEP-03, STEP-04, STEP-05
- **Affected components:** new `src/repl.rs`; `src/lib.rs` (`Cli`,
  `run_with_prompter`, `RequestContext`, `run_single_request`,
  `exit_code`, new `run_shell_with`); `src/error.rs`; `src/main.rs`;
  `Cargo.toml`, `Cargo.lock` (`rustyline`)
- **Preconditions:** none.
- **Test or evidence first:** unit tests for the loop with a fake
  `CommandRunner`, a scripted `LineEditor`, and the scripted prompter;
  `Cli::try_parse_from` for each conflict of REQ-01; `exit_code` and the
  new `should_report` for `ShellExited`. Integration tests: IT-01 a typed
  line runs and the mock server receives no request; IT-02 `cd` into a
  temporary folder, then a planned `printf` writes into it; IT-03 an
  unsettled line with verdict `natural_language` reaches the planner, and
  the classifier request names `classifier_model`; IT-04 verdict `shell`
  for a state-changing line asks, and "cancel" runs nothing; IT-05 a
  failed classifier call asks; IT-06 `exit 3` gives exit code 3 and
  `/quit` gives 0; IT-07 a planner error does not end the shell; IT-08 an
  unfinished line is completed by the next one.
- **Implementation tasks:**
  1. `LineEditor` and `LineRead`; the `rustyline` adapter, kept to the
     calls that need a terminal; plain line reading when standard input is
     not a terminal.
  2. The loop: read, classify, dispatch, print, repeat.
  3. Pass a `CommandRunner` through `RequestContext`; the non-shell paths
     pass `shell::execute`.
  4. `--shell` and its conflicts; `ShellExited`; `main` uses
     `should_report`.
  5. History file under the session state folder, owner-only.
- **Documentation/configuration/operations:** `--help` text for the flag.
- **Verification:** `just check`; `cargo test --test mock_ollama`.
- **Completion criteria:** AC-01 to AC-12, AC-19, AC-20, AC-23.
- **Rollback or recovery:** revert the commit; the flag disappears and
  nothing else is affected.
- **Builder stop conditions:** an existing integration test fails after
  the `CommandRunner` seam; `just audit` rejects `rustyline` as in STEP-04.

### PLAN-00004-STEP-07 — Error advice

- **Objective:** REQ-07 and REQ-08 in the loop.
- **Requirements:** `PLAN-00004-REQ-06`, `PLAN-00004-REQ-07`,
  `PLAN-00004-REQ-08`
- **Depends on:** STEP-06
- **Affected components:** `src/repl.rs`
- **Preconditions:** none.
- **Test or evidence first:** unit tests for `should_advise(status, line,
  config)` over D-12. Integration tests: IT-09 `auto`: a failing line
  sends one advice request that contains the line, its status, and its
  error text; IT-10 the fix runs when approved, with `--yes` set and the
  prompt still shown; IT-11 the fix does not run when refused or without
  a terminal; IT-12 `ask` sends nothing until `??`, `off` sends nothing;
  IT-13 `false` and `(exit 130)` send nothing; IT-14 a failed advice call
  leaves the shell running; IT-15 a failing fix gets advice and no second
  fix.
- **Implementation tasks:**
  1. Remember the last failure; `should_advise`; the three modes; `??`.
  2. Show the fix and ask through `Prompter::confirm`, with "no" as the
     default for the destructive tier.
- **Documentation/configuration/operations:** none.
- **Verification:** `just check`.
- **Completion criteria:** AC-13 to AC-18.
- **Rollback or recovery:** revert the commit; the shell works without
  advice.
- **Builder stop conditions:** none expected.

### PLAN-00004-STEP-08 — Typed lines in session memory

- **Objective:** REQ-11.
- **Requirements:** `PLAN-00004-REQ-11`
- **Depends on:** STEP-06
- **Affected components:** `src/session.rs` (`SessionTurn`, a `typed`
  constructor, `render_prompt_context`); `src/repl.rs`
- **Preconditions:** none.
- **Test or evidence first:** unit tests: a v0.4.1 session file loads; a
  typed turn renders in the prompt context as a command the user ran.
  Integration test IT-16: a typed line is saved; with
  `remember_typed_commands = false`, with `--no-session`, or with a
  leading space, it is not.
- **Implementation tasks:**
  1. `typed: bool` with `#[serde(default)]`; `SessionTurn::typed(...)`.
  2. Save after each typed run, under the existing capture keys.
- **Documentation/configuration/operations:** `docs/session-memory.md`.
- **Verification:** `just check`.
- **Completion criteria:** AC-22.
- **Rollback or recovery:** revert the commit.
- **Builder stop conditions:** the session file format needs a change
  that an older cli-bot could not read.

### PLAN-00004-STEP-09 — Documents, version, release draft, final gate

- **Objective:** REQ-12, and the full pipeline.
- **Requirements:** `PLAN-00004-REQ-12`, `PLAN-00004-REQ-13`
- **Depends on:** STEP-07, STEP-08
- **Affected components:** the documents of REQ-12; `Cargo.toml`;
  `Cargo.lock`; `docs/release/`
- **Preconditions:** none.
- **Test or evidence first:** `just links` fails on a link to a section
  not yet written.
- **Implementation tasks:**
  1. Write the documents. `docs/backlog.md` gains: file-name completion,
     job control, a pseudo-terminal for coloured error output, a macOS
     bash 3.2 run, and `~/.bashrc` handling.
  2. Bump the version; write the release draft.
  3. Run a manual session in a terminal, if one is available, through
     every AC that names the prompt; otherwise say so in the hand-off.
- **Documentation/configuration/operations:** as listed.
- **Verification:** `just ci`; `diff` of `--help` against the STEP-01
  reference.
- **Completion criteria:** AC-24; every AC checked.
- **Rollback or recovery:** revert the commit.
- **Builder stop conditions:** coverage under the gate of REQ-13.

## 12. Cross-cutting concerns

| Area | Applicability | Planned action or reason not applicable | Step or requirement |
|---|---|---|---|
| Compatibility and APIs | Applicable | Old config and session files load; `run` and `run_with_prompter` keep their signatures; `run_shell_with`, `LineEditor`, and `LineRead` are new public items with rustdoc | REQ-10, REQ-11, REQ-13 |
| Data and migration | Applicable | One defaulted field in `SessionTurn`; a new history file. No migration | REQ-09, REQ-11 |
| Security and privacy | Applicable | A typed bash line runs unconfirmed, by design. A model-produced command, a model-settled line that is not read-only, and every fix are confirmed. The FIFO folder is `0700`, the history file `0600`. Unsettled lines and failed commands with their error output go to the configured Ollama; three keys turn that off, and the documents say so | Section 5, D-08, D-09, REQ-12 |
| Performance and scale | Applicable | A clear line costs one `type -t` and one `bash -n`, both local. The classifier has its own short timeout | REQ-03, REQ-10 |
| Reliability and failure handling | Applicable | A failed planner, classifier, or advice call returns to the prompt. A dead bash ends the shell with an error | REQ-02, REQ-04, REQ-07 |
| Observability and operations | Applicable | `[verbose]` lines for the rule that settled each line, the classifier verdict, and why advice was given or skipped. Structured logging stays a known deviation | REQ-13 |
| Dependencies and supply chain | Applicable | `rustyline` and `ctrlc`; `just audit` in `just ci` | D-11, STEP-04, STEP-06 |
| Accessibility and UX | Applicable | The prompt shows the working directory; colour follows `--color`; advice is plain text | REQ-09 |
| Documentation and release | Applicable | Eight documents, the changelog entry already committed as `0c91dce`, and the release draft | REQ-12 |
| Deployment and rollback | Applicable | One commit per step; nothing user-visible before STEP-06 | Section 10 |

## 13. Verification strategy

| Level | Evidence or command | When | Required result |
|---|---|---|---|
| Format, lint, scripts, links | `just check` | Every step | Exit 0 |
| Unit tests | `cargo test --lib` | Every step from STEP-02 | All pass |
| Integration tests | `cargo test --test mock_ollama` | Every step from STEP-06 | All pass, IT-01 to IT-16 present by STEP-08 |
| Coverage | `just coverage` | Every step from STEP-02 | At least 80% in total and within one point of the STEP-01 figure; at least 95% in `src/classify.rs` |
| Backward compatibility | A v0.4.1 config and session file | STEP-02, STEP-08 | Both load unchanged |
| Flakiness | The bash session tests, three runs | STEP-04, STEP-06 | Identical each time |
| Behaviour | `diff` of `--help` against the STEP-01 reference | STEP-09 | Only `--shell` added |
| Supply chain | `just audit` | STEP-04, STEP-06, STEP-09 | Exit 0 |
| Full pipeline | `just ci` | STEP-01, STEP-09 | Exit 0 |
| Manual | A session in a real terminal | STEP-09 | Editing, history, Ctrl-C, Ctrl-D, and an editor behave as REQ-02 and REQ-09 say, or the hand-off states it was not possible |

## 14. Acceptance criteria

- [ ] `PLAN-00004-AC-01` `cli-bot --shell` starts the loop, and `--help`
  lists `--shell`.
- [ ] `PLAN-00004-AC-02` `--shell` with each of `--interactive`, `--check`,
  `--models-benchmark`, `--dry-run`, `--session-show`, `--session-list`,
  and `--session-clear` is rejected by argument parsing.
- [ ] `PLAN-00004-AC-03` After `cd <folder>` and `X=1` on two lines, a
  third line sees both.
- [ ] `PLAN-00004-AC-04` `exit 3` ends the process with status 3 and no
  `Error:` line, within one second, with `sleep 5 &` still running.
  `/quit` and end of input end it with status 0.
- [ ] `PLAN-00004-AC-05` A bash process that is killed ends the shell with
  an error within one second.
- [ ] `PLAN-00004-AC-06` The session folder has mode `0700` while the
  shell runs and is gone after it ends.
- [ ] `PLAN-00004-AC-07` Every line in the STEP-03 table gets the result
  section 8 gives it.
- [ ] `PLAN-00004-AC-08` A typed `printf` line runs, and the mock server
  has received no request.
- [ ] `PLAN-00004-AC-09` For an unsettled line, one request carries the
  `classifier_model` tag; a `natural_language` verdict is followed by a
  planner request for the same line.
- [ ] `PLAN-00004-AC-10` A `shell` verdict for a line that is not
  read-only shows the three-way question; "cancel" runs nothing, and "run
  as typed" runs the line unchanged.
- [ ] `PLAN-00004-AC-11` A classifier that fails, times out, or answers
  neither word leads to the same question; without a terminal the line is
  not run and the next line is read.
- [ ] `PLAN-00004-AC-12` A natural-language line whose plan is a
  state-changing command is confirmed as in v0.4.1, and runs in the bash
  session: a planned `cd` changes the directory the next typed line sees.
- [ ] `PLAN-00004-AC-13` A failing command's error text appears in the
  advice request, cut to `advice_max_stderr_bytes`; with
  `capture_stderr = false` the request carries the command and status
  only.
- [ ] `PLAN-00004-AC-14` In `auto` mode one advice request follows a
  failure; in `ask` mode none until `??`; in `off` mode none.
- [ ] `PLAN-00004-AC-15` `false`, a `grep` with no match, and a status of
  130 produce no advice request.
- [ ] `PLAN-00004-AC-16` An advice call that returns an error status
  leaves the shell reading the next line.
- [ ] `PLAN-00004-AC-17` A fix runs only after a confirmation that the
  test observes, with `--yes` set as well as without.
- [ ] `PLAN-00004-AC-18` A refused fix, and a fix offered without a
  terminal, do not run; a fix that fails is followed by advice with no
  fix.
- [ ] `PLAN-00004-AC-19` `echo "a` followed by `b"` runs as one command.
- [ ] `PLAN-00004-AC-20` After a session with `history_size = 1000`, the
  history file exists with mode `0600` and holds the lines typed, except
  one that began with a space.
- [ ] `PLAN-00004-AC-21` A v0.4.1 config file loads, and every `[shell]`
  key has the default of REQ-10.
- [ ] `PLAN-00004-AC-22` A typed line is in the session file as a `typed`
  turn; it is absent with `remember_typed_commands = false`, with
  `--no-session`, and with a leading space; a v0.4.1 session file loads.
- [ ] `PLAN-00004-AC-23` Every integration test present at the baseline
  passes unmodified, apart from the `Cli` literal gaining a field.
- [ ] `PLAN-00004-AC-24` `just ci` exits 0, line coverage meets REQ-13,
  the documents of REQ-12 are updated, and the release draft exists.

## 15. Risks and mitigations

| Risk | Likelihood | Impact | Mitigation or test | Owner/step |
|---|---|---|---|---|
| A sentence that begins with a command is run as bash | Medium | High | The prose rule, then the model, then the user; anything not read-only is never run on a model's word alone | STEP-03, STEP-06; AC-07, AC-10 |
| A sentence slips past the prose rule, such as `kill 8080 now` | Medium | Medium | It runs as bash and fails harmlessly in most cases; advice then explains. The `?` prefix forces a request. The word list is a constant that is cheap to extend | STEP-03 |
| The loop behaves differently on bash 3.2 | Low | Medium | Only 3.2 features are used; not verified here, as no 3.2 is available. Backlog item for a macOS run | STEP-09 |
| Programs print plain error output because it is a pipe | High | Low | `capture_stderr = false`; documented; backlog item for a pseudo-terminal | D-07 |
| Error and normal output interleave slightly out of order | Low | Low | Error output is copied on arrival, unbuffered | STEP-04 |
| A typed secret reaches the history file, session memory, or the model | Medium | Medium | Leading space; `remember_typed_commands`; `advise_on_error`; owner-only files; documented | REQ-11, REQ-12 |
| Ctrl-Z stops cli-bot together with the command | Medium | Low | Documented as out of scope; `fg` in the outer shell resumes both | REQ-12 |
| The `rustyline` adapter cannot be covered without a terminal | High | Low | The adapter holds only the calls that need one; the gate is on the total | STEP-06 |
| Real-bash tests are slow or flaky in CI | Low | Medium | Fixed FIFO order, no sleeps on the test path, three repeated runs | STEP-04 |

## 16. Builder hand-off

- **Start condition:** User approval and a clean repository.
- **First step:** `PLAN-00004-STEP-01`.
- **Required sequence:** 01, 02, 03, 04, 05, 06, 07, 08, 09.
- **Parallel-safe work:** STEP-03 and STEP-05 touch separate files and
  could be done in either order after STEP-02.
- **Do not change:** approved scope, requirements, steps, acceptance
  criteria, or content outside Builder's permitted work-log area.
- **Escalate when:** a stop condition is met; a rule of section 8 proves
  wrong for a common command; a dependency fails the audit.
- **Completion hand-off:** changed files, tests run, the coverage figure,
  documents updated, backlog changes, and which manual checks were or
  were not possible.

<!-- BUILDER_WORK_LOG_START -->
## 17. Builder Work Log

> [!warning] Builder-maintained section
> Delivery Planner creates this section. After approval, Builder may update only
> this delimited section and the Builder-maintained front-matter fields. Builder
> must preserve prior entries and use UTC timestamps.

### Step status

| Step | Status | Started (UTC) | Completed (UTC) | Evidence | Builder notes |
|---|---|---|---|---|---|
| PLAN-00004-STEP-01 | not-started | — | — | — | — |
| PLAN-00004-STEP-02 | not-started | — | — | — | — |
| PLAN-00004-STEP-03 | not-started | — | — | — | — |
| PLAN-00004-STEP-04 | not-started | — | — | — | — |
| PLAN-00004-STEP-05 | not-started | — | — | — | — |
| PLAN-00004-STEP-06 | not-started | — | — | — | — |
| PLAN-00004-STEP-07 | not-started | — | — | — | — |
| PLAN-00004-STEP-08 | not-started | — | — | — | — |
| PLAN-00004-STEP-09 | not-started | — | — | — | — |

Allowed status values: `not-started`, `in-progress`, `blocked`, `completed`,
`skipped`. A skipped step requires explicit user approval recorded in Evidence.

### Execution log

| Timestamp (UTC) | Step | Event | Evidence or reference | Next action |
|---|---|---|---|---|

### Deviations and blockers

| Timestamp (UTC) | Step | Deviation or blocker | Impact | Decision required from |
|---|---|---|---|---|

None.

### Verification results

| Timestamp (UTC) | Step | Command or check | Result | Evidence |
|---|---|---|---|---|

### Completion summary

- **Implementation status:** `not-started`
- **Completed requirements:** None
- **Incomplete requirements:** All
- **Outstanding blockers:** None
- **Review request:** Not ready
<!-- BUILDER_WORK_LOG_END -->

## 18. Planning change log

| Timestamp (UTC) | Plan status | Change | Reason | Requested/approved by |
|---|---|---|---|---|
| 2026-11-29T07:47:34Z | draft | Plan created | Direct request to turn cli-bot into a shell that wraps bash; four design answers given the same day | User |

## 19. External references

None.

## 20. Confidence

**Medium.** Every affected source file was read, and the three mechanisms
the design rests on, the long-lived bash over FIFOs, Ctrl-C handling, and
the two dependencies, were tried outside the repository before the plan
was written. What remains uncertain is behaviour that needs a real
terminal (line editing, Ctrl-C at the prompt, editors) and bash 3.2,
neither of which the planning container has; and the baseline `just ci`
was not run, because its tools are not installed there. `planner_model` is
`null` because the hosted session does not allow a model identifier in a
repository artifact.
