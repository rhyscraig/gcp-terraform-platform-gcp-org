#!/bin/bash
set -euo pipefail

# GitHub Actions Self-Hosted Runner Installation Script
# Runs on f1-micro Compute Engine instance startup
# Installs dependencies, downloads runner, and prepares for configuration

echo "=== GitHub Actions Runner Startup Script ==="
echo "Time: $(date)"

# Update system packages
echo "[1/5] Updating system packages..."
apt-get update
apt-get upgrade -y

# Install required dependencies
echo "[2/5] Installing dependencies..."
apt-get install -y \
  git \
  curl \
  wget \
  build-essential \
  libssl-dev \
  libffi-dev \
  python3-dev \
  python3-pip \
  jq \
  unzip \
  sudo

# Create runner user (non-root)
echo "[3/5] Creating runner user..."
if ! id -u runner >/dev/null 2>&1; then
  useradd -m -s /bin/bash runner
  echo "runner ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers
fi

# Download and extract GitHub Actions runner
echo "[4/5] Downloading GitHub Actions runner..."
cd /home/runner
RUNNER_VERSION=$(curl -s https://api.github.com/repos/actions/runner/releases/latest | jq -r '.tag_name' | sed 's/v//')
RUNNER_URL="https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-arm64-${RUNNER_VERSION}.tar.gz"

sudo -u runner mkdir -p /home/runner/actions-runner
cd /home/runner/actions-runner

if [ "$(uname -m)" = "aarch64" ]; then
  RUNNER_ARCH="arm64"
else
  RUNNER_ARCH="x64"
fi

sudo -u runner wget -q "$RUNNER_URL" -O runner.tar.gz
sudo -u runner tar xzf runner.tar.gz

# Install runner dependencies
echo "[5/5] Installing runner dependencies..."
cd /home/runner/actions-runner
sudo -u runner ./bin/installdependencies.sh

# Create startup script
cat > /home/runner/start-runner.sh << 'RUNNER_SCRIPT'
#!/bin/bash
cd /home/runner/actions-runner

# This script is meant to be run manually or via systemd service
# Configure runner with: ./config.sh --url https://github.com/ORG --token TOKEN
# Start runner with: ./run.sh

if [ ! -f .runner ]; then
  echo "Runner not configured. Run:"
  echo "  ./config.sh --url https://github.com/darkmothcreative --token <TOKEN>"
  exit 1
fi

./run.sh
RUNNER_SCRIPT

chmod +x /home/runner/start-runner.sh
chown runner:runner /home/runner/start-runner.sh

# Create systemd service for auto-restart
cat > /etc/systemd/system/github-runner.service << 'SERVICE'
[Unit]
Description=GitHub Actions Self-Hosted Runner
After=network.target

[Service]
Type=simple
User=runner
WorkingDirectory=/home/runner/actions-runner
ExecStart=/home/runner/actions-runner/run.sh
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload

echo "=== Runner Installation Complete ==="
echo ""
echo "Next steps:"
echo "1. SSH into the instance"
echo "2. Run: cd /home/runner/actions-runner"
echo "3. Configure with: ./config.sh --url https://github.com/darkmothcreative --token <GITHUB_TOKEN>"
echo "4. Start runner with: ./run.sh (or enable service: sudo systemctl enable --now github-runner)"
echo ""
