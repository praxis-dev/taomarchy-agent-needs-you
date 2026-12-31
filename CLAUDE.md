# taomarchy-agent-needs-you

Public, open source, part of taomarchy (interface tweaks for Omarchy). Keep
every detail of a real setup out of code, tests, commits and the README: no
user or host names, no paths of a real home folder, no accounts, no session
or project names of a real person.

- One script, `agent-needs-you` (bash and `jq`), run by Claude Code's hooks.
  `install.sh` links it into `~/.local/bin` and merges the hooks into
  `~/.claude/settings.json`; it must stay idempotent and leave every other
  hook alone (`tests/run.sh` checks both).
- It runs on every tool call (`PostToolUse`), so the path for "not a
  Notification event" must stay cheap: one `jq`, one file test.
- It must never print to standard output as a hook (Claude Code reads the
  output of `UserPromptSubmit` hooks into the conversation) and never exit
  non-zero (a failing `Stop` hook is shown to the user).
- What it stands on, to recheck after a Claude Code or Omarchy update: the
  hook input fields `hook_event_name`, `notification_type`, `session_id`,
  `cwd`, `message`; the kinds `permission_prompt`, `idle_prompt`,
  `elicitation_dialog`; the session records `~/.claude/sessions/*.json` with
  `sessionId` and `name` (not a documented format: without it the folder name
  is shown); `omarchy-notification-send` with `-r`, `-p`, `--sticky`, `--exec`;
  terminals running in an `app-*` systemd unit of their own.
- Tests: `bash tests/run.sh`. By hand, without sending: pipe a hook's JSON
  into `agent-needs-you --dry-run`. `agent-needs-you --test` sends a real
  notification to the desktop.
- Inside `agent-workspace desktop` the windows have no process id, so the
  workspace cannot be found there; test the mapping with `--dry-run` from a
  real terminal.
- The end of a turn (`Stop`) is told by a detached second run (`--later`),
  so the hook itself returns at once. Its state is two files next to the
  session's id file: `.ended` (a turn end waits to be told) and `.told` (it
  was, or it ended with the terminal in use, so `idle_prompt` adds nothing); every other event removes both.
- The README is the user's page: what changes for them, install, uninstall.
