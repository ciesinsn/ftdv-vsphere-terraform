#!/usr/bin/env bash
# Cisco Live workshop bootstrap; not required outside Cisco Live.
# Keep this launcher in the lab image so VMware Tools can invoke it.
set -euo pipefail
umask 077
lab_dir=/usr/local/bin/ftdv-lab
marker_file="$lab_dir/.generated/first-boot-deploy.done"

if (( EUID != 0 )); then
  echo "Run this script as root, for example with sudo." >&2
  exit 1
fi
if [[ -f "$marker_file" ]]; then
  echo "First-boot deployment already completed; nothing to do."
  exit 0
fi
if systemctl is-active --quiet ftdv-workshop-deploy.service; then
  echo "First-boot deployment is already running."
  exit 0
fi
systemctl reset-failed ftdv-workshop-deploy.service 2>/dev/null || true

# The transient unit is independent of VMware Tools. Its inline bootstrap
# pulls first, then executes the worker from the updated checkout. Thus the
# worker and its helper scripts do not need to be present in the base image.
systemd-run \
  --unit=ftdv-workshop-deploy \
  --property=Type=exec \
  /bin/bash -c '
    set -euo pipefail
    lab_dir="$1"
    cd "$lab_dir"
    echo "Updating the workshop repository."
    GIT_TERMINAL_PROMPT=0 git -c safe.directory="$lab_dir" pull --ff-only
    exec /bin/bash "$lab_dir/scripts/first-boot-worker.sh"
  ' -- "$lab_dir"
echo "Deployment started. View progress with: journalctl -u ftdv-workshop-deploy -f"
