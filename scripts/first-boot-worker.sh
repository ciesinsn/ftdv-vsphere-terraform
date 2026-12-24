#!/usr/bin/env bash
# Cisco Live workshop deployment worker. Called after the bootstrap Git pull.
set -euo pipefail
umask 077
lab_dir=/usr/local/bin/ftdv-lab
session_file=/dcloud/session.xml
tfvars_file="$lab_dir/terraform.tfvars"
marker_file="$lab_dir/.generated/first-boot-deploy.done"
if (( EUID != 0 )); then
  echo "Run this script as root." >&2
  exit 1
fi

cd "$lab_dir"
mkdir -p .generated
# Prevent two boot/manual invocations from running Terraform simultaneously.
exec 9>.generated/first-boot-deploy.lock
flock -n 9 || { echo "A first-boot deployment is already running." >&2; exit 1; }

if [[ -f "$marker_file" ]]; then
  echo "First-boot deployment already completed; nothing to do."
  exit 0
fi

if [[ ! -f "$session_file" || ! -r "$session_file" ]]; then
  echo "Cannot read $session_file; ensure /dcloud is mounted before starting." >&2
  exit 1
fi
if [[ ! -f "$tfvars_file" || ! -w "$tfvars_file" ]]; then
  echo "Cannot update $tfvars_file." >&2
  exit 1
fi

# ElementTree parses the XML rather than matching text with grep. Replace an
# existing assignment instead of appending a duplicate Terraform variable.
python3 - "$session_file" "$tfvars_file" <<'PY'
import os
from pathlib import Path
import re
import sys
import tempfile
import xml.etree.ElementTree as ET

session_file, tfvars_file = map(Path, sys.argv[1:])
try:
    root = ET.parse(session_file).getroot()
    ids = root.findall("./id")
    if root.tag != "session" or len(ids) != 1 or ids[0].text is None:
        raise ValueError("expected exactly one session/id element")
    session_id = ids[0].text.strip()
    if not re.fullmatch(r"[0-9]+", session_id):
        raise ValueError("session/id must contain only digits")
    session_id = str(int(session_id))
    content = tfvars_file.read_text(encoding="utf-8")
    assignment = re.compile(r"^[ \t]*deployment_number[ \t]*=.*$", re.MULTILINE)
    matches = list(assignment.finditer(content))
    if len(matches) > 1:
        raise ValueError("terraform.tfvars has multiple deployment_number assignments")
    line = f"deployment_number = {session_id}"
    if matches:
        content = assignment.sub(lambda _: line, content, count=1)
    else:
        content = content.rstrip("\n") + "\n" + line + "\n"
    metadata = tfvars_file.stat()
    fd, temp_name = tempfile.mkstemp(prefix=".terraform.tfvars.", dir=tfvars_file.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as temp:
            os.fchmod(temp.fileno(), metadata.st_mode & 0o7777)
            os.fchown(temp.fileno(), metadata.st_uid, metadata.st_gid)
            temp.write(content)
            temp.flush()
            os.fsync(temp.fileno())
        os.replace(temp_name, tfvars_file)
    finally:
        if os.path.exists(temp_name):
            os.unlink(temp_name)
    print(f"Using dCloud session ID {session_id} as deployment_number.", flush=True)
except (ET.ParseError, OSError, ValueError) as exc:
    print(f"Could not prepare deployment_number: {exc}", file=sys.stderr)
    sys.exit(1)
PY

# Resolve the vCenter settings from Terraform and wait for an authenticated
# API call before starting the apply. The helper never prints credentials.
python3 "$lab_dir/scripts/wait-for-vcenter.py"

# A targeted plan initializes the actual vSphere provider, including PBM.
# It is read-only and does not retry an apply that may have made changes.
python3 "$lab_dir/scripts/wait-for-vsphere-provider.py"

# Terraform must already be initialized in this directory by the lab image.
terraform apply -auto-approve -var='desired_nodes=2' -var='ftd_cluster_members=2'
touch "$marker_file"
echo "First-boot deployment completed."
