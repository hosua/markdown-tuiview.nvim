Set Shell "bash"
Set Width 1200
Set Height 500
Set FontSize 16
Hide
Type "nvim --clean -u docs/tapes/init.lua /tmp/opencode/fx/notes.md" Enter
Sleep 1s
Show
Type " gm"
Sleep 2s
Type ":enew" Enter
Type ":bwipeout! notes.md" Enter
Sleep 2s
Screenshot docs/media/takeover.png
Type ":echo bufname()" Enter
Sleep 1s
Screenshot docs/media/takeover-name.png
Type "q"
Sleep 1s
Screenshot docs/media/takeover-closed.png
Sleep 1s
