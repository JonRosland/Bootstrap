#!/usr/bin/env bash

set -euo pipefail

APPS_FLATPAK=(
  org.mozilla.firefox
  org.keepassxc.KeePassXC
  com.discordapp.Discord
)

have() { command -v "$1" >/dev/null 2>&1; }
info() { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }
ok()   { printf "\033[1;32m✔ %s\033[0m\n" "$*"; }
warn() { printf "\033[1;33m! %s\033[0m\n" "$*"; }
err()  { printf "\033[1;31m✘ %s\033[0m\n" "$*"; }

# Require sudo unless running as root
if [ "$(id -u)" -eq 0 ]; then SUDO=""; else
  if ! have sudo; then echo "Please run as root or install sudo."; exit 1; fi
  SUDO="sudo"
fi

# Detect package manager and define commands + package names
PKG=""; UPDATE_CMD=""; UPGRADE_CMD=""; INSTALL_CMD=""; INSTALL_FLATPAK=""
PKGS=()             # will be filled per distro
PKG_7ZIP=()         # distro-specific names for 7zip
PKG_TOP=("bashtop" "bpytop")  # try bashtop first, then bpytop

if have apt-get; then
  PKG="apt"
  UPDATE_CMD="$SUDO apt-get update -y"
  UPGRADE_CMD="$SUDO DEBIAN_FRONTEND=noninteractive apt-get -y upgrade"
  INSTALL_CMD="$SUDO DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends"
  INSTALL_FLATPAK="$SUDO apt-get install -y flatpak"
  PKG_7ZIP=("7zip" "p7zip-full")  # try new name, then classic
  PKGS=(tree vim nano git curl wget "${PKG_TOP[@]}")
elif have dnf; then
  PKG="dnf"
  UPDATE_CMD="$SUDO dnf makecache -y"
  UPGRADE_CMD="$SUDO dnf -y upgrade"
  INSTALL_CMD="$SUDO dnf -y install"
  INSTALL_FLATPAK="$SUDO dnf -y install flatpak"
  PKG_7ZIP=("p7zip" "p7zip-plugins")
  PKGS=(tree vim nano git curl wget "${PKG_TOP[@]}")
elif have pacman; then
  PKG="pacman"
  UPDATE_CMD="$SUDO pacman -Sy --noconfirm || true"
  UPGRADE_CMD="$SUDO pacman -Syu --noconfirm"
  INSTALL_CMD="$SUDO pacman -S --noconfirm --needed"
  INSTALL_FLATPAK="$SUDO pacman -S --noconfirm --needed flatpak"
  PKG_7ZIP=("p7zip")
  PKGS=(tree vim nano git curl wget "${PKG_TOP[@]}")
elif have zypper; then
  PKG="zypper"
  UPDATE_CMD="$SUDO zypper refresh"
  UPGRADE_CMD="$SUDO zypper -y update"
  INSTALL_CMD="$SUDO zypper -y install --no-recommends"
  INSTALL_FLATPAK="$SUDO zypper -y install flatpak"
  PKG_7ZIP=("p7zip")
  PKGS=(tree vim nano git curl wget "${PKG_TOP[@]}")
else
  err "Unsupported distro: no apt, dnf, pacman, or zypper found."
  exit 1
fi

# 1) Update
info "Updating package metadata"
eval "$UPDATE_CMD" || warn "Package index update had warnings."

# 2) Upgrade
info "Upgrading system packages"
eval "$UPGRADE_CMD" || warn "System upgrade had warnings."

# 3) Install tiny toolset
install_safe() {
  # Try to install each argument; ignore missing packages
  for pkg in "$@"; do
    if [ -n "$pkg" ]; then
      info "Installing: $pkg"
      if ! eval "$INSTALL_CMD $pkg" >/dev/null 2>&1; then
        warn "Package not available: $pkg (skipping)"
      else
        ok "Installed: $pkg"
      fi
    fi
  done
}

info "Installing core tools"
install_safe "${PKGS[@]}"

info "Installing 7zip variant for this distro"
install_safe "${PKG_7ZIP[@]}"

# 4) Ensure Flatpak + Flathub
if ! have flatpak; then
  info "Installing Flatpak"
  if ! eval "$INSTALL_FLATPAK"; then
    err "Flatpak could not be installed on this system."
    exit 1
  fi
fi

ensure_flathub() {
  if ! flatpak remote-list | awk '{print $1}' | grep -qx flathub; then
    info "Adding Flathub (system)"
    if $SUDO flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo; then
      ok "Flathub added (system)"
    else
      warn "System-wide add failed; adding per-user"
      flatpak --user remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
      ok "Flathub added (user)"
    fi
  else
    ok "Flathub already present"
  fi
}
ensure_flathub

# 5) Flatpak apps
info "Installing Flatpak apps (Firefox, KeePassXC, Discord)"
for app in "${APPS_FLATPAK[@]}"; do
  if flatpak info "$app" >/dev/null 2>&1; then
    ok "Already installed: $app"
  else
    if $SUDO flatpak install -y flathub "$app"; then
      ok "Installed (system): $app"
    else
      warn "System install failed; trying per-user for $app"
      flatpak --user install -y flathub "$app"
      ok "Installed (user): $app"
    fi
  fi
done

info "All done. Re-run anytime; it safely skips what's already installed."
