#!/usr/bin/env bash
# Delete the K3d cluster (all its Docker containers).
set -euo pipefail
k3d cluster delete iot
