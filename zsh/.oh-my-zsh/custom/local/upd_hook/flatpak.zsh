if command -v flatpak >/dev/null; then
  sudo flatpak update -y || return
fi
