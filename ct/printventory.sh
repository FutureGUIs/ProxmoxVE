#!/usr/bin/env bash

source "$(dirname "${BASH_SOURCE[0]}")/../misc/build.func" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_URL:-https://raw.githubusercontent.com/community-scripts/ProxmoxVED/main}/misc/build.func")

# Copyright (c) 2021-2026 community-scripts ORG
# Author: community-scripts contributor
# License: MIT | https://github.com/community-scripts/ProxmoxVED/raw/main/LICENSE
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
  $STD npm install --ignore-scripts
  rm -rf node_modules/better-sqlite3/build
  $STD npx @electron/rebuild --version="$(node -p 'require("electron/package.json").version')"
  chmod +x docker-entrypoint.sh
}

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -f /etc/systemd/system/printventory.service || ! -d /opt/printventory ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  install_printventory_dependencies

  if check_for_gh_release "printventory" "TechJeeper/Printventory"; then
    msg_info "Stopping ${APP}"
    systemctl stop printventory
    msg_ok "Stopped ${APP}"

    msg_info "Updating ${APP}"
    CLEAN_INSTALL=1 fetch_and_deploy_gh_release "printventory" "TechJeeper/Printventory" "tarball"
    build_printventory
    msg_ok "Updated ${APP}"

    systemctl start printventory
    msg_ok "Started ${APP}"
    msg_ok "Updated successfully!"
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
