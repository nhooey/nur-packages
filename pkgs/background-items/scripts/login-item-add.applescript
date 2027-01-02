on run argv
  tell application "System Events" to make login item at end with properties {path:(item 1 of argv), hidden:false}
end run
