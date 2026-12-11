import importlib.util
from pathlib import Path
import unittest

from ansible.errors import AnsibleFilterError


plugin_path = Path(__file__).resolve().parents[1] / "ansible/playbooks/filter_plugins/vlan_plan.py"
spec = importlib.util.spec_from_file_location("vlan_plan", plugin_path)
plugin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin)


class VlanPlanTests(unittest.TestCase):
    def setUp(self):
        self.bridges = [{"name": "lan", "ports": ["ether2", "ether6"]}]
        self.vlans = [
            {"id": 4, "interface": "vlan4-secure", "bridge": "lan",
             "tagged_ports": ["lan", "ether2"], "untagged_ports": []},
            {"id": 6, "interface": "vlan6-general", "bridge": "lan",
             "tagged_ports": ["lan", "ether2"], "untagged_ports": ["ether6"]},
        ]

    def plan(self):
        return plugin.vlan_plan(self.vlans, self.bridges, ["ether1", "ether2", "ether5", "ether6"])

    def test_plans_trunk_access_and_bridge(self):
        self.assertEqual(self.plan(), {
            "bridges": ["lan"],
            "trunks": ["ether2"],
            "access": [{"interface": "ether6", "pvid": 6}],
        })

    def test_empty_vlan_list_preserves_unfiltered_bridge(self):
        self.vlans = []
        self.assertEqual(self.plan(), {"bridges": [], "trunks": [], "access": []})

    def test_rejects_duplicate_vlan_ids_across_bridges(self):
        self.bridges.append({"name": "other", "ports": ["ether7"]})
        self.vlans[1] = {
            "id": 4, "interface": "vlan4-other", "bridge": "other",
            "tagged_ports": ["other", "ether7"], "untagged_ports": [],
        }
        with self.assertRaisesRegex(AnsibleFilterError, "Duplicate VLAN ID 4"):
            self.plan()

    def test_rejects_duplicate_interface_names(self):
        self.vlans[1]["interface"] = self.vlans[0]["interface"]
        with self.assertRaisesRegex(AnsibleFilterError, "duplicate VLAN interface"):
            self.plan()

    def test_rejects_conflicting_or_unsafe_configuration(self):
        mutations = [
            lambda v: v[0].update(id=0),
            lambda v: v[0].update(id=True),
            lambda v: v[1].update(id=4),
            lambda v: v[0].update(interface="ether5"),
            lambda v: v[0].update(bridge="unknown"),
            lambda v: v[0].update(tagged_ports=["ether2"]),
            lambda v: v[0].update(tagged_ports=["lan", "ether5"]),
            lambda v: v[0].update(untagged_ports=["ether1"]),
            lambda v: v[0].update(untagged_ports=["ether2"]),
            lambda v: v[0].update(untagged_ports=["ether6"]),
            lambda v: v[1].update(untagged_ports=[]),
        ]
        for mutate in mutations:
            with self.subTest(mutation=mutate):
                self.setUp()
                mutate(self.vlans)
                with self.assertRaises(AnsibleFilterError):
                    self.plan()


if __name__ == "__main__":
    unittest.main()
