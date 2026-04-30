---
name: parallel-tmux
description: Run multiple shell commands in parallel, each in its own tmux window so the user can `tmux attach` to watch live progress; killing the parent kills all children, and per-command stdout is replayed at the end. Use when the user asks to run several commands concurrently, especially long-running ones (builds, test suites, deploys, batched jobs).
---

# parallel-tmux

Generate a bash script — based on the bundled template — that runs N commands in parallel, with each command living in its own tmux window for live observation.

## When to use

Use this skill when the user wants to:
- run **two or more** commands concurrently
- watch progress live (tmux is the affordance)
- get clean per-command stdout aggregated at the end
- have killing the parent kill all the children

Don't use it for a single command, for tasks that already have their own dashboard (e.g. `npm run dev` with built-in HMR output), or when the user explicitly wants something simpler like `&` + `wait`.

## How to use

1. Read `template.bash` (in this skill's directory).
2. Copy it to a new file in the user's working directory (e.g. `run-parallel.bash`).
3. Replace the `CMDS=(...)` array with the actual commands. One quoted string per command — full bash syntax (pipes, `&&`, redirects) is fine because each entry is run by a per-command bash runner script.
4. Make it executable (`chmod +x`) and tell the user the attach command (`tmux attach -t par-<NNNN>` — the script prints this on startup).
5. Run it (or hand it to the user to run).

Don't re-derive the script from scratch. The template handles several non-obvious gotchas; preserve them.

## Why the template looks the way it does (do not "simplify" these)

- **Per-command runner script written to disk, then exec'd by tmux.** tmux launches windows via the user's login shell (often fish or zsh). Inlining bash syntax into `tmux new-window "..."` breaks under fish. Writing a `#!/usr/bin/env bash` script and pointing tmux at the path sidesteps the host shell entirely.
- **`${PIPESTATUS[0]}`, not `ec=$?` before the pipe.** The left-hand side of a pipeline runs in a subshell, so `ec=$?` set there is lost. Use `PIPESTATUS` after the pipe.
- **No `sleep infinity` placeholder window.** macOS BSD `sleep` rejects `infinity`, the placeholder dies, the session collapses, and subsequent `tmux new-window` calls fail silently — leaving the parent waiting forever for `.done` markers that never appear. The template instead creates the session with the first real command and appends the rest as windows.
- **Marker file polling, not `wait` on PIDs.** The processes live under tmux's server, not under the parent's process group, so `wait` won't see them. Each runner writes `<prefix>-<i>.done` containing the exit code; the parent polls.
- **Trap on `EXIT INT TERM` calls `tmux kill-session`.** Same reason — children aren't in the parent's group, so we have to clean them up explicitly.
- **`[finished — press enter to close]` pause** keeps the final screen visible if the user is attached. Removing it makes windows vanish the instant they finish.
- **Session name `par-NNNN` (4-digit random) and tmp files prefixed with the same tag.** Lets multiple instances coexist and makes leftover files easy to identify.

## Customization knobs

- **Auto-close windows on completion** (instead of waiting on enter): drop the trailing `echo … read -r _` lines from the per-command runner.
- **Different tmp location**: change `TMPDIR=$(mktemp -d)` to a fixed path if the user wants to inspect outputs later.
- **Capture exit codes only, no replay**: skip the final `cat "$PREFIX$i.out"` loop; the `.done` files still hold each exit code.
- **Stagger startup**: insert a `sleep` before each `tmux new-window` if commands hammer the same resource at startup.

## Example interaction

User: "run `npm run build`, `npm test`, and `cargo check` at the same time so I can watch them"

You:
1. Copy `~/.claude/skills/parallel-tmux/template.bash` to `./run-parallel.bash`.
2. Edit `CMDS=(...)` to:
   ```bash
   CMDS=(
     "npm run build"
     "npm test"
     "cargo check"
   )
   ```
3. `chmod +x run-parallel.bash`.
4. Tell the user: "Run `./run-parallel.bash`. While it's running, attach in another terminal with the `tmux attach -t par-NNNN` line it prints. Ctrl-C in the parent terminal kills everything."

## Requirements

- `tmux` installed and on `PATH`.
- `bash` (the script uses `PIPESTATUS` and `${!ARRAY[@]}`, both bash-isms).
- Works on macOS and Linux.
