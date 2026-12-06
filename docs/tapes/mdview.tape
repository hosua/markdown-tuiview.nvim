Set Shell "bash"
Set Width 1400
Set Height 560
Set FontSize 16
Hide
Type "cd /tmp/opencode/mdtv-demo && nvim --clean -u $OLDPWD/docs/tapes/init_mdview.lua notes.md" Enter
Sleep 1s
Show
Type " gm"
Sleep 3s
Screenshot docs/media/mdview.png
Type "Go## Typed heading"
Escape
Sleep 2s
Screenshot docs/media/mdview-updated.png
Ctrl+w
Type "m"
Sleep 1s
Screenshot docs/media/mdview-focused.png
Sleep 1s
