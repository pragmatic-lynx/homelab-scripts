#!/usr/bin/env bash

# Post Homelab VM Install Script
# This script is meant to be hosted on GitHub for public access
# Usage: bash -c "$(curl -fsSL https://raw.githubusercontent.com/USERNAME/homelab-scripts/main/post-homelab-vm-install.sh)"

set -euo pipefail

RD=$(echo "\033[01;31m")
YW=$(echo "\033[33m")
GN=$(echo "\033[1;92m")
CL=$(echo "\033[m")
BFR="\\r\\033[K"
HOLD="-"
CM="${GN}✓${CL}"
CROSS="${RD}✗${CL}"

msg_info() {
  local msg="$1"
  echo -ne " ${HOLD} ${YW}${msg}..."
}

msg_ok() {
  local msg="$1"
  echo -e "${BFR} ${CM} ${GN}${msg}${CL}"
}

msg_error() {
  local msg="$1"
  echo -e "${BFR} ${CROSS} ${RD}${msg}${CL}"
}

header_info() {
  clear
  cat <<"EOF"
    __  __                      __          __       _____      __
   / / / /___  ____ ___  ___  / /___ _____/ /_     / ___/___  / /___  ______
  / /_/ / __ \/ __ `__ \/ _ \/ / __ `/ __  /______\__ \/ _ \/ __/ / / / __ \
 / __  / /_/ / / / / / /  __/ / /_/ / /_/ /_____/__/ /  __/ /_/ /_/ / /_/ /
/_/ /_/\____/_/ /_/ /_/\___/_/\__,_/\__,_/     /____/\___/\__/\__,_/ .___/
                                                                   /_/
EOF
}

check_root() {
  if [[ $EUID -ne 0 ]]; then
    msg_error "This script must be run as root"
    exit 1
  fi
}

update_system() {
  msg_info "Updating system packages"
  apt-get update >/dev/null 2>&1
  apt-get upgrade -y >/dev/null 2>&1
  msg_ok "Updated system packages"
}

install_essentials() {
  msg_info "Installing essential packages"
  apt-get install -y \
    curl \
    wget \
    git \
    sudo \
    ca-certificates \
    gnupg \
    lsb-release \
    apt-transport-https \
    software-properties-common >/dev/null 2>&1
  msg_ok "Installed essential packages"
}

install_tailscale() {
  msg_info "Installing Tailscale"

  if command -v tailscale &>/dev/null; then
    msg_ok "Tailscale already installed"
    return
  fi

  curl -fsSL https://tailscale.com/install.sh | sh >/dev/null 2>&1
  msg_ok "Installed Tailscale"

  echo ""
  echo -e "${YW}Tailscale installed but not connected.${CL}"
  echo -e "${YW}You need to run: ${GN}tailscale up${CL}"
  echo -e "${YW}Or use an auth key: ${GN}tailscale up --authkey=tskey-...${CL}"
  echo ""
}

install_docker() {
  msg_info "Installing Docker"

  if command -v docker &>/dev/null; then
    msg_ok "Docker already installed"
    return
  fi

  # Install Docker
  curl -fsSL https://get.docker.com | sh >/dev/null 2>&1

  # Start and enable Docker
  systemctl enable docker >/dev/null 2>&1
  systemctl start docker >/dev/null 2>&1

  msg_ok "Installed Docker"
}

install_zsh() {
  msg_info "Installing zsh and oh-my-zsh"

  apt-get install -y zsh >/dev/null 2>&1

  # Install oh-my-zsh for root (non-interactive)
  if [[ ! -d /root/.oh-my-zsh ]]; then
    RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" >/dev/null 2>&1
  fi

  msg_ok "Installed zsh and oh-my-zsh"
}

configure_private_repo() {
  msg_info "Configuring access to private infrastructure repo"

  echo ""
  echo -e "${YW}========================================${CL}"
  echo -e "${GN}Tailscale Setup Required${CL}"
  echo -e "${YW}========================================${CL}"
  echo ""
  echo "To access your private infrastructure scripts, you need Tailscale connected."
  echo ""
  echo "Options:"
  echo "  1. Manual: Run 'tailscale up' and authenticate via browser"
  echo "  2. Auth key: Run 'tailscale up --authkey=tskey-auth-...'"
  echo ""
  read -p "Have you connected Tailscale? (y/n): " -n 1 -r
  echo

  if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    msg_error "Tailscale connection required. Exiting."
    echo ""
    echo "After connecting Tailscale, you can manually run:"
    echo "  git clone https://gitea.yourai.sh/dev/infra-scripts.git"
    echo "  cd infra-scripts/zsh-scripts"
    echo "  ./debian-setup-full.sh"
    exit 1
  fi

  # Test Tailscale connectivity
  if ! tailscale status >/dev/null 2>&1; then
    msg_error "Tailscale not connected"
    exit 1
  fi

  msg_ok "Tailscale connected"

  # Clone private repo
  REPO_DIR="/root/infra-scripts"

  if [[ -d "$REPO_DIR" ]]; then
    msg_info "Updating existing infrastructure repo"
    cd "$REPO_DIR"
    git pull >/dev/null 2>&1
    msg_ok "Updated infrastructure repo"
  else
    msg_info "Cloning private infrastructure repo"
    git clone https://gitea.yourai.sh/dev/infra-scripts.git "$REPO_DIR" >/dev/null 2>&1
    msg_ok "Cloned private infrastructure repo"
  fi

  # Run the full setup script
  if [[ -f "$REPO_DIR/zsh-scripts/debian-setup-full.sh" ]]; then
    msg_info "Running full setup script"
    bash "$REPO_DIR/zsh-scripts/debian-setup-full.sh"
    msg_ok "Completed full setup"
  else
    msg_error "Full setup script not found"
    echo "Expected: $REPO_DIR/zsh-scripts/debian-setup-full.sh"
  fi
}

main() {
  header_info

  echo -e "\nThis script will prepare your Debian VM for homelab use.\n"

  while true; do
    read -p "Start the Homelab VM Post Install Script (y/n)? " yn
    case $yn in
    [Yy]*) break ;;
    [Nn]*)
      clear
      exit
      ;;
    *) echo "Please answer yes or no." ;;
    esac
  done

  check_root
  update_system
  install_essentials
  install_tailscale
  install_docker
  install_zsh

  echo ""
  echo -e "${GN}========================================${CL}"
  echo -e "${GN}Basic Setup Complete!${CL}"
  echo -e "${GN}========================================${CL}"
  echo ""

  # Ask if they want to continue with private repo setup
  read -p "Continue with private infrastructure setup? (y/n): " -n 1 -r
  echo

  if [[ $REPLY =~ ^[Yy]$ ]]; then
    configure_private_repo
  else
    echo ""
    echo "You can manually complete setup later by running:"
    echo "  1. tailscale up"
    echo "  2. git clone https://gitea.yourai.sh/dev/infra-scripts.git"
    echo "  3. cd infra-scripts/zsh-scripts"
    echo "  4. ./debian-setup-full.sh"
    echo ""
  fi

  msg_ok "Homelab VM setup completed!"
}

main
