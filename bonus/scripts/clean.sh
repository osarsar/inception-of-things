#!/usr/bin/env bash
# Delete the bonus K3d cluster and the local setup files.
set -euo pipefail
k3d cluster delete iot-bonus
rm -rf "$HOME/.iot-bonus"
