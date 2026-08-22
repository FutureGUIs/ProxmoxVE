#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: community-scripts contributor
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/TechJeeper/Printventory

if [[ -n "${FUNCTIONS_FILE_PATH:-}" ]]; then
  source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
else
  if ! command -v curl >/dev/null 2>&1; then
    apt-get update
    apt-get install -y curl
  fi

  APPLICATION="${APPLICATION:-Printventory}"
  app="${app:-printventory}"
  PASSWORD="${PASSWORD:-}"
  SSH_ROOT="${SSH_ROOT:-no}"
  SSH_AUTHORIZED_KEY="${SSH_AUTHORIZED_KEY:-}"
  CACHER="${CACHER:-no}"
  CACHER_IP="${CACHER_IP:-}"

  install_functions_url="https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/install.func"
  install_functions="$(curl -fsSL "$install_functions_url")" || {
    echo "ERROR: Unable to download the ProxmoxVE install framework from $install_functions_url" >&2
    exit 1
  }
  source /dev/stdin <<<"$install_functions"
fi

if ! declare -F setting_up_container >/dev/null; then
  echo "ERROR: The ProxmoxVE install framework did not load correctly." >&2
  exit 1
fi

color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

msg_info "Installing Dependencies"
$STD apt install -y \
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
msg_ok "Installed Dependencies"

NODE_VERSION="22" setup_nodejs

msg_info "Installing Printventory"
rm -rf /opt/printventory
$STD git clone --depth 1 --branch main \
  https://github.com/TechJeeper/Printventory.git \
  /opt/printventory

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
git rev-parse HEAD >"$HOME/.printventory"

mkdir -p /var/lib/printventory /mnt/models /root/.config
rm -rf /root/.config/Printventory
ln -s /var/lib/printventory /root/.config/Printventory
msg_ok "Installed Printventory"

msg_info "Creating Service"
cat <<EOF >/etc/systemd/system/printventory.service
[Unit]
Description=Printventory Server
Documentation=https://github.com/TechJeeper/Printventory
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=/opt/printventory
Environment=DISPLAY=:99
Environment=PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true
Environment=PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium
Environment=DCONF_DISABLE=1
Environment=GIO_USE_VFS=local
Environment=GIO_USE_VOLUME_MONITOR=unix
Environment=DBUS_FATAL_WARNINGS=0
Environment=PRINTVENTORY_GPU=swiftshader
ExecStart=/opt/printventory/docker-entrypoint.sh --server
Restart=on-failure
RestartSec=10
KillMode=control-group
TimeoutStopSec=30

[Install]
WantedBy=multi-user.target
EOF

systemctl enable -q --now printventory

printventory_ready=0
for attempt in {1..30}; do
  if curl -fsS --max-time 2 http://127.0.0.1:5000/ >/dev/null 2>&1; then
    printventory_ready=1
    break
  fi
  sleep 1
done

if [[ "$printventory_ready" != "1" ]]; then
  journalctl -u printventory -n 50 --no-pager >&2
  msg_error "Printventory did not become ready on port 5000."
  exit 1
fi
msg_ok "Created Service"

motd_ssh
customize

if [[ -n "${PRINTVENTORY_SCRIPT_ROOT:-}" ]]; then
  cat <<EOF >/usr/bin/update
#!/usr/bin/env bash
export COMMUNITY_SCRIPTS_URL="${PRINTVENTORY_SCRIPT_ROOT}"
bash -c "\$(curl -fsSL \"\$COMMUNITY_SCRIPTS_URL/ct/printventory.sh\")" -s update
EOF
  chmod +x /usr/bin/update
fi

cleanup_lxc
