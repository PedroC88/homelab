import copy
import importlib.util
from pathlib import Path
import unittest

from ansible.errors import AnsibleFilterError


path = Path(__file__).resolve().parents[1] / "ansible/playbooks/filter_plugins/firewall_plan.py"
spec = importlib.util.spec_from_file_location("firewall_plan", path)
plugin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin)


class FirewallPlanTests(unittest.TestCase):
    def setUp(self):
        self.vlans = [
            {"interface": "vlan4", "firewall": {"name": "secure", "management_access": True, "rules": []}},
            {"interface": "vlan6", "firewall": {"name": "general", "management_access": False, "rules": [
                {"name": "plex", "enabled": False, "source": {"zone": "general"},
                 "destination": {"zone": "secure", "address": None}, "protocol": "tcp",
                 "destination_port": [32400, 32469], "action": "accept"},
            ]}},
        ]
        self.dhcp = {
            "configured": [{"interface": "vlan4", "network": "192.168.4.0/24"},
                           {"interface": "vlan6", "network": "192.168.6.0/24"}],
            "management": [{"interface": "ether5", "network": "192.168.88.0/24"}],
        }

    def plan(self, vlans=None):
        return plugin.firewall_plan(self.vlans if vlans is None else vlans, self.dhcp, ["ether1"])

    def test_plex_is_disabled_until_address_is_supplied(self):
        self.assertFalse(any("dst-port=32400,32469" in rule["arguments"] for rule in self.plan()))
        plex = self.vlans[1]["firewall"]["rules"][0]
        plex["enabled"] = True
        with self.assertRaises(AnsibleFilterError):
            self.plan()
        plex["destination"]["address"] = "192.168.4.55"
        rule = next(rule for rule in self.plan() if rule["label"] == "plex to vlan4")
        for expected in ("src-address=192.168.6.0/24", "dst-address=192.168.4.55", "protocol=tcp", "dst-port=32400,32469"):
            self.assertIn(expected, rule["arguments"])

    def test_destination_ports_are_nonempty_integer_lists_with_protocol(self):
        plex = self.vlans[1]["firewall"]["rules"][0]
        for ports in ([], 53, None, [0], [65536], [True], ["53"], [53, 65536]):
            with self.subTest(ports=ports), self.assertRaises(AnsibleFilterError):
                plex["destination_port"] = ports
                self.plan()
        plex["destination_port"] = [1, 65535]
        plex.pop("protocol")
        with self.assertRaises(AnsibleFilterError):
            self.plan()
        plex["protocol"] = "udp"
        plex["enabled"] = True
        plex["destination"]["address"] = "192.168.4.55"
        rule = next(rule for rule in self.plan() if rule["label"] == "plex to vlan4")
        self.assertIn("dst-port=1,65535", rule["arguments"])
        self.assertIn("protocol=udp", rule["arguments"])

    def test_wrong_address_or_zone_is_rejected(self):
        plex = self.vlans[1]["firewall"]["rules"][0]
        plex["enabled"] = True
        for destination in ({"zone": "secure", "address": "192.168.6.1"}, {"zone": "missing", "address": "192.168.4.1"}):
            with self.subTest(destination=destination):
                plex["destination"] = destination
                with self.assertRaises(AnsibleFilterError):
                    self.plan()

    def test_invalid_policy_is_rejected(self):
        for field, value in (("management_access", "yes"), ("name", "secure")):
            vlans = copy.deepcopy(self.vlans)
            vlans[1]["firewall"][field] = value
            with self.subTest(field=field), self.assertRaises(AnsibleFilterError):
                self.plan(vlans)

    def test_optional_firewall_is_skipped(self):
        self.vlans[1].pop("firewall")
        self.assertFalse(any("vlan6" in " ".join(rule["arguments"]) for rule in self.plan()))

    def test_internet_and_zone_rules_preserve_order_and_direction(self):
        self.vlans[0]["firewall"]["rules"] = [
            {"name": "deny-host", "source": {"zone": "secure", "address": "192.168.4.20"},
             "destination": {"zone": "general"}, "action": "drop"},
            {"name": "secure-general", "source": {"zone": "secure"},
             "destination": {"zone": "general"}, "action": "accept"},
            {"name": "internet", "source": {"zone": "secure"},
             "destination": {"zone": "internet"}, "action": "accept"},
        ]
        rules = self.plan()
        named = [rule for rule in rules if rule["label"].startswith(("deny-host", "secure-general", "internet"))]
        self.assertEqual([rule["label"] for rule in named], ["deny-host to vlan6", "secure-general to vlan6", "internet to ether1"])
        self.assertIn("src-address=192.168.4.20", named[0]["arguments"])
        self.assertIn("dst-address=192.168.6.0/24", named[1]["arguments"])
        self.assertIn("out-interface=ether1", named[2]["arguments"])
        self.assertFalse(any("in-interface=vlan6" in rule["arguments"] and "out-interface=vlan4" in rule["arguments"] for rule in rules))

    def test_any_destination_allows_secure_to_all_routed_networks(self):
        self.vlans[0]["firewall"]["rules"] = [
            {"name": "secure-any", "source": {"zone": "secure"},
             "destination": {"zone": "any"}, "action": "accept"}
        ]
        rule = next(rule for rule in self.plan() if rule["label"] == "secure-any")
        self.assertIn("in-interface=vlan4", rule["arguments"])
        self.assertIn("src-address=192.168.4.0/24", rule["arguments"])
        self.assertFalse(any(arg.startswith(("out-interface=", "dst-address=")) for arg in rule["arguments"]))

    def test_any_is_reserved_and_can_be_restricted_by_address(self):
        self.vlans[1]["firewall"]["name"] = "any"
        with self.assertRaises(AnsibleFilterError):
            self.plan()
        self.vlans[1]["firewall"]["name"] = "general"
        self.vlans[0]["firewall"]["rules"] = [
            {"name": "secure-host", "source": {"zone": "secure"},
             "destination": {"zone": "any", "address": "192.168.88.10"}, "action": "accept"}
        ]
        rule = next(rule for rule in self.plan() if rule["label"] == "secure-host")
        self.assertIn("dst-address=192.168.88.10", rule["arguments"])


if __name__ == "__main__":
    unittest.main()
