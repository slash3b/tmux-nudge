# tmux-nudge

A Claude Code plugin that marks your tmux tab when Claude is done or needs you.

Running several Claude sessions in tmux windows? When one of them finishes, or
stops to ask for permission, its tab gets a small orange dot that slowly pulses until
you switch to it. Your window names stay as they are; no sounds, no background
processes, nothing to add to `tmux.conf`.

```
 1:k9s  2:api*  • 3:frontend  4:notes
                ↑ pulses orange ↔ pale orange every 2 seconds, gone once you open the tab
```

## Install

Inside Claude Code:

```
/plugin marketplace add slash3b/tmux-nudge
/plugin install tmux-nudge@tmux-nudge
```

Or from your shell:

```sh
claude plugin marketplace add slash3b/tmux-nudge
claude plugin install tmux-nudge@tmux-nudge
```

Then restart any Claude Code sessions that are already running.

## Try it

1. Start `claude` in a tmux window and give it something to do.
2. Switch to another window.
3. When Claude finishes, the first window's tab shows an orange `•`. Switch back and it's gone.

## How it works

- On Claude Code's `Stop` (finished) and `Notification` (waiting for a
  permission or an answer) hooks, `scripts/nudge.sh` rings the terminal bell
  inside Claude's pane.
- tmux flags that window, unless you're already looking at it, and clears the
  flag by itself when you switch to it. Any pane of a split window lights the
  window's tab.
- The plugin draws that flag as the marker. Outside tmux it does nothing.

## What it changes in tmux

Each time it rings, the script (re)applies these global settings to your
running tmux server. Your `tmux.conf` file is never modified.

| Setting | Value | Why |
| --- | --- | --- |
| `window-status-format` | your format, prefixed with `#{T:@claude_nudge_active}` | draws the marker; your theme is kept and tmux's own `!` bell flag is hidden |
| `@claude_nudge_active` | your `@claude_nudge` if you set one, otherwise the default marker | what gets drawn; `@claude_nudge` itself is only ever set by you |
| `bell-action` | `none` | no terminal beep on top of the marker |
| `window-status-bell-style` | `default` | no reverse-video highlight on the tab |
| `status-interval` | `1`, only while the marker is animated | redraws the status bar every second so the marker can blink |

A 1-second `status-interval` also makes tmux re-run any `#(...)` commands in
your status bar every second. If yours runs something heavy (battery, weather,
kube context), use a static marker (see below) and your interval is left alone.

## Customize

Set your own marker in `~/.tmux.conf`; the plugin won't overwrite it. It
takes effect the next time Claude rings.

```sh
# a static orange dot (doesn't touch status-interval)
set -g @claude_nudge '#{?window_bell_flag,#[fg=colour166]#[bold]•#[default] ,}'

# slower: pulse every 5 seconds
set -g @claude_nudge '#{?window_bell_flag,#[bold]#{?#{e|<:#{e|m:%S,10},5},#[fg=colour166],#[fg=colour216]}•#[default] ,}'

# a bigger circle that swaps filled/empty (sits low in some fonts, e.g. Fira Code)
set -g @claude_nudge '#{?window_bell_flag,#[fg=colour166]#[bold]#{?#{e|<:#{e|m:%S,4},2},●,○}#[default] ,}'

# a star in the tab's own colour
set -g @claude_nudge '#{?window_bell_flag,#{?#{e|<:#{e|m:%S,10},5},✦,✧} ,}'
```

`colour166` is orange and `colour216` pale orange; any tmux colour works (`red`, `colour33`, `#ff8700`).
`#[default]` switches back to the tab's normal style after the marker.

## Limitations

- Anything else that rings the bell in a window (a shell beep, say) also lights
  its tab.
- A split window has one tab, so one marker: it doesn't say which pane asked.
- `bell-action none` is global, so bells no longer reach your terminal.
- If you've turned off `monitor-bell`, tmux never flags the window and you'll
  see nothing.
- Reloading a `tmux.conf` that sets `status-interval` slows the blinking until
  Claude rings again and puts it back to 1 second.

## Requirements

- tmux 3.2 or newer (tested with 3.5a)
- Claude Code with plugin support
- bash

Tested on macOS; it uses nothing macOS-specific, so Linux should work too.

## Uninstall

```
/plugin uninstall tmux-nudge@tmux-nudge
/plugin marketplace remove tmux-nudge
```

Restart any Claude Code sessions that are still running; until then they keep
the hook and re-apply the settings.

The tmux settings above stay until tmux restarts. To reset them right away:

```sh
tmux set -gwu window-status-format \; set -gwu window-status-bell-style \; set -gu bell-action \; set -gu status-interval \; set -gu @claude_nudge \; set -gu @claude_nudge_active
tmux source-file ~/.tmux.conf
```

## Development

```sh
tests/test.sh
```

Runs `scripts/nudge.sh` against a throwaway tmux server; your own tmux is not
touched.

## License

MIT
