#!/usr/bin/env bash
# Runs scripts/nudge.sh against a throwaway tmux server and checks the result.
# Your own tmux server is never touched.
#
# Usage: tests/test.sh

set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$ROOT/scripts/nudge.sh"
SOCK="nudge-test-$$"
DEFAULT_MARKER='#{?window_bell_flag,#[bold]#{?#{e|<:#{e|m:%S,4},2},#[fg=colour166],#[fg=colour216]}•#[default] ,}'
V1_MARKER='#{?window_bell_flag,#{?#{e|<:#{e|m:%S,4},2},✦,✧} ,}' # what 0.1.0 stored in @claude_nudge
FORMAT_DEFAULT='#{T:@claude_nudge_active}#I:#W#{?window_flags,#{s|!||:window_flags}, }'
FAILED=0

t() { tmux -L "$SOCK" -f /dev/null "$@"; }

cleanup() { t kill-server >/dev/null 2>&1; }
trap cleanup EXIT

# Session "t": window 0 has two panes, window 1 is the current window.
t new-session -d -s t -x 120 -y 20 'sleep 300'
t split-window -t t:0 'sleep 300'
t new-window -t t: 'sleep 300' # "t:" = the session; bare "t" can match a window name
SOCKET_PATH=$(t display -p '#{socket_path}')

reset() {
	t set -gwu window-status-format
	t set -gwu window-status-bell-style
	t set -gu bell-action
	t set -gu status-interval
	t set -gu @claude_nudge
	t set -gu @claude_nudge_active
	t select-window -t t:0
	t select-window -t t:1
}

# run_nudge <pane-target>: sets OUT (combined output) and RC (exit code).
run_nudge() {
	local pane_id
	pane_id=$(t display -p -t "$1" '#{pane_id}')
	OUT=$(TMUX="$SOCKET_PATH,0,0" TMUX_PANE="$pane_id" "$SCRIPT" 2>&1)
	RC=$?
	sleep 0.3 # let tmux read the bell from the pane
}

bell() { t display -p -t "$1" '#{window_bell_flag}'; }

# expect <test> <what> <actual> <expected>
expect() {
	if [ "$3" != "$4" ]; then
		echo "FAIL $1: $2: got [$3], want [$4]"
		FAILED=1
		return 1
	fi
}

ran_clean() {
	expect "$1" "exit code" "$RC" 0 && expect "$1" "output" "$OUT" ""
}

pass() { echo "ok $1"; }

test_outside_tmux() {
	OUT=$(env -u TMUX -u TMUX_PANE "$SCRIPT" 2>&1)
	RC=$?
	ran_clean test_outside_tmux && pass test_outside_tmux
}

test_tmux_missing() {
	if [ -x /usr/bin/tmux ] || [ -x /bin/tmux ]; then
		pass "test_tmux_missing (skipped: tmux is in /usr/bin)"
		return
	fi

	local pane_id
	pane_id=$(t display -p -t t:0.0 '#{pane_id}')
	OUT=$(TMUX="$SOCKET_PATH,0,0" TMUX_PANE="$pane_id" PATH=/usr/bin:/bin "$SCRIPT" 2>&1)
	RC=$?
	ran_clean test_tmux_missing && pass test_tmux_missing
}

test_marks_window() {
	reset
	run_nudge t:0.0
	ran_clean test_marks_window &&
		expect test_marks_window "window 0 bell" "$(bell t:0)" 1 &&
		expect test_marks_window "window 1 bell" "$(bell t:1)" 0 &&
		pass test_marks_window
}

test_settings() {
	reset
	run_nudge t:0.0
	expect test_settings bell-action "$(t show -gv bell-action)" none &&
		expect test_settings status-interval "$(t show -gv status-interval)" 1 &&
		expect test_settings window-status-bell-style "$(t show -gwv window-status-bell-style)" default &&
		expect test_settings @claude_nudge_active "$(t show -gqv @claude_nudge_active)" "$DEFAULT_MARKER" &&
		expect test_settings "@claude_nudge left unset" "$(t show -gqv @claude_nudge)" "" &&
		pass test_settings
}

