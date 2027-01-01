tell application "System Events"
  set out to ""
  repeat with i in login items
    set out to out & (path of i) & linefeed
  end repeat
end tell
return out
