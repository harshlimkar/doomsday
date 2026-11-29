#!/usr/bin/env bash
# Runs once on a fresh Debian-based e2-micro VM (US region, free tier).
# Run as: bash setup_vm.sh
set -euo pipefail

echo "==> Installing Docker"
sudo apt-get update -y
sudo apt-get install -y docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"

echo "==> Pulling app files (copy manually or via scp)"
# scp -r backend/ user@VM_IP:~/doomsday-watch/

echo ""
echo "==> Done. Log out and back in for docker group, then run:"
echo "    cd ~/doomsday-watch"
echo "    docker build -t doomsday-watch ."
echo "    docker run -d --restart unless-stopped \\"
echo "      -v \$(pwd)/serviceAccountKey.json:/app/serviceAccountKey.json \\"
echo "      --name doomsday-watch doomsday-watch"
