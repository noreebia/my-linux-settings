# Update the standalone Antigravity CLI with its built-in updater.
local agy_command
agy_command=$(whence -p agy) || {
  print -r -- 'Antigravity CLI not found; skipping update.'
  return 0
}

local standalone_bin_dir="$HOME/.local/bin"
if [[ "${agy_command:A}" != "${standalone_bin_dir:A}/agy" ]]; then
  print -r -- "Unrecognized Antigravity CLI installation at $agy_command. Skipping update."
  return 0
fi

print -r -- 'Checking for Antigravity CLI updates...'
"$agy_command" update
