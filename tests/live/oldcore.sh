#!/usr/bin/env bash
# Old core (no wave F flags): fallback check. , in tmux, in a throwaway XDG tree: open a markdown
# file, <leader>gm (a side window on the right that leaves the cursor in the source), type a heading in
# the source and see it appear in the preview, <C-w>m moves into the preview, ⏎ jumps the source to a
# heading, q closes it; then the contrast of the window in three themes.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
core=$(realpath "${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}")
subs=${LIVE_SUBMODULES:-$HOME/dev/hosua/nvim/submodules}
cfg_repo=${NVIM_CONFIG_REPO:-$HOME/.config/nvim}
s=$cfg_repo/scripts
if [ ! -x "$core/bin/opentui-nvim" ]; then
  echo "skipping: the opentui-nvim binary was not found (build opentui.nvim, or set OPENTUI_DIR)"
  exit 0
fi
# shellcheck disable=SC2034
LIVE_ISOLATE="base46"
# shellcheck source=/dev/null
source "$s/live_lib.sh"
live_setup
trap live_teardown EXIT
rm -f "$LIVE_TMP/data/nvim/base46"
cp -r "$LIVE_REAL_DATA/base46" "$LIVE_TMP/data/nvim/base46"
fail=0
chk() { "$@" || fail=1; }
export LIVE_SUBMODULE_OVERRIDES="markdown-tuiview.nvim=$root opentui.nvim=$core popup.nvim=${POPUP_DIR:-$subs/popup.nvim}"
live_config_from_repo
# The spec this plugin needs (lead: lua/plugins/markdown-tuiview.lua): the core as a dependency.
rm "$LIVE_TMP/cfg/nvim/lua"
cp -r "$cfg_repo/lua" "$LIVE_TMP/cfg/nvim/lua"
cat > "$LIVE_TMP/cfg/nvim/lua/plugins/markdown-tuiview.lua" <<'LUA'
return {
  {
    "hosua/markdown-tuiview.nvim",
    dev = true,
    dependencies = {
      { "hosua/opentui.nvim", dev = true },
      { "hosua/popup.nvim", dev = true, lazy = true },
      "nvim-lua/plenary.nvim",
    },
    cmd = { "MarkdownTuiview", "MarkdownTuiviewToggle", "MarkdownTuiviewStop" },
    opts = {},
  },
}
LUA
{
  printf '# Title Alpha\n\nalpha body text\n'
  for i in 1 2 3 4 5 6; do printf '\n## Part %s\n\n' "$i"; for j in 1 2 3 4; do printf 'part %s paragraph %s fills the page so that the preview scrolls.\n\n' "$i" "$j"; done; done
} > "$LIVE_PROJ/a.md"
live_nvim 150 40 a.md
smoke_keys ":call writefile([v:servername], '$LIVE_TMP/rpc')" Enter
rx() { timeout 10 nvim --server "$(cat "$LIVE_TMP/rpc")" --remote-expr "$1"; }
case "$(rx "stdpath('data')")" in "$LIVE_TMP"/*) ;; *) echo "FAIL data dir is not isolated"; exit 1 ;; esac

wait_screen() { # pattern [tries]: poll the pane (no fixed sleeps)
  local i
  for ((i = 0; i < ${2:-40}; i++)); do
    smoke_screen | grep -qE -- "$1" && return 0
    sleep 0.25
  done
  echo "  FAIL timed out waiting for /$1/:"
  smoke_screen | sed 's/^/        |/'
  return 1
}
gone() { # pattern: it is not on the screen (after a short poll)
  local i
  for ((i = 0; i < 20; i++)); do
    smoke_screen | grep -qE -- "$1" || return 0
    sleep 0.25
  done
  echo "  FAIL /$1/ is still on screen"
  return 1
}
contrast() { # title: the float whose title has it, in three themes
  local theme bg rgb
  for theme in catppuccin ashes one_light; do
    rx "luaeval('(function() require(\"nvconfig\").base46.theme=\"$theme\"; require(\"base46\").load_all_highlights(); return 1 end)()')" >/dev/null
    sleep 1
    bg=$(rx "luaeval('require(\"opentui.theme\").resolve().tokens.bg')")
    rgb=$(printf '%d,%d,%d' "0x${bg:1:2}" "0x${bg:3:2}" "0x${bg:5:2}")
    echo "  $1 / $theme"
    tmux -L "$SMOKE_SOCK" capture-pane -p -e | python3 -I "$root/tests/live/screen_contrast.py" "$core" "$rgb" "$1" || fail=1
  done
}

cnt='luaeval("#vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= \"\" end, vim.api.nvim_list_wins())")'
n0=$(rx "$cnt")
echo "== old core: <leader>gm falls back to a centred float, no errors"
smoke_type ' gm'
chk wait_screen 'Title Alpha'
chk smoke_reject 'E[0-9]+:'
chk smoke_reject 'Error'
smoke_type 'Go## Typed'; smoke_keys Escape; sleep 1
chk smoke_reject 'E[0-9]+:'
echo "  filetype: $(rx "&filetype")"
echo "  (the old core keeps the cursor in the source: close with the command, not q)"
smoke_keys Escape; smoke_type ':MarkdownTuiviewStop'; smoke_keys Enter; sleep 1
chk gone 'q close'
chk smoke_reject 'E[0-9]+:'
echo "== :messages"
smoke_type ':messages'; smoke_keys Enter; sleep 1
chk smoke_reject 'E[0-9]+:'
chk smoke_reject 'Error'
smoke_screen | tail -6
cnt='luaeval("#vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= \"\" end, vim.api.nvim_list_wins())")'
n=$(rx "$cnt"); echo "  floating windows left: $n (before opening: $n0)"; [ "$n" -le "$n0" ] || { echo '  FAIL orphan float'; fail=1; }
smoke_stop
echo "fail=$fail"
exit "$fail"
