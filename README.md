# Omarchy Agent Sidebar

Your Omarchy default coding agent (`omarchy default agent`) as a sidebar on one
key, with a searchable list of saved sessions when that agent is Claude Code.

It's an add-on to the [Sidebar plugin](https://github.com/motorstreak/omarchy-sidebar),
which it needs: the agent is one of your sidebars there (`Super + Tab` cycles
through it with the others, `Super + Alt + T` picks its theme), with a
remembered place of its own.

## Install

```bash
omarchy plugin add https://github.com/motorstreak/omarchy-sidebar.git --enable
omarchy plugin add https://github.com/motorstreak/omarchy-agent-sidebar.git --enable
```

Update with `omarchy plugin update agent-sidebar`; if an update changes a
`.qml` file, also run `omarchy restart shell`. Remove it with
`omarchy plugin remove agent-sidebar`; running agent windows stay, as ordinary
sidebars.

## Keys

| Key | Action |
|---|---|
| `Super + Alt + A` | Make the agent a sidebar and show it (launching it if needed); hide it if it's already showing |
| `Super + Alt + C` | Claude: the session list (below). Other agents: close the running one and start it fresh |
| `Super + Alt + R` | The agent sidebar back at its default size, against its edge at full height (forgets where you moved it; the edge stays) |

None of these is one of Omarchy's keys, so Omarchy's own (`Super + A` select
all, `Super + Shift + A` ChatGPT, `Super + Escape` system menu) keep working.
In the sidebar, every key of the Sidebar plugin works as in any other sidebar.

## The session list

`Super + Alt + C` lists the sessions the sidebar started, newest first (the
newest 100, plus every one in a category). The search line at the top of the
sessions is also the new session: it's chosen until you go down to a session.

- The cursor starts on the search line (on the waiting question instead, when
  there is one). `Enter` on the search line starts a new session, named with what you've
  typed, or else the date and time, in the category chosen. A click on the
  search line does the same.
- Type to search the sessions' names and prompts (every word, any order); the
  list filters as you type. `Down` goes to the sessions, `Enter` opens one; `Up`
  from the first goes back to the search line.
- Pick a session to go back to it: a running one comes back as it was, one
  that isn't running is resumed.
- `Up`/`Down` (or `Tab`), `Page Up`/`Page Down` move; `Escape` clears the
  search, then closes; `Ctrl + U` clears the search, `Ctrl + Backspace`
  removes a word; a click picks a row, a click outside closes.

The session before a new one keeps running, hidden (closed only if it has no
message yet), and is in the list to come back to. Each running session is also
one of your sidebars for `Super + Tab`. Sessions show up once they have a
message, and in Claude's `/resume` picker too; renaming one with Claude's
`/rename` keeps it in the list.

### Categories

The column at the left has your categories. The one chosen there is what's
listed and searched, and a new session started there goes in it. The list
opens on **All sessions**, where each session's category is beside its time. A
session is in one category or none. The line at the foot says what the keys do.

- `Left` goes to the categories, `Up`/`Down` choose one, `Right` or `Enter` goes
  back to its sessions (`Enter` again starts a new one in it). Or click one.
- **+** at the top of the column (or `Ctrl + N`, anywhere in the list) makes
  one: type its name, `Enter`. Drop a session on **+** to put it in a new one.
- To move a session, drag it onto a category; or press `Ctrl + M` on it (or
  right-click it), choose a category (or **No category**; `Ctrl + N` for a new one)
  and press `Enter`.
- A session in no category is put in one for you when its window closes (or
  Claude quits): Claude Haiku reads its name and prompts and picks the category
  that fits, or none. A session started from a handed-off question is put in
  one straight away, from the question. A session you've put in a category (or
  in none) by hand is left as it is.
- In the categories, `F2` renames and `Delete` deletes (asking first), as do the
  pencil and bin on the row under the pointer. Deleting a category keeps its
  sessions, in no category.

## Claude Code

Omarchy's launcher can't pass Claude session options, so Claude is run
directly, pinned to one session: closing the sidebar and pressing `Super + Alt + A`
resumes the same conversation. It uses your normal Claude settings rather than
the auto permission mode Omarchy's launcher starts Claude in, and Claude's
"Auto (match terminal)" theme, so it goes light or dark with the theme the
Sidebar plugin's `Super + Alt + T` gives it, even in a session already running.

