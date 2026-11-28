import importlib.util
from pathlib import Path
import unittest

from ansible.errors import AnsibleFilterError


plugin_path = Path(__file__).resolve().parents[1] / "ansible/playbooks/filter_plugins/dhcp_plan.py"
spec = importlib.util.spec_from_file_location("dhcp_plan", plugin_path)
plugin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin)


class DhcpPoolStateTests(unittest.TestCase):
    def plan(self, lines):
        return plugin.dhcp_plan(
            lines,
            [{"interface": "ether5", "ip_address": "192.168.88.1/24"}],
            [],
            ["1.1.1.1"],
        )

    def test_empty_next_pool_is_accepted_for_unprotected_pool(self):
        plan = self.plan(["ANSIBLE_POOL|*1|dhcp_pool0|"])
        self.assertEqual(plan["pools"], ["*1"])

    def test_empty_next_pool_ends_management_pool_chain(self):
        plan = self.plan([
            "ANSIBLE_SERVER|*2|management|ether5|management-pool",
            "ANSIBLE_MANAGEMENT_SERVER|*2",
            "ANSIBLE_POOL|*1|management-pool|",
            "ANSIBLE_POOL|*3|other|",
        ])
        self.assertEqual(plan["servers"], [])
        self.assertEqual(plan["pools"], ["*3"])

    def test_invalid_pool_fields_still_fail(self):
        for line in (
            "ANSIBLE_POOL||dhcp_pool0|",
            "ANSIBLE_POOL|*1||",
            "ANSIBLE_POOL|*1|dhcp_pool0",
            "ANSIBLE_POOL|*1|dhcp_pool0||extra",
        ):
            with self.subTest(line=line), self.assertRaises(AnsibleFilterError):
                self.plan([line])

    def test_empty_required_fields_of_other_records_still_fail(self):
        with self.assertRaises(AnsibleFilterError):
            self.plan(["ANSIBLE_SERVER|*2|management|ether5|"])


if __name__ == "__main__":
    unittest.main()
