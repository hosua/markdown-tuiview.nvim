#!/usr/bin/env bash
# The preview in the real config, in tmux, in a throwaway XDG tree: open a markdown file, <leader>md
# covers the editor and keeps the keyboard; the table of contents jumps; the search is its own; the
# file opens where it was left; then the contrast of the window in three themes.
#
#   NVIM_CONFIG_REPO=<config checkout> OPENTUI_DIR=<core> POPUP_DIR=<popup.nvim> tests/live/mdview.sh
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
core=$(realpath "${OPENTUI_DIR:-$HOME/dev/hosua/nvim-plugins/opentui.nvim}")
popup=${POPUP_DIR:-$HOME/dev/hosua/nvim-plugins/popup.nvim}
cfg_repo=${NVIM_CONFIG_REPO:-$HOME/.config/nvim}
if [ ! -x "$core/bin/opentui-nvim" ]; then
  echo "skipping: the opentui-nvim binary was not found (build opentui.nvim, or set OPENTUI_DIR)"
  exit 0
fi
for flag in app_mdreader app_full app_modal; do
  if ! grep -q "$flag" "$core/lua/opentui/features.lua" 2>/dev/null; then
    echo "skipping: this opentui.nvim has no $flag"
    exit 0
  fi
done
# shellcheck disable=SC2034
LIVE_ISOLATE="base46"
# shellcheck source=/dev/null
source "$cfg_repo/scripts/live_lib.sh"
live_setup
trap live_teardown EXIT
rm -f "$LIVE_TMP/data/nvim/base46"
cp -r "$LIVE_REAL_DATA/base46" "$LIVE_TMP/data/nvim/base46"
fail=0
chk() { "$@" || fail=1; }
bad() { echo "  FAIL $1"; fail=1; }
export LIVE_SUBMODULE_OVERRIDES="markdown-tuiview.nvim=$root opentui.nvim=$core popup.nvim=$popup"
live_config_from_repo
{
  printf '# Title Alpha\n\n- [First part](#part-1)\n- [Last part](#part-6)\n- [Other file](b.md#deep)\n'
  for i in 1 2 3 4 5 6; do printf '\n## Part %s\n\n' "$i"; for j in 1 2 3 4; do printf 'part %s paragraph %s fills the page so that the preview scrolls.\n\n' "$i" "$j"; done; done
} > "$LIVE_PROJ/a.md"
{ printf '# Bravo\n\n'; for i in $(seq 40); do printf 'filler %s\n\n' "$i"; done; printf '## Deep\n\nthe deep end\n'; for i in $(seq 40); do printf '\nafter %s\n' "$i"; done; } > "$LIVE_PROJ/b.md"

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

live_nvim 150 40 a.md
smoke_keys ":call writefile([v:servername], '$LIVE_TMP/rpc')" Enter
rx() { timeout 10 nvim --server "$(cat "$LIVE_TMP/rpc")" --remote-expr "$1"; }
case "$(rx "stdpath('data')")" in "$LIVE_TMP"/*) ;; *) echo "FAIL data dir is not isolated"; exit 1 ;; esac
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

echo "== the hint names the mapped keys"
chk wait_screen '<leader>md  preview here'
chk wait_screen '<leader>mD  preview in the browser'
echo "== <leader>md covers the editor except one cell, and has the keyboard"
smoke_type ' md'
chk wait_screen '│ Title Alpha'
chk wait_screen 'q/Esc quit'
chk wait_screen '╰─+ / search  Tab/Shift\+Tab link  q/Esc quit ─+╯'
smoke_screen | sed -n 2p | grep -qE '^ ╭.*a\.md.*╮ ?$' || bad "the top border is not on the second row"
[ "$(rx "&filetype")" = opentui ] || bad "the preview does not have the keyboard ($(rx "&filetype"))"
chk smoke_reject 'E[0-9]+:'
smoke_screen
echo "== nothing else can take it"
rx "luaeval('(function() for _, w in ipairs(vim.api.nvim_list_wins()) do if vim.api.nvim_win_get_config(w).relative == \"\" then vim.api.nvim_set_current_win(w) end end return 1 end)()')" >/dev/null
sleep 0.5
[ "$(rx "&filetype")" = opentui ] || bad "another window took the keyboard ($(rx "&filetype"))"
echo "== the table of contents: Tab Tab chooses the second link, ⏎ goes there"
smoke_keys Tab Tab
chk wait_screen '2/3 +→ #part-6'
smoke_keys Enter
chk wait_screen '│ part 6 paragraph 1'
smoke_keys C-o
chk wait_screen '│ Title Alpha'
echo "== a markdown link opens in the preview at its heading; C-o comes back"
smoke_keys Tab
chk wait_screen '3/3 +→ b.md#deep'
smoke_keys Enter
chk wait_screen '│ the deep end'
[ "$(rx "&filetype")" = opentui ] || bad "following a link lost the keyboard"
smoke_keys C-o; sleep 0.5; smoke_keys C-o
chk wait_screen '│ Title Alpha'
echo "== the search: a prompt at the bottom left, live, its own"
smoke_type '/paragraph 3'
chk wait_screen '^ │ /paragraph 3█ +[0-9]+/6'
smoke_screen
smoke_keys Enter; smoke_type 'n'; smoke_type 'n'
chk wait_screen '/paragraph 3 +[0-9]+/6'
[ -z "$(rx "@/")" ] || bad "Neovim's own search was touched: $(rx "@/")"
echo "== contrast in three themes"
contrast "a.md"
echo "== q closes; the next preview of the file opens at the same place"
smoke_keys Escape; smoke_type 'G'; sleep 0.5
smoke_type 'q'
chk gone 'q/Esc quit'
smoke_type ' md'
chk wait_screen '│ part 6 paragraph 4'
smoke_type 'q'
chk gone 'q/Esc quit'
echo "== :checkhealth says which backend"
smoke_type ':checkhealth markdown-tuiview'; smoke_keys Enter
chk wait_screen 'using the opentui.nvim markdown reader'
chk wait_screen "server's packages are installed"
smoke_stop
echo "fail=$fail"
exit "$fail"