Other agents start through Omarchy's own launcher, exactly as
`Super + Shift + Ctrl + A` starts them. With no default agent set, `Super + Alt + A`
opens Omarchy's agent chooser.

### Handing off a new topic

Claude (or anything else) can leave a question waiting for a session of its
own:

```bash
echo "How do I set the MTU on wg0?" | ~/.config/omarchy/plugins/agent-sidebar/bin/agent-sidebar handoff "NordVPN MTU on wg0"
```

A menu asks straight away: `Enter` (**Start it now**) opens the new session
with the question already sent. **Later** (or `Escape`) leaves it waiting: for
the next hour, the session list offers **Start "NordVPN MTU on wg0" with your
question** at the top, highlighted, so `Super + Alt + C`, `Enter`
starts it. `handoff --no-ask NAME` skips the menu.

### Sessions on more than one machine

If a `claude-sync` command is on your `PATH`, it keeps sessions the same
across machines, and a session is open on only one machine at a time. Before
Claude starts on a session, the sidebar runs `claude-sync open ID DIR`. Claude
starts only once that succeeds: the machine that has the session open handed
it over, and the session is up to date here. If it fails, the terminal says
why and offers `O` to open the session anyway. While Claude runs,
`claude-sync watch ID DIR PID` hands the session over when another machine
asks for it. The watcher waits until Claude is idle, then quits it, and the
terminal shows **Moved to *machine*. Press Enter to take it back.** When
Claude exits, `claude-sync close ID DIR` uploads the session. Without
`claude-sync`, none of this runs.

## Configure

Create `~/.config/omarchy/agent-sidebar.lua` returning the options to change,
then reload Hyprland (`hyprctl reload`). All options, with their defaults:

```lua
return {
  class = "sidebar.agent",          -- window class of the agent's terminal
  toggle = "SUPER + ALT + A",
  sessions = "SUPER + ALT + C",   -- false: no session list key
  reset = "SUPER + ALT + R",
  escape = false,                   -- true: Super + Escape in it hides it (instead of the system menu)
  open_as = "sidebar",              -- or "tiled", "floating", "popped" (Super + O's), "docked" (Dock plugin)
  touchpad_scroll = 3.0,            -- trackpad scrolling speed in its windows; false: Hyprland's
}
```

`open_as` picks how the agent's windows open. Outside a sidebar, `Super + Alt + A`
goes to the agent's window (bringing up its workspace) and, pressed there,
back to the window you were in. With the Window Style plugin it's also on its
panel's All windows tab, as "Agent opens as", which saves it here.

`touchpad_scroll` matters because Omarchy speeds up trackpad scrolling only in
windows with its terminals' class (foot's 1.5), and the agent's terminal has its
own. Without it, a trackpad scrolls the agent at the bare touchpad rate, which
feels like lag in a full-screen agent such as Claude Code.

Any key can be set to `false` to leave it unbound. Mistakes in the file are
shown as an "Agent Sidebar" notification. The look of the sidebar itself
(width, border, dim, drawer) is the Sidebar plugin's, in
`~/.config/omarchy/sidebar.lua`.

## Requirements

The Sidebar plugin 0.23.0 or later, and a default agent installed
(`omarchy default agent`). Like Omarchy's own agent launcher, it runs in
`~/Work` if that exists, otherwise in your home folder.

## How it works

Like the Sidebar plugin, its service loads `hypr/agent.lua` into the running
Hyprland with `hyprctl eval`, at start and after every config reload. It adds
the agent to the Sidebar plugin as a kind of sidebar (`SIDEBAR_KINDS`), opens
its windows floating on `special:sidebar` for the Sidebar plugin to take in,
and binds the keys. `bin/agent-sidebar` starts the agent and gathers the
session list, which `SessionPicker.qml` shows. State (the pinned Claude
session, the sessions started here, their categories) lives in
`$XDG_STATE_HOME/omarchy-agent-sidebar/` (normally `~/.local/state`); before
this plugin it was the Sidebar plugin's `omarchy-sidebar/agent`, which is moved
over on first run. `sessions` and `categories` there only ever get lines added,
so two machines' copies can be merged by keeping the lines of both.