test_format_default() {
	reset
	run_nudge t:0.0

	local rendered
	# drop #[style] blocks so only the visible text is left
	rendered=$(t display -p -t t:0 '#{T:window-status-format}' | sed 's/#\[[^]]*\]//g')
	expect test_format_default format "$(t show -gwv window-status-format)" "$FORMAT_DEFAULT" || return

	case $rendered in
	"• "*) ;;
	*) expect test_format_default "rendered starts with marker" "$rendered" "• ..." || return ;;
	esac

	case $rendered in
	*'!'*) expect test_format_default "rendered has no !" "$rendered" "no !" || return ;;
	esac

	pass test_format_default
}

test_custom_format_preserved() {
	reset
	t set -gw window-status-format '#[fg=blue]#I #W'
	run_nudge t:0.0
	expect test_custom_format_preserved format "$(t show -gwv window-status-format)" \
		'#{T:@claude_nudge_active}#[fg=blue]#I #W' &&
		pass test_custom_format_preserved
}

test_user_marker_preserved() {
	reset
	t set -g @claude_nudge '#{?window_bell_flag,● ,}'
	run_nudge t:0.0
	expect test_user_marker_preserved @claude_nudge "$(t show -gv @claude_nudge)" \
		'#{?window_bell_flag,● ,}' &&
		expect test_user_marker_preserved @claude_nudge_active "$(t show -gqv @claude_nudge_active)" \
			'#{?window_bell_flag,● ,}' &&
		pass test_user_marker_preserved
}

# A new default must reach people who already have an older one applied.
test_default_follows_updates() {
	reset
	t set -g @claude_nudge_active 'OLD'
	run_nudge t:0.0
	expect test_default_follows_updates @claude_nudge_active "$(t show -gqv @claude_nudge_active)" \
		"$DEFAULT_MARKER" &&
		pass test_default_follows_updates
}

# 0.1.0 stored its default in @claude_nudge and prefixed #{T:@claude_nudge}.
test_migrates_v1_state() {
	reset
	t set -g @claude_nudge "$V1_MARKER"
	t set -gw window-status-format '#{T:@claude_nudge}#I:#W#{?window_flags,#{s|!||:window_flags}, }'
	run_nudge t:0.0
	expect test_migrates_v1_state format "$(t show -gwv window-status-format)" "$FORMAT_DEFAULT" &&
		expect test_migrates_v1_state "@claude_nudge unset" "$(t show -gqv @claude_nudge)" "" &&
		expect test_migrates_v1_state @claude_nudge_active "$(t show -gqv @claude_nudge_active)" \
			"$DEFAULT_MARKER" &&
		pass test_migrates_v1_state
}

test_static_marker_keeps_interval() {
	reset
	t set -g @claude_nudge '#{?window_bell_flag,● ,}'
	t set -g status-interval 15
	run_nudge t:0.0
	expect test_static_marker_keeps_interval status-interval "$(t show -gv status-interval)" 15 &&
		pass test_static_marker_keeps_interval
}

test_idempotent_and_reapplies() {
	reset
	run_nudge t:0.0
	t set -g status-interval 30
	run_nudge t:0.0

	local count
	count=$(t show -gwv window-status-format | grep -o '@claude_nudge' | wc -l | tr -d ' ')
	expect test_idempotent_and_reapplies format "$(t show -gwv window-status-format)" "$FORMAT_DEFAULT" || return
	expect test_idempotent_and_reapplies "prefix count" "$count" 1 &&
		expect test_idempotent_and_reapplies status-interval "$(t show -gv status-interval)" 1 &&
		pass test_idempotent_and_reapplies
}

test_split_pane() {
	reset
	run_nudge t:0.1
	ran_clean test_split_pane &&
		expect test_split_pane "window 0 bell" "$(bell t:0)" 1 &&
		pass test_split_pane
}

test_outside_tmux
test_tmux_missing
test_marks_window
test_settings
test_format_default
test_custom_format_preserved
test_user_marker_preserved
test_default_follows_updates
test_migrates_v1_state
test_static_marker_keeps_interval
test_idempotent_and_reapplies
test_split_pane

exit "$FAILED"
