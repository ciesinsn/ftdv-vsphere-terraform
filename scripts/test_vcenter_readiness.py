"""Exercise readiness retries without a live vCenter."""
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch
from urllib.error import HTTPError

spec = importlib.util.spec_from_file_location("vcenter_wait", Path(__file__).with_name("wait-for-vcenter.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class VCenterReadinessTests(unittest.TestCase):
    def test_terraform_sensitive_settings_are_decoded(self):
        settings = {"server": "vcenter.example", "username": "user", "password": "secret", "insecure": False}
        result = subprocess.CompletedProcess([], 0, stdout=json.dumps(json.dumps(settings)), stderr="")
        with patch.object(module.subprocess, "run", return_value=result) as run:
            self.assertEqual(module.terraform_settings(), settings)
            self.assertNotIn("secret", repr(run.call_args))

    def test_retries_and_closes_session(self):
        now = [0]
        methods = []

        class Opener:
            def open(self, req, timeout):
                methods.append(req.get_method())
                if len(methods) == 1:
                    raise HTTPError(req.full_url, 503, "not ready", None, None)
                return io.BytesIO(json.dumps("token" if req.get_method() == "POST" else []).encode())

        settings = {"server": "vcenter.example", "username": "user", "password": "secret", "insecure": False}
        with patch.object(module, "build_opener", return_value=Opener()), patch.object(module.time, "monotonic", side_effect=lambda: now[0]), patch.object(module.time, "sleep", side_effect=lambda seconds: now.__setitem__(0, now[0] + seconds)):
            module.wait_for_vcenter(settings, timeout=60, interval=15)
        self.assertEqual(methods, ["POST", "POST", "GET", "DELETE"])

    def test_timeout_does_not_succeed(self):
        now = [0]

        class Opener:
            def open(self, req, timeout):
                raise HTTPError(req.full_url, 503, "not ready", None, None)

        settings = {"server": "vcenter.example", "username": "user", "password": "secret", "insecure": False}
        with patch.object(module, "build_opener", return_value=Opener()), patch.object(module.time, "monotonic", side_effect=lambda: now[0]), patch.object(module.time, "sleep", side_effect=lambda seconds: now.__setitem__(0, now[0] + seconds)):
            with self.assertRaises(TimeoutError):
                module.wait_for_vcenter(settings, timeout=30, interval=15)


if __name__ == "__main__":
    unittest.main()
