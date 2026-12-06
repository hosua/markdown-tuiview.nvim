#!/usr/bin/env bash
# The preview in a real nvim in tmux (this plugin + opentui.nvim + popup.nvim, no user config):
# open a markdown file, :MarkdownTuiviewToggle: the page is drawn in a side window that leaves the
# cursor in the source, so its legend lists only the focus key; :MarkdownTuiview focus moves in (the
# legend lists its keys), `e` returns to the source, a heading typed there appears in the preview; q closes it.
# With backend = "mdview" and no binary it says why. Skipped when the binary is not built.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$(pwd)
core=${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}
source "${OPENTUI_SMOKE_LIB:-$core/tests/smoke/lib.sh}"
if [ ! -x "$core/bin/opentui-nvim" ]; then
  echo "preview smoke: $core/bin/opentui-nvim is not built, skipping"
  exit 0
fi
tmp=$(mktemp -d)
printf '# Title Alpha\n\nalpha body text\n\n## Second part\n\nsecond body text\n' > "$tmp/a.md"
cp "$tmp/a.md" "$tmp/b.md"
env_common=(MTV_ROOT="$root" XDG_CONFIG_HOME="$tmp/c" XDG_DATA_HOME="$tmp/d" XDG_STATE_HOME="$tmp/s" XDG_CACHE_HOME="$tmp/x")
mkdir -p "$tmp/c/nvim"
echo "dofile('$root/tests/smoke/init.lua')" > "$tmp/c/nvim/init.lua"

smoke_start 130 36 env "${env_common[@]}" nvim "$tmp/a.md"
smoke_keys ':MarkdownTuiviewToggle' Enter
sleep 3
smoke_expect '│ Title Alpha'
smoke_expect 'C-w m focus'
smoke_reject 'e source'
smoke_keys ':MarkdownTuiview focus' Enter
sleep 1
smoke_expect 'e source'
smoke_expect '⏎ jump'
smoke_reject 'E[0-9]+:'
smoke_keys e
sleep 1
smoke_keys G o
smoke_type '## Typed heading'
smoke_keys Escape
sleep 2
smoke_expect '│ Typed heading'
smoke_reject 'E[0-9]+:'
smoke_keys ':MarkdownTuiview focus' Enter
sleep 1
smoke_type q
sleep 1
smoke_reject '│ Title Alpha'
smoke_stop

# backend = "mdview" with no binary says why and opens nothing
smoke_start 130 36 env "${env_common[@]}" MTV_BACKEND=mdview nvim "$tmp/b.md"
smoke_keys ':lua require("opentui").setup { bin = "/nonexistent/opentui-nvim", auto_build = false }' Enter
smoke_keys ':MarkdownTuiviewToggle' Enter
sleep 2
smoke_expect 'opentui binary is missing'
smoke_reject '│ Title Alpha'
smoke_stop
smoke_rmdir "$tmp"
echo "preview smoke: ok"
