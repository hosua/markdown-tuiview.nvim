#!/usr/bin/env bash
# Live check: real config, <leader>gm glow popup. CONFIG_DIR overrides which config tree is used.
set -u
LIVE_ISOLATE=""
source ~/dev/hosua/nvim/.claude/skills/nvim-create-and-integrate-plugin/scripts/live_lib.sh
CONFIG_DIR=${CONFIG_DIR:-$HOME/.config/nvim}
XDG_CONFIG_HOME=$(mktemp -d); ln -s "$CONFIG_DIR" "$XDG_CONFIG_HOME/nvim"; export XDG_CONFIG_HOME
rc=0; chk() { "$@" || rc=1; }
live_setup
printf '# Title Alpha\n\nbody text\n\n- one\n- two\n' > a.md
live_nvim 140 32 a.md
chk smoke_expect 'Title Alpha'
smoke_type ' gm'; sleep 2
chk smoke_expect 'glow: a.md'; chk smoke_expect 'close'
smoke_screen | grep -c 'Title Alpha' | sed 's/^/  count Title Alpha: /'
chk smoke_reject 'E[0-9]+:'
smoke_type 'GoNEWLINEMARK'; smoke_keys Escape; smoke_type ':w'; smoke_keys Enter; sleep 2
chk smoke_expect 'NEWLINEMARK'
smoke_screen | grep -c 'NEWLINEMARK' | sed 's/^/  count NEWLINEMARK (2 = rerendered): /'
smoke_type ' gm'; sleep 1
smoke_screen | grep -c 'NEWLINEMARK' | sed 's/^/  after close count (1 = closed): /'
chk smoke_reject 'glow: a.md'
chk smoke_reject 'E[0-9]+:'
# take-over: reopen, delete the source buffer, the rendered preview stays
smoke_type ' gm'; sleep 2
chk smoke_expect 'glow: a.md'
smoke_type ':enew'; smoke_keys Enter; smoke_type ':bwipeout! a.md'; smoke_keys Enter; sleep 2
chk smoke_reject 'glow: a.md'
chk smoke_expect 'Title Alpha'
smoke_type ':echo bufname()'; smoke_keys Enter; sleep 1
chk smoke_expect 'glow://a.md'
smoke_keys q; sleep 1
chk smoke_reject 'Title Alpha'
smoke_type ':checkhealth markdown-tuiview'; smoke_keys Enter; sleep 2
chk smoke_expect 'glow found'; chk smoke_reject 'ERROR'
smoke_keys ':q' Enter; smoke_type ' gM'; sleep 3
chk smoke_reject 'E[0-9]+:'; smoke_screen | tail -3
live_teardown; rm -rf "$XDG_CONFIG_HOME"
exit $rc
