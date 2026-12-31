# taomarchy-agent-needs-you

A desktop notification when a coding agent's session waits for you, saying
which workspace it is on.

With several agent sessions on several workspaces, one of them stops at a
permission prompt or a question and nothing tells you: you find out when you
look at its terminal. With this tweak Omarchy shows a notification:

> **Claude needs your permission on workspace 2**
> Fix the login page
> Claude needs your permission to use Bash

- It is sent for a permission prompt, a question the agent asks, and a
  session that has finished its turn and waits for your input. The last one
  comes three seconds after the turn ends, not after the minute Claude Code
  itself lets pass before it says so.
- It names the workspace of the session's terminal and the session (its name
  in Claude Code, else its folder).
- A click on it goes to that terminal.
- A permission prompt or a question stays on screen until you answer; the
  notification goes away by itself once you have, or once the agent moves on.
  "Waits for your input" is an ordinary notification that fades.
  With [Notification center](https://github.com/praxis-dev/taomarchy-notification-center)
  installed, it leaves the screen after five seconds like every other card
  and waits in the bell's list instead, where it still goes away by itself.
- Nothing is sent while the session's terminal is the window you are using.
  A turn that ended while you were looking at it is not told afterwards
  either, when you have moved to another window: you have read it.
- No sound: Omarchy's notifications are silent.
- For Claude Code. Made and tested on Omarchy 4.6.1 with Claude Code 2.1.

## Install

```bash
git clone https://github.com/praxis-dev/taomarchy-agent-needs-you ~/.local/share/taomarchy-agent-needs-you
~/.local/share/taomarchy-agent-needs-you/install.sh
agent-needs-you --test
```

It links `agent-needs-you` into `~/.local/bin` and adds it to the hooks in
Claude Code's user settings, `~/.claude/settings.json` (a copy of the file as
it was is kept beside it; other hooks stay). Sessions started afterwards
notify; restart a running session for it to pick the hooks up.

To add the hooks by hand instead, `./install.sh --print` prints them.

Needs `jq`.

## Uninstall

```bash
~/.local/share/taomarchy-agent-needs-you/install.sh --remove
```

## Settings

Environment variables, set where Claude Code is started:

- `AGENT_NEEDS_YOU_ALWAYS=1`: notify also when the terminal is the window in
  use.
- `AGENT_NEEDS_YOU_NAME`: what to call the agent in the notification
  (default `Claude`).

## How it works

Claude Code runs the command on its `Notification` hook with the reason
(`permission_prompt`, `elicitation_dialog`, `idle_prompt`). The command walks
up its own parents until it meets a process that owns a window, which is the
terminal, and asks Hyprland for that window's workspace; a terminal that is
not a parent (a terminal server, a multiplexer started from it) is found by
the systemd unit the session runs in. The other hooks (`UserPromptSubmit`,
`PostToolUse`, `SessionEnd`) run the same command, which then closes
the notification it sent for that session.

The end of a turn is the `Stop` hook. Another `Stop` hook may send the agent
back to work, so the command waits three seconds (`AGENT_NEEDS_YOU_SETTLE`)
on its own, after the hook has returned, and sends the notification only if
no other event of the session came in between. Claude Code's own
`idle_prompt` a minute later is then left out; it is still used when no end
of a turn was seen.

A session without a window (one that runs under a detached multiplexer or as
a service) is notified without a workspace.
