#!/bin/bash
# Tests of agent-needs-you and install.sh. Nothing is sent and no real
# settings are touched. Run: bash tests/run.sh
set -euo pipefail
here="$(dirname "$(readlink -f "$0")")"
tool="$here/../agent-needs-you"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/claude/sessions"

# A window list in which this test's own shell is the "terminal" on workspace 4.
cat >"$t/bin/hyprctl" <<S
#!/bin/bash
case "\$1" in
  clients) echo '[{"pid":1,"address":"0xa","workspace":{"name":"1"},"mapped":true},{"pid":$$,"address":"0xb","workspace":{"name":"4"},"mapped":true}]' ;;
  activewindow) cat "$t/active" ;;
esac
S
chmod +x "$t/bin/hyprctl"
echo '{"address":"0xa"}' >"$t/active"
echo '{"sessionId":"s-1","name":"Fix the login page"}' >"$t/claude/sessions/1.json"
export PATH="$t/bin:$PATH" CLAUDE_CONFIG_DIR="$t/claude" XDG_RUNTIME_DIR="$t"

fails=0
check() { # what expected actual
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: expected $2, got $3"; fails=$((fails + 1)); fi
}
hook() { # event kind session message
  jq -nc --arg e "$1" --arg k "$2" --arg s "$3" --arg m "$4" \
    '{hook_event_name: $e, session_id: $s, cwd: "/work/my-project", message: $m} + (if $k == "" then {} else {notification_type: $k} end)' | "$tool" --dry-run
}

out=$(hook Notification permission_prompt s-1 "Claude needs your permission to use Bash")
check "a permission prompt: the workspace of the terminal, the session's name, sticky" \
  "headline: Claude needs your permission on workspace 4|body: Fix the login page | Claude needs your permission to use Bash|window: 0xb|sticky: yes" "${out//$'\n'/|}"
out=$(hook Notification idle_prompt s-2 "Claude is waiting for your input")
check "waiting for input: the folder when the session has no name, not sticky" \
  "headline: Claude waits for you on workspace 4|body: my-project | Claude is waiting for your input|window: 0xb|sticky: no" "${out//$'\n'/|}"
out=$(hook Notification "" s-2 "Claude needs your permission to use Write")
check "no kind given: read from the message" "headline: Claude needs your permission on workspace 4" "${out%%$'\n'*}"
check "news that needs no answer: nothing" "" "$(hook Notification auth_success s-1 "Signed in")"
check "any other event takes the notification away" "close" "$(hook PostToolUse "" s-1 "")"
out=$(hook Stop "" s-1 "")
check "the end of a turn: told at once, not a minute later" \
  "headline: Claude waits for you on workspace 4|body: Fix the login page | Claude has finished and is waiting for your input|window: 0xb|sticky: no|sent: once the turn has stayed ended" "${out//$'\n'/|}"

# The real run, with a stand-in for the sender that records what it was given.
cat >"$t/bin/omarchy-notification-send" <<S
#!/bin/bash
echo sent >>"$t/sent"
echo 7
S
chmod +x "$t/bin/omarchy-notification-send"
real() { # event kind session
  jq -nc --arg e "$1" --arg k "$2" --arg s "$3" \
    '{hook_event_name: $e, session_id: $s, cwd: "/work/my-project", message: "Claude is waiting for your input"} + (if $k == "" then {} else {notification_type: $k} end)' | AGENT_NEEDS_YOU_SETTLE=0.3 "$tool"
}
sent() { grep -c . "$t/sent" 2>/dev/null || true; }
real Stop "" s-3; sleep 0.8
check "a turn that stayed ended is told" "1" "$(sent)"
real Notification idle_prompt s-3
check "Claude Code's own notice a minute later adds nothing" "1" "$(sent)"
real UserPromptSubmit "" s-3
real Stop "" s-3; real PostToolUse "" s-3; sleep 0.8
check "a turn that went back to work is not told" "1" "$(sent)"
real Notification idle_prompt s-3
check "waiting with no end of turn seen: told as before" "2" "$(sent)"
echo '{"address":"0xb"}' >"$t/active"
real Stop "" s-4; sleep 0.8
echo '{"address":"0xa"}' >"$t/active"
real Notification idle_prompt s-4
check "a turn that ended in front of you is not told after you left" "2" "$(sent)"
real UserPromptSubmit "" s-4
real Stop "" s-4
echo '{"address":"0xb"}' >"$t/active"; sleep 0.8
echo '{"address":"0xa"}' >"$t/active"
real Notification idle_prompt s-4
check "a turn you came to see before it was told is not told later" "2" "$(sent)"
real UserPromptSubmit "" s-4
real Notification idle_prompt s-4
check "the next wait, not seen, is told again" "3" "$(sent)"
echo '{"address":"0xb"}' >"$t/active"
check "the terminal is the window in use: nothing" "nothing: the terminal is the window in use" "$(hook Notification permission_prompt s-1 "x")"
check "no session: nothing" "" "$(echo '{}' | "$tool" --dry-run)"
check "not JSON: nothing, no error" "0" "$(echo 'oops' | "$tool" --dry-run >/dev/null 2>&1; echo $?)"

# install.sh on a settings file of its own
s="$t/settings.json"
echo '{"model":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"/other/hook"}]}]}}' >"$s"
AGENT_NEEDS_YOU_SETTINGS="$s" "$here/../install.sh" >/dev/null
check "install adds the five hooks and keeps the others" "5 2 x" \
  "$(jq -r '"\(.hooks | length) \(.hooks.Stop | length) \(.model)"' "$s")"
AGENT_NEEDS_YOU_SETTINGS="$s" "$here/../install.sh" >/dev/null
check "installing twice adds nothing" "2 1" "$(jq -r '"\(.hooks.Stop | length) \(.hooks.Notification | length)"' "$s")"
AGENT_NEEDS_YOU_SETTINGS="$s" "$here/../install.sh" --remove >/dev/null
check "remove leaves the settings as they were" '{"model":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"/other/hook"}]}]}}' "$(jq -c . "$s")"

((fails == 0)) && echo "all passed" || { echo "$fails failed"; exit 1; }
