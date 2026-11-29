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
Screenshot docs/media/popup.png
Sleep 500ms
Type ":MarkdownTuiview focus"
Sleep 300ms
Enter
Sleep 2s
Screenshot docs/media/popup-focused.png
Sleep 1s
Type "q"
Sleep 2s
Screenshot docs/media/popup-closed.png
Sleep 1s
