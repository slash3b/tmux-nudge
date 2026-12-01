#!/usr/bin/env bash
# tmux-nudge: mark this tmux window's tab when Claude Code needs you.
#
# Wired to Claude Code's Stop and Notification hooks. It rings the bell in the
# pane Claude runs in; tmux then flags the window (unless you are looking at
# it) and clears the flag when you switch to it. Each run also (re)applies the
# small bit of tmux config that draws the marker, so a config reload heals on
# the next ring. Prints nothing, always exits 0.

[ -n "${TMUX:-}" ] && [ -n "${TMUX_PANE:-}" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

# A bold • pulses orange / pale orange every 2 seconds on flagged windows.
# The bullet is the one dot most fonts centre on the text. Override in
# tmux.conf with: set -g @claude_nudge '...'
default_marker='#{?window_bell_flag,#[bold]#{?#{e|<:#{e|m:%S,4},2},#[fg=colour166],#[fg=colour216]}•#[default] ,}'
# What 0.1.0 stored in @claude_nudge. It was never the user's choice; drop it.
v1_marker='#{?window_bell_flag,#{?#{e|<:#{e|m:%S,4},2},✦,✧} ,}'

{
	# @claude_nudge is yours; @claude_nudge_active is what gets drawn: your
	# marker if you set one, otherwise this version's default.
	marker=$(tmux show -gqv @claude_nudge)
	if [ "$marker" = "$v1_marker" ]; then
		tmux set -gu @claude_nudge
		marker=
	fi

	if [ -z "$marker" ]; then
		marker=$default_marker
	fi

	tmux set -g @claude_nudge_active "$marker"

	# Put the marker in front of the existing format (keeps themes intact) and
	# hide tmux's own "!" bell flag, which the marker replaces. Also drop the
	# 0.1.0 prefix if it is still there.
	format=$(tmux show -gwv window-status-format)
	case $format in
	*@claude_nudge_active*) ;;
	*)
		format=$(printf '%s' "$format" | sed -e 's/#{T:@claude_nudge}//g' -e 's/#{window_flags}/#{s|!||:window_flags}/g')
		tmux set -gw window-status-format "#{T:@claude_nudge_active}$format"
		;;
	esac

	tmux set -g bell-action none # no terminal beep, just the marker
	tmux set -gw window-status-bell-style default

	# Only an animated (clock-based) marker needs a redraw every second; a
	# static marker leaves your status-interval, and your #() widgets, alone.
	case $marker in
	*%*) tmux set -g status-interval 1 ;;
	esac

	tty=$(tmux display -p -t "$TMUX_PANE" '#{pane_tty}')
	if [ -w "$tty" ]; then
		printf '\a' >"$tty"
	fi
} >/dev/null 2>&1

exit 0
