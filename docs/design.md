# tmux-nudge — design

## Why

People running several Claude Code sessions in tmux windows hear (or get) a
notification when Claude finishes, but can't tell *which* tab wants them. The
tab itself should show a quiet, slowly changing marker until they look at it.

## Goals

- When Claude finishes a turn (`Stop`) or waits on the user (`Notification`:
  permission prompt, question, idle), its tmux window's tab shows a marker.
- The marker animates slowly: a bold `•` pulses orange / pale orange every 2
  seconds. History: `✦`/`✧` in 0.1.0 (hard to spot), orange `●`/`○` in 0.2.0
  (sits low in fonts like Fira Code). The bullet is drawn centred on the text in
  most fonts, and one glyph avoids borrowing a missing partner from a fallback.
- The marker clears when the user switches to that tab.
- Any pane in a split window can light its window's tab.
- Install is two `/plugin` commands; no hand edits to `tmux.conf` or
  `settings.json`.

## Non-goals / anti-goals

- No renaming of windows (user-chosen names must survive).
- No sound (other tools do that); the plugin must not add a terminal beep.
- No background processes, daemons, or state files.
- No clobbering of an existing `window-status-format` (themes must survive).
- Not telling *which pane* in a split window asked.

## Approaches considered

1. **tmux bell flag (picked).** The hook rings the bell in Claude's pane;
   tmux sets `window_bell_flag` on the window (only if it isn't the one being
   viewed) and clears it on its own when the window is selected. Almost no code,
   no clean-up logic. Trade-off: any other bell in that window lights it too.
2. Custom window option set/cleared by Claude hooks. Only Claude can light it,
   but needs clearing logic. Rejected: more code for little gain.
3. Renaming the window. Rejected: overwrites user-chosen names.

Packaging considered: Claude plugin only (picked), tmux plugin + Claude plugin,
or a tmux plugin editing Claude's `settings.json` (rejected: fragile). The
marker only matters while Claude runs, so the Claude plugin carries the tmux
look too and re-applies it on every ring.

## Design

- `scripts/nudge.sh`, run on `Stop` and `Notification`:
  - Does nothing (exit 0, no output) when not inside tmux.
  - Sets internal option `@claude_nudge_active` on every run: the user's
    `@claude_nudge` if set (customization hook, never written by the plugin),
    otherwise the current default. So a new default reaches existing installs.
  - Prepends `#{T:@claude_nudge_active}` to the global `window-status-format`
    unless it already contains it; also rewrites `#{window_flags}` to
    `#{s|!||:window_flags}` to hide tmux's own `!` bell flag.
  - Cleans up 0.1.0 state: drops its `#{T:@claude_nudge}` prefix and unsets
    `@claude_nudge` when it holds the 0.1.0 default (0.1.0 wrote it there).
  - Sets `bell-action none` (no terminal beep), `window-status-bell-style
    default` (no reverse-video highlight), and `status-interval 1`
    (animation) only when the marker is clock-based (contains `%`), so a
    static marker leaves the user's interval and `#()` widgets alone.
  - Writes `\a` to `#{pane_tty}` of `$TMUX_PANE`.
  - Silent and always exits 0; never blocks Claude.
- `hooks/hooks.json` wires the script to `Stop` and `Notification`.
- `.claude-plugin/plugin.json` + `.claude-plugin/marketplace.json` (source
  `./`) so the repo is its own marketplace:
  `/plugin marketplace add slash3b/tmux-nudge`.
- `tests/test.sh` runs the script against a throwaway tmux server.
- Public GitHub repo `slash3b/tmux-nudge`, MIT, README with install,
  customization, what it changes in tmux, uninstall.

## Known trade-offs

- Settings applied by the plugin aren't in `tmux.conf`; reloading a config
  that sets `status-interval` slows the animation until Claude next rings.
- `bell-action none` is global: other programs' bells no longer reach the
  terminal (they still light the tab).
- After uninstalling, the tmux settings stay until tmux restarts or the user
  resets them (README lists the commands).
