#!/usr/bin/env bash
# Live check: popup paths the basic preview.sh skips (resize, focus, :q take-over, :e other).
# NVIM_CONFIG_REPO is the config checkout.
set -u
core=$(realpath "${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}")
subs=${LIVE_SUBMODULES:-$HOME/dev/hosua/nvim/submodules}
cfg_repo=${NVIM_CONFIG_REPO:-$HOME/.config/nvim}
root=$(cd "$(dirname "$0")/../.." && pwd)
command -v glow >/dev/null || { echo "skipping: glow is not installed"; exit 0; }
# shellcheck disable=SC2034
LIVE_ISOLATE="base46"
source "$cfg_repo/scripts/live_lib.sh"
rc=0; chk() { "$@" || rc=1; }
live_setup
rm -f "$LIVE_TMP/data/nvim/base46"; cp -r "$LIVE_REAL_DATA/base46" "$LIVE_TMP/data/nvim/base46"
export LIVE_SUBMODULE_OVERRIDES="markdown-tuiview.nvim=$root opentui.nvim=$core popup.nvim=${POPUP_DIR:-$subs/popup.nvim}"
live_config_from_repo
# the branch under test, with the glow backend forced
rm "$LIVE_TMP/cfg/nvim/lua"; cp -r "$cfg_repo/lua" "$LIVE_TMP/cfg/nvim/lua"
cat > "$LIVE_TMP/cfg/nvim/lua/plugins/markdown-tuiview.lua" <<'LUA'
return { { "hosua/markdown-tuiview.nvim", dev = true,
  dependencies = { { "hosua/opentui.nvim", dev = true }, { "hosua/popup.nvim", dev = true, lazy = true }, "nvim-lua/plenary.nvim" },
  cmd = { "MarkdownTuiview", "MarkdownTuiviewToggle", "MarkdownTuiviewStop" }, opts = { backend = "glow" } } }
LUA
cmd() { smoke_type "$1"; smoke_keys Enter; sleep 1; }
show() { echo "--- $1"; smoke_screen; }
printf '# Title Alpha\n\nbody text\n\n- one\n- two\n' > a.md
printf '# Other Doc\n\nzzz\n' > b.md
live_nvim 140 32 a.md
smoke_type ' gm'; sleep 2
chk smoke_expect 'glow: a.md'; chk smoke_expect 'j/k scroll'; chk smoke_expect 'q close'
show open
# 1. VimResized
smoke_resize 100 24; sleep 2
show resized-100x24
chk smoke_expect 'glow: a.md'; chk smoke_expect 'q close'; chk smoke_reject 'E[0-9]+:'
# the float must be re-laid out: outer width = 50% of 100 columns, so inner 48
float_w() { rm -f "$LIVE_TMP/w.txt"; smoke_type ":lua local m=0 for _,w in ipairs(vim.api.nvim_list_wins()) do local c=vim.api.nvim_win_get_config(w) if c.relative~='' and c.width>5 then m=c.width end end vim.fn.writefile({tostring(m)},'$LIVE_TMP/w.txt')"; smoke_keys Enter; sleep 1; cat "$LIVE_TMP/w.txt"; }
w=$(float_w); echo "  float width at 100 cols: $w (want 48)"
[ "$w" = 48 ] || { echo "  FAIL float not re-laid out on VimResized"; rc=1; }
smoke_resize 140 32; sleep 2
chk smoke_expect 'glow: a.md'
w=$(float_w); echo "  float width at 140 cols: $w (want 68)"
[ "$w" = 68 ] || { echo "  FAIL float not re-laid out on VimResized"; rc=1; }
# 2. focus + q from inside
cmd ':MarkdownTuiview focus'
smoke_type ':echo "WIN-" . &buftype . "-" . bufname()'; smoke_keys Enter; sleep 1
show focused
smoke_keys Escape
smoke_type 'q'; sleep 1
show after-q
chk smoke_reject 'glow: a.md'; chk smoke_reject 'E[0-9]+:'
# toggle from inside: open, focus, toggle closes
smoke_type ' gm'; sleep 2; cmd ':MarkdownTuiview focus'; smoke_type ' gm'; sleep 1
show toggled-inside
chk smoke_reject 'glow: a.md'
# 3. :q of source split with another split open -> take-over
cmd ':vsplit b.md'
cmd ':wincmd h'
cmd ':edit a.md'
smoke_type ' gm'; sleep 2
chk smoke_expect 'glow: a.md'
show split-with-popup
cmd ':q'
show after-q-source
chk smoke_reject 'glow: a.md'; chk smoke_expect 'Title Alpha'; chk smoke_reject 'E[0-9]+:'
smoke_type ':echo "NAME=" . bufname()'; smoke_keys Enter; sleep 1
chk smoke_expect 'NAME=glow://a.md'
smoke_type 'q'; sleep 1
show after-takeover-q
smoke_type ':echo "NOW=" . bufname()'; smoke_keys Enter; sleep 1
chk smoke_reject 'NOW=glow'; chk smoke_expect 'NOW='; chk smoke_reject 'E[0-9]+:'
# 4. :e other keeps popup, return resumes live updates
cmd ':only'
cmd ':edit a.md'
smoke_type ' gm'; sleep 2
cmd ':edit b.md'; sleep 1
show edit-other
chk smoke_expect 'glow: a.md'; chk smoke_expect 'Other Doc'
cmd ':edit a.md'
smoke_type 'GoBACKMARK'; smoke_keys Escape; cmd ':w'; sleep 2
show back-live
chk smoke_expect 'glow: a.md'
smoke_screen | grep -c BACKMARK | sed 's/^/  count BACKMARK (2 = live): /'
chk smoke_reject 'E[0-9]+:'
live_teardown; 
exit $rc
