#!/bin/bash
# Installs agent-needs-you for the current user, or removes it.
#   ./install.sh            install
#   ./install.sh --remove   remove
# Install: links the command into ~/.local/bin and adds it to the hooks of
# Claude Code's user settings (~/.claude/settings.json; a copy of the file as
# it was is kept beside it). Sessions started after that notify; a session
# that is running picks the hooks up when it is restarted.
#   ./install.sh --print    only print the hooks, to add them by hand
set -euo pipefail
here="$(dirname "$(readlink -f "$0")")"
link="$HOME/.local/bin/agent-needs-you"
settings="${AGENT_NEEDS_YOU_SETTINGS:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json}"

# Asked for you: a permission prompt, a question, waiting for input.
# Answered or moving again: every other event takes the notification away.
hooks=$(jq -n --arg cmd "$link" '{
  Notification: [{ matcher: "permission_prompt|idle_prompt|elicitation_dialog", hooks: [{ type: "command", command: $cmd, timeout: 10 }] }],
  UserPromptSubmit: [{ hooks: [{ type: "command", command: $cmd, timeout: 5 }] }],
  PostToolUse: [{ hooks: [{ type: "command", command: $cmd, timeout: 5 }] }],
  Stop: [{ hooks: [{ type: "command", command: $cmd, timeout: 5 }] }],
  SessionEnd: [{ hooks: [{ type: "command", command: $cmd, timeout: 5 }] }]
}')

# Every hook group that runs this command, out of the settings.
without='.hooks = ((.hooks // {}) | with_entries(.value |= map(select(any(.hooks[]?; .command == $cmd) | not))) | with_entries(select(.value | length > 0)))
         | if .hooks == {} then del(.hooks) else . end'

write() { # jq program, then its arguments
  local new
  new=$(jq --arg cmd "$link" "$@" "$settings")
  [[ $new == "$(jq . "$settings")" ]] && return 0
  cp -p "$settings" "$settings.bak.$(date +%s)"
  printf '%s\n' "$new" >"$settings.new"
  mv "$settings.new" "$settings"
}

case ${1:-} in
  --print)
    jq -n --argjson hooks "$hooks" '{ hooks: $hooks }'
    exit 0
    ;;
  --remove)
    [[ -f $settings ]] && write "$without"
    [[ -n ${AGENT_NEEDS_YOU_SETTINGS:-} ]] || { [[ $(readlink -f "$link") == "$here/agent-needs-you" ]] && rm -f "$link"; }
    echo "Removed."
    exit 0
    ;;
esac

type -P jq >/dev/null || { echo "agent-needs-you needs the command 'jq'." >&2; exit 1; }
if [[ -z ${AGENT_NEEDS_YOU_SETTINGS:-} ]]; then
  mkdir -p "$(dirname "$link")"
  ln -sfn "$here/agent-needs-you" "$link"
fi
mkdir -p "$(dirname "$settings")"
[[ -f $settings ]] || echo '{}' >"$settings"
write --argjson add "$hooks" "$without"' | reduce ($add | to_entries[]) as $e (.; .hooks[$e.key] = ((.hooks[$e.key] // []) + $e.value))'
echo "Installed. Try it: agent-needs-you --test"
