#!/usr/bin/env bash
# Template: run multiple commands in parallel inside a tmux session.
# - Each command runs in its own tmux window (named 0, 1, 2, ...).
# - User can `tmux attach -t <session>` to watch live progress.
# - Killing this script (Ctrl-C / SIGTERM) kills the whole tmux session.
# - On completion, each command's stdout+stderr is replayed in order.
#
# To adapt: replace the CMDS array. Everything else can stay as-is.

set -uo pipefail

TAG="par-$(printf '%04d' $((RANDOM % 10000)))"
SESSION="$TAG"
TMPDIR=$(mktemp -d)
PREFIX="$TMPDIR/$TAG-"

cleanup() {
  tmux kill-session -t "$SESSION" 2>/dev/null
  rm -rf "$TMPDIR"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

CMDS=(
  "sleep 3 && echo hello from A"
  "sleep 5 && echo hello from B"
  "sleep 2 && echo hello from C"
)

for i in "${!CMDS[@]}"; do
  cmd="${CMDS[$i]}"
  out="$PREFIX$i.out"
  done_marker="$PREFIX$i.done"
  script="$PREFIX$i.sh"
  : > "$out"

  # write a real bash runner per command — avoids relying on tmux's
  # default-shell (which may be fish/zsh and won't grok bash syntax)
  cat > "$script" <<EOF
#!/usr/bin/env bash
{ $cmd; } 2>&1 | tee '$out'
ec=\${PIPESTATUS[0]}
echo "\$ec" > '$done_marker'
echo
echo '[finished — press enter to close]'
read -r _
EOF
  chmod +x "$script"

  if [ "$i" = 0 ]; then
    # create the session with the first real window — no placeholder
    # (BSD sleep on macOS rejects "sleep infinity", which would kill it)
    tmux new-session -d -s "$SESSION" -n "$i" "$script"
  else
    tmux new-window -t "$SESSION" -n "$i" "$script"
  fi
done

echo "tmux session: $SESSION   (attach with:  tmux attach -t $SESSION)"

# wait for all commands to finish (markers are written before the read prompt)
for i in "${!CMDS[@]}"; do
  while [ ! -f "$PREFIX$i.done" ]; do sleep 0.3; done
done

# replay captured stdout
rc=0
for i in "${!CMDS[@]}"; do
  ec=$(cat "$PREFIX$i.done")
  echo "===== [$i] ${CMDS[$i]} (exit $ec) ====="
  cat "$PREFIX$i.out"
  [ "$ec" -ne 0 ] && rc=1
done
exit $rc
