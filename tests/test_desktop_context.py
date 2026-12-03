import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "utils"))
import controlcenter as cc
import desktop_context as dc


class DesktopContextTest(unittest.TestCase):
    def ruleset(self, packets=1, verdict="accept"):
        return {"nftables": [
            {"table": {"family": "inet", "name": "filter"}},
            {"chain": {"family": "inet", "table": "filter", "name": "input",
                       "hook": "input", "policy": "drop"}},
            {"rule": {"family": "inet", "table": "filter", "chain": "input",
                      "expr": [{"counter": {"packets": packets, "bytes": packets * 64}},
                               {verdict: None}]}}
        ]}

    def test_signature(self):
        first = cc.parse_firewall_ruleset(self.ruleset())
        self.assertEqual(dc.fingerprint(first), dc.fingerprint(cc.parse_firewall_ruleset(self.ruleset(99))))
        self.assertNotEqual(dc.fingerprint(first), dc.fingerprint(cc.parse_firewall_ruleset(self.ruleset(verdict="drop"))))
        self.assertIsNone(dc.fingerprint({"readable": False}))

    def test_poll_and_unavailable(self):
        vm = {"name": "lab", "state": "running", "uri": "qemu:///system"}
        with tempfile.TemporaryDirectory() as temp, patch.object(dc, "STATE", Path(temp) / "journal.json"), \
             patch.object(cc, "read_network", return_value={"readable": True, "interfaces": []}), \
             patch.object(cc, "read_firewall", return_value=cc.parse_firewall_ruleset(self.ruleset())), \
             patch.object(cc, "read_containers", return_value=[]), \
             patch.object(cc, "read_vms", return_value=([vm], {"qemu:///system": "ok"})) as vms:
            dc.poll("default", ["DP-1"])
            vms.return_value = ([], {"qemu:///system": "Unavailable"})
            second = dc.poll("focus", ["DP-1"])
            self.assertTrue(any(e["kind"] == "mode" for e in second["events"]))
            self.assertFalse(any(e["kind"] == "vm" for e in second["events"]))
            vms.return_value = ([{**vm, "state": "shut off"}], {"qemu:///system": "ok"})
            third = dc.poll("focus", ["DP-1"])
            self.assertTrue(any(e["kind"] == "vm" and "shut off" in e["detail"] for e in third["events"]))

    def test_bad_address_response(self):
        with patch.object(cc, "output", return_value="not json"):
            self.assertFalse(cc.read_network()["readable"])


if __name__ == "__main__":
    unittest.main()
