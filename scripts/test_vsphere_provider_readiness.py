"""Verify provider preflight retries without connecting to vCenter."""
import importlib.util
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("provider_wait", Path(__file__).with_name("wait-for-vsphere-provider.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ProviderReadinessTests(unittest.TestCase):
    def test_pbm_503_retries_then_succeeds(self):
        clock = [0]
        results = [subprocess.CompletedProcess([], 1, "", 'Error: POST "/pbm": 503 Service Unavailable'), subprocess.CompletedProcess([], 0, "", "")]
        with patch.object(module.subprocess, "run", side_effect=results) as run, patch.object(module.time, "monotonic", side_effect=lambda: clock[0]), patch.object(module.time, "sleep", side_effect=lambda seconds: clock.__setitem__(0, clock[0] + seconds)):
            module.wait_for_provider(timeout=60, interval=15)
        self.assertEqual(run.call_count, 2)
        self.assertIn("-target=data.vsphere_datacenter.dc", run.call_args.args[0])
        self.assertIn("plan", run.call_args.args[0])

    def test_unrelated_failure_stops(self):
        failure = subprocess.CompletedProcess([], 1, "", "authentication failed")
        with patch.object(module.subprocess, "run", return_value=failure), self.assertRaises(RuntimeError):
            module.wait_for_provider(timeout=60, interval=15)

    def test_persistent_503_times_out(self):
        clock = [0]
        failure = subprocess.CompletedProcess([], 1, "", 'POST "/pbm": 503')
        with patch.object(module.subprocess, "run", return_value=failure), patch.object(module.time, "monotonic", side_effect=lambda: clock[0]), patch.object(module.time, "sleep", side_effect=lambda seconds: clock.__setitem__(0, clock[0] + seconds)), self.assertRaises(TimeoutError):
            module.wait_for_provider(timeout=30, interval=15)


if __name__ == "__main__":
    unittest.main()
