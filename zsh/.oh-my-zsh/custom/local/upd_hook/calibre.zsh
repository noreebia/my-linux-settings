# Update the active standalone Calibre installation in /opt.
local calibre_command
calibre_command=$(whence -p calibre) || {
  print -r -- 'Calibre not found; skipping update.'
  return 0
}

local calibre_binary="${calibre_command:A}"
if [[ "$calibre_binary" != /opt/calibre/calibre ]]; then
  print -r -- "Calibre is not the standalone installation in /opt: $calibre_command; skipping update."
  return 0
fi

if [[ "$(dpkg-query -W -f='${db:Status-Status}' calibre 2>/dev/null)" == installed ]]; then
  print -r -- 'The APT Calibre package owns the system launchers; skipping standalone update.'
  return 0
fi

local install_id version_output installed_version latest_version
install_id=$(stat -c '%d:%i' -- "$calibre_binary") || return
version_output=$("$calibre_binary" --version) || return
if [[ ! "$version_output" =~ '^calibre \(calibre ([0-9]+\.[0-9]+)(\.[0-9]+)?\)$' ]]; then
  print -ru2 -- "Could not read the installed Calibre version: $version_output"
  return 1
fi
installed_version="$match[1]${match[2]:-.0}"

latest_version=$(curl -fsSL --connect-timeout 5 --max-time 15 https://calibre-ebook.com/latest-version) || return
if [[ "$latest_version" != <->.<->.<-> ]]; then
  print -ru2 -- 'Calibre returned an invalid latest version.'
  return 1
fi

autoload -Uz is-at-least
if is-at-least "$latest_version" "$installed_version"; then
  print -r -- "Calibre $installed_version is already at or above $latest_version; skipping update."
  return 0
fi

local installer update_status
installer=$(curl -fsSL --connect-timeout 5 --max-time 30 https://download.calibre-ebook.com/linux-installer.sh) || return
if [[ "$installer" != '#!/bin/sh'$'\n'* ]]; then
  print -ru2 -- 'Calibre returned an invalid installer.'
  return 1
fi

print -r -- "Updating Calibre from $installed_version to $latest_version with the official installer..."
# Stage on the same filesystem and keep the old install until post-install succeeds.
sudo flock -n -E 75 /run/calibre-update.lock sh -c '
  set -eu
  umask 022
  if [ "$(stat -c "%d:%i" /opt/calibre/calibre)" != "$2" ]; then
    echo "The Calibre installation changed during the update check; skipping."
    exit 0
  fi
  work_dir=$(mktemp -d /opt/.calibre-update.XXXXXXXX)
  cleanup() {
    status=$?
    if [ "$status" -ne 0 ] && [ -d "$work_dir/previous" ]; then
      if [ -e /opt/calibre ]; then
        mv -T -- /opt/calibre "$work_dir/failed" || return
      fi
      mv -T -- "$work_dir/previous" /opt/calibre || return
    fi
    find "$work_dir" -depth -delete
  }
  trap cleanup EXIT
  trap "exit 130" INT
  trap "exit 143" TERM

  TMPDIR="$work_dir" sh /dev/stdin "install_dir=$work_dir" isolated=y "version=$1"
  test -x "$work_dir/calibre/calibre"
  test -x "$work_dir/calibre/calibre_postinstall"
  mv -T -- /opt/calibre "$work_dir/previous"
  mv -T -- "$work_dir/calibre" /opt/calibre
  /opt/calibre/calibre_postinstall
' sh "$latest_version" "$install_id" <<< "$installer"
update_status=$?

if (( update_status == 75 )); then
  print -r -- 'Another Calibre update is running; skipping update.'
  return 0
fi
return "$update_status"
