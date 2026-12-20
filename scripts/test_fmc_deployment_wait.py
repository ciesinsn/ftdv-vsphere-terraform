"""Test the destroy wait without calling cdFMC."""
import importlib.util
import io
import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("fmc_wait", Path(__file__).with_name("wait-for-fmc-deployment.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class DestroyWaitTests(unittest.TestCase):
    def test_waits_for_deployment_and_quiet_interval(self):
        clock = [0]
        jobs = [
            [{"deviceList": [{"deviceUUID": "device-1"}]}],
            [], [], [],
        ]
        job_calls = []

        def request(req, **kwargs):
            if "/inventory/managers" in req.full_url:
                result = {"items": [{"fmcDomainUid": "e276abec-e0f2-11e3-8169-6d9ed49b625f"}]}
            else:
                job_calls.append(clock[0])
                result = {"items": jobs.pop(0)}
            return io.BytesIO(json.dumps(result).encode())

        env = {"FMC_URL": "https://example.test/firewall", "FMC_TOKEN": "test", "FMC_DEVICE_IDS": '["device-1"]', "FMC_TIMEOUT": "60", "FMC_QUIET_SECONDS": "20"}
        with patch.dict(os.environ, env, clear=True), patch.object(module, "urlopen", side_effect=request), patch.object(module.time, "monotonic", side_effect=lambda: clock[0]), patch.object(module.time, "sleep", side_effect=lambda seconds: clock.__setitem__(0, clock[0] + seconds)):
            module.main()
        self.assertEqual(job_calls, [0, 10, 20, 30])

    def test_zero_page_with_remaining_results_fails(self):
        with self.assertRaises(ValueError):
            module.page_next_offset([], {"count": 1, "limit": 0}, 0, 100)


if __name__ == "__main__":
    unittest.main()
