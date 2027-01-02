on run argv
  tell application "System Events" to delete (every login item whose path is (item 1 of argv))
end run
