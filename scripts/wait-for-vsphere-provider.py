#!/usr/bin/env python3
"""Wait for the vSphere provider to initialize before the first-boot apply."""
import os
import subprocess
import sys
import time


def wait_for_provider(timeout=1800, interval=15):
    deadline = time.monotonic() + timeout
    command = ["terraform", "plan", "-refresh=false", "-target=data.vsphere_datacenter.dc", "-input=false", "-no-color", "-var=desired_nodes=2", "-var=ftd_cluster_members=2"]
    print("Waiting for Terraform's vSphere provider, including PBM, to initialize.", flush=True)
    while time.monotonic() < deadline:
        remaining = deadline - time.monotonic()
        try:
            result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=min(90, remaining), check=False)
        except subprocess.TimeoutExpired:
            print("vSphere provider check timed out; retrying.", flush=True)
        else:
            if result.returncode == 0:
                print("Terraform vSphere provider preflight succeeded.", flush=True)
                return
            # Only retry the observed transient PBM error. Other failures need
            # attention rather than an unattended loop that hides the cause.
            output = result.stdout + result.stderr
            if "/pbm" not in output.lower() or "503" not in output:
                raise RuntimeError("Terraform preflight failed for a reason other than PBM HTTP 503. Run the documented targeted plan to inspect the error.")
            print("vSphere PBM returned HTTP 503; retrying.", flush=True)
        time.sleep(max(0, min(interval, deadline - time.monotonic())))
    raise TimeoutError(f"vSphere provider did not become ready within {timeout} seconds.")


if __name__ == "__main__":
    try:
        wait_for_provider()
    except (OSError, RuntimeError, TimeoutError) as exc:
        print(f"vSphere provider readiness failed: {exc}", file=sys.stderr)
        sys.exit(1)
