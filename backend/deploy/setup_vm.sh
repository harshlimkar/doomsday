#!/usr/bin/env bash
# One-click deployment script for Google Cloud Platform (Compute Engine VM or Cloud Shell)
set -euo pipefail

echo "==> 1. Installing Docker and Git"
sudo apt-get update -y
sudo apt-get install -y docker.io git
sudo systemctl enable --now docker || true
sudo usermod -aG docker "$USER" || true

echo "==> 2. Cloning Latest Doomsday Watch Repository"
rm -rf doomsday
git clone https://github.com/harshlimkar/doomsday.git

echo "==> 3. Building and Starting Container"
cd doomsday/backend
sudo docker build -t doomsday-monitor .
sudo docker stop doomsday-monitor 2>/dev/null || true
sudo docker rm doomsday-monitor 2>/dev/null || true

sudo docker run -d \
  --name doomsday-monitor \
  --restart unless-stopped \
  doomsday-monitor

echo ""
echo "=================================================="
echo "==> SUCCESS: Doomsday Monitor is LIVE 24/7 on GCP!"
echo "=================================================="
sudo docker ps
echo ""
echo "To view live polling logs, run:"
echo "sudo docker logs -f doomsday-monitor"
