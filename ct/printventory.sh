#!/usr/bin/env bash

if [[ -f "$(dirname "${BASH_SOURCE[0]}")/../misc/build.func" ]]; then
  source "$(dirname "${BASH_SOURCE[0]}")/../misc/build.func"
else
  source <(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/build.func)
fi

if ! declare -F header_info >/dev/null; then
  echo "ERROR: Unable to load the ProxmoxVE build framework." >&2
  exit 1
fi

# Copyright (c) 2021-2026 community-scripts ORG
# Author: community-scripts contributor
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/TechJeeper/Printventory

APP="Printventory"

var_tags="${var_tags:-3d-printing;inventory}"
var_cpu="${var_cpu:-4}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-12}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

install_printventory_dependencies() {
  NODE_VERSION="22" setup_nodejs

  ensure_dependencies \
    git \
    g++ \
    make \
    python3 \
    xvfb \
    dbus \
    chromium \
    chromium-sandbox \
    ca-certificates \
    fonts-liberation \
    libappindicator3-1 \
    libasound2 \
    libatk-bridge2.0-0 \
    libatk1.0-0 \
    libcairo2 \
    libcups2 \
    libdbus-1-3 \
    libexpat1 \
    libfontconfig1 \
    libgbm1 \
    libglib2.0-0 \
    libgtk-3-0 \
    libnspr4 \
    libnss3 \
    libpango-1.0-0 \
    libpangocairo-1.0-0 \
    libx11-6 \
    libx11-xcb1 \
    libxcb1 \
    libxcomposite1 \
    libxcursor1 \
    libxdamage1 \
    libxext6 \
    libxfixes3 \
    libxi6 \
    libxrandr2 \
    libxrender1 \
    libxss1 \
    libxtst6 \
    xdg-utils
}

build_printventory() {
  cd /opt/printventory
  $STD npm config set registry https://registry.npmjs.org/
  $STD npm config set fetch-retries 10
  $STD npm config set fetch-retry-mintimeout 20000
  $STD npm config set fetch-retry-maxtimeout 120000
  $STD npm config set fetch-timeout 300000
  $STD npm install --ignore-scripts
  rm -rf node_modules/better-sqlite3/build
  $STD npx @electron/rebuild --version="$(node -p 'require("electron/package.json").version')"
  chmod +x docker-entrypoint.sh
}

wait_for_printventory() {
  local attempt
  for attempt in {1..30}; do
    if curl -fsS --max-time 2 http://127.0.0.1:5000/ >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  return 1
}

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -f /etc/systemd/system/printventory.service || ! -d /opt/printventory ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  local latest_commit
  local current_commit
  latest_commit="$(git ls-remote https://github.com/TechJeeper/Printventory.git refs/heads/main | awk '{print $1}')"
  current_commit="$(cat "$HOME/.printventory" 2>/dev/null || true)"

  if [[ -z "$latest_commit" ]]; then
    msg_error "Unable to determine the latest Printventory commit."
    exit 1
  fi

  if [[ "$latest_commit" != "$current_commit" ]]; then
    install_printventory_dependencies

    msg_info "Stopping ${APP}"
    systemctl stop printventory
    msg_ok "Stopped ${APP}"

    msg_info "Updating ${APP}"
    local rollback_dir="/opt/printventory.rollback"
    local version_backup="/tmp/printventory-version.$$.bak"
    local had_version_file=0
    rm -rf "$rollback_dir"
    mv /opt/printventory "$rollback_dir"
    if [[ -f "$HOME/.printventory" ]]; then
      cp "$HOME/.printventory" "$version_backup"
      had_version_file=1
    fi

    if ! git clone --quiet --depth 1 --branch main https://github.com/TechJeeper/Printventory.git /opt/printventory || ! build_printventory; then
      rm -rf /opt/printventory
      mv "$rollback_dir" /opt/printventory
      if [[ "$had_version_file" == "1" ]]; then
        mv "$version_backup" "$HOME/.printventory"
      else
        rm -f "$HOME/.printventory"
      fi
      systemctl start printventory
      msg_error "Update failed; restored the previous ${APP} installation."
      exit 1
    fi

    echo "$latest_commit" >"$HOME/.printventory"

    msg_ok "Updated ${APP}"

    systemctl start printventory
    if ! wait_for_printventory; then
      journalctl -u printventory -n 50 --no-pager >&2
      systemctl stop printventory
      rm -rf /opt/printventory
      mv "$rollback_dir" /opt/printventory
      if [[ "$had_version_file" == "1" ]]; then
        mv "$version_backup" "$HOME/.printventory"
      else
        rm -f "$HOME/.printventory"
      fi
      systemctl start printventory
      msg_error "Updated ${APP} did not become ready; restored the previous installation."
      exit 1
    fi
    rm -rf "$rollback_dir" "$version_backup"
    msg_ok "Started ${APP}"
    msg_ok "Updated successfully!"
  else
    msg_ok "No update required."
  fi
  exit
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}:5000${CL}"
