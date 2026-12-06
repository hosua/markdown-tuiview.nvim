#!/usr/bin/env bash
# Live check: real config, <leader>gm glow popup. NVIM_CONFIG_REPO is the config checkout.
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
live_teardown; 
exit $rc
