#!/usr/bin/env python3
"""Wait for an authenticated vCenter API request using Terraform's settings."""
import base64
import json
import os
import ssl
import subprocess
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import HTTPSHandler, HTTPRedirectHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def terraform_settings():
    # Capture the sensitive value in memory; never put it in arguments or logs.
    expression = 'nonsensitive(jsonencode({server=var.vcenter_server, username=var.vcenter_username, password=var.vcenter_password, insecure=var.vcenter_allow_unverified_ssl}))\n'
    result = subprocess.run(
        ["terraform", "console", "-no-color"], input=expression, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60, check=False,
    )
    if result.returncode:
        raise RuntimeError("Could not read vCenter settings from Terraform; check initialization, inputs, and state lock.")
    try:
        settings = json.loads(json.loads(result.stdout))
        if not isinstance(settings, dict) or not all(isinstance(settings[k], str) and settings[k] for k in ("server", "username", "password")) or not isinstance(settings["insecure"], bool):
            raise ValueError
        return settings
    except (ValueError, KeyError, TypeError):
        raise RuntimeError("Terraform returned invalid vCenter settings.") from None


def wait_for_vcenter(settings, timeout=1800, interval=15):
    server = settings["server"]
    parsed = urlsplit(server if "://" in server else "https://" + server)
    if parsed.scheme != "https" or not parsed.netloc or parsed.username or parsed.password or parsed.path not in ("", "/") or parsed.query or parsed.fragment:
        raise ValueError("vcenter_server must be a host or HTTPS URL without a path or credentials")
    base = "https://" + parsed.netloc
    context = ssl._create_unverified_context() if settings["insecure"] else ssl.create_default_context()
    opener = build_opener(NoRedirect(), HTTPSHandler(context=context))
    auth = base64.b64encode((settings["username"] + ":" + settings["password"]).encode()).decode()
    deadline = time.monotonic() + timeout
    last_error = "not checked"
    print("Waiting for an authenticated vCenter API request to succeed.", flush=True)
    while time.monotonic() < deadline:
        token = None
        try:
            request = Request(base + "/api/session", method="POST", headers={"Authorization": "Basic " + auth, "Accept": "application/json"})
            with opener.open(request, timeout=max(0.1, min(10, deadline - time.monotonic()))) as response:
                token = json.load(response)
            if not isinstance(token, str) or not token:
                raise ValueError("Unexpected session response")
            request = Request(base + "/api/vcenter/datacenter", headers={"vmware-api-session-id": token, "Accept": "application/json"})
            with opener.open(request, timeout=max(0.1, min(10, deadline - time.monotonic()))) as response:
                result = json.load(response)
            if not isinstance(result, list):
                raise ValueError("Unexpected datacenter response")
            print("vCenter authentication and datacenter API request succeeded.", flush=True)
            return
        except HTTPError as exc:
            last_error = f"HTTP {exc.code}"
        except (URLError, TimeoutError, OSError) as exc:
            last_error = type(exc).__name__
        except (ValueError, json.JSONDecodeError):
            last_error = "unexpected API response"
        finally:
            if token:
                try:
                    request = Request(base + "/api/session", method="DELETE", headers={"vmware-api-session-id": token})
                    with opener.open(request, timeout=5):
                        pass
                except (HTTPError, URLError, TimeoutError, OSError):
                    pass
        print(f"vCenter API not ready ({last_error}); retrying.", flush=True)
        time.sleep(max(0, min(interval, deadline - time.monotonic())))
    raise TimeoutError(f"vCenter API did not become ready within {timeout} seconds (last result: {last_error}).")


def main():
    timeout = int(os.environ.get("VCENTER_READY_TIMEOUT_SECONDS", "1800"))
    interval = int(os.environ.get("VCENTER_READY_INTERVAL_SECONDS", "15"))
    if timeout <= 0 or interval <= 0:
        raise ValueError("vCenter readiness timeout and interval must be positive integers")
    wait_for_vcenter(terraform_settings(), timeout, interval)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, ValueError, TimeoutError, OSError, subprocess.TimeoutExpired) as exc:
        print(f"vCenter readiness check failed: {type(exc).__name__}", file=sys.stderr)
        if isinstance(exc, (RuntimeError, ValueError, TimeoutError)):
            print(str(exc), file=sys.stderr)
        sys.exit(1)
