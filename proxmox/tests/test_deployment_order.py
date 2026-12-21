import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[2]


class DeploymentOrderTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="homelab-deployments-")
        self.addCleanup(self.temp.cleanup)
        self.proxmox = Path(self.temp.name) / "proxmox"
        variables = self.proxmox / "ansible" / "variables"
        inventories = self.proxmox / "ansible" / "inventories"
        variables.mkdir(parents=True)
        inventories.mkdir()
        (variables / "vms").mkdir()
        (variables / "vms" / "hass-variables.yml").write_text('vm_type: "hass"\n')
        (variables / "proxmox-infrastructure.yml").write_text(
            'nas_server_ip: "192.0.2.2"\n'
        )
        (self.proxmox / "terraform" / "vms").mkdir(parents=True)
        (self.proxmox / "terraform" / "vms" / "template.tf").write_text("")
        (variables / "secrets.yml").write_text("")
        (variables / "source-code-variables.yml").write_text("")
        (inventories / "pve1-inventory.ini").write_text("")
        for name in ("configure-proxmox.sh", "load-deployments.py"):
            shutil.copy2(ROOT / "proxmox" / name, self.proxmox / name)
        (self.proxmox / "load-helper-functions.sh").write_text(
            """
TEMP_DIR=tmp
ansible_relative_path=ansible
ansible_vars_relative_path=ansible/variables
variables_templates_relative_path=ansible/variables/templates
ansible_inventories_relative_path=ansible/inventories
terraform_relative_path=terraform
terraform_templates_vms_relative_path=terraform/vms
terraform_instances_vms_relative_path=terraform/vms/instances
SSH_KEYS_PATH=../tmp/ssh_keys
PROXMOX_SERVER_IP=192.0.2.1
PROXMOX_SERVER_PORT=8006
validate-paths() { :; }
curl() { :; }
ansible-playbook() {
    if [[ "$*" == *validate-secrets.yml* ]]; then
        echo "SECRETS:$HOMELAB_REQUIRED_SECRET_NAMES"
    else
        echo "TASK:${*: -1}"
    fi
}
deploy-container() {
    echo "LXC:$1"
    [[ "$1" != "${TEST_FAIL_DEPLOYMENT:-}" ]]
}
deploy-vm() { echo "VM:$1:${2:-false}"; }
"""
        )

    def run_deployment(self, main, extension=None, fail=None):
        (self.proxmox / "configure-proxmox.yml").write_text(
            "skipSilently: yes\n" + main
        )
        if extension is not None:
            (self.proxmox / "configure-proxmox-extension.yml").write_text(extension)
        env = os.environ.copy()
        if fail is not None:
            env["TEST_FAIL_DEPLOYMENT"] = fail
        return subprocess.run(
            ["bash", "./configure-proxmox.sh"],
            cwd=self.proxmox,
            env=env,
            capture_output=True,
            text=True,
            timeout=30,
        )

    def test_order_overrides_custom_workflow_and_extension_entries(self):
        result = self.run_deployment(
            """deployments:
  - {name: alpha, type: lxc, enabled: yes}
  - {name: monitor, type: lxc, enabled: yes}
  - {name: plex, type: lxc, enabled: yes}
  - {name: beta, type: lxc, enabled: yes}
  - {name: windscribe, type: vm, enabled: yes}
  - {name: disabled, type: lxc, enabled: yes}
""",
            """deployments:
  - {name: beta, type: lxc, enabled: yes}
  - {name: alpha, type: lxc, enabled: yes}
  - {name: disabled, type: lxc, enabled: no}
  - {name: extra, type: vm, enabled: yes}
""",
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        expected = (
            "TASK:ansible/playbooks/proxmox/enable-hardware-monitoring.yml",
            "LXC:monitor",
            "The Plex container deployment section has been temporarily disabled",
            "VM:windscribe:true",
            "LXC:beta",
            "LXC:alpha",
            "VM:extra:true",
        )
        positions = [result.stdout.index(text) for text in expected]
        self.assertEqual(positions, sorted(positions))
        self.assertNotIn("LXC:disabled", result.stdout)
        self.assertNotIn("LXC:plex", result.stdout)

    def test_existing_default_deployment_order_is_preserved(self):
        settings = (ROOT / "proxmox" / "configure-proxmox.yml").read_text()
        result = self.run_deployment(settings.replace("enabled: no", "enabled: yes"))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        expected = (
            "VM:trueNAS:true",
            "LXC:pbs",
            "TASK:ansible/playbooks/proxmox/enable-hardware-monitoring.yml",
            "LXC:monitor",
            "LXC:nginx",
            "LXC:cloudflare",
            "VM:windscribe:true",
            "LXC:gethomepage",
            "TASK:ansible/playbooks/vms/install-virtual-machine.yml",
            "TASK:ansible/playbooks/proxmox/configure-mount-points.yml",
            "The Plex container deployment section has been temporarily disabled",
            "LXC:torrents",
            "LXC:arr",
            "LXC:firefly",
            "LXC:ai",
            "LXC:firefly_integrator",
            "LXC:openrgb",
            "LXC:chartin_sites",
            "LXC:charter_nextcloud",
            "LXC:paperless_ngx",
            "LXC:n8n",
        )
        positions = [result.stdout.index(text) for text in expected]
        self.assertEqual(positions, sorted(positions))

    def test_enabled_extension_service_affects_secret_preflight(self):
        result = self.run_deployment(
            "deployments: []\n",
            "deployments:\n  - {name: custom, type: lxc, enabled: yes, required_secrets: [extension_secret]}\n",
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("extension_secret", result.stdout)
        self.assertIn("LXC:custom", result.stdout)

    def test_extension_can_disable_public_service_and_its_secret_requirement(self):
        result = self.run_deployment(
            "deployments:\n  - {name: custom, type: lxc, enabled: yes, required_secrets: [original_secret]}\n",
            "deployments:\n  - {name: custom, type: lxc, enabled: no, required_secrets: [extension_secret]}\n",
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("original_secret", result.stdout)
        self.assertNotIn("extension_secret", result.stdout)
        self.assertNotIn("LXC:custom", result.stdout)

    def test_secret_requirements_use_overridden_deployments_and_are_deduplicated(self):
        result = self.run_deployment(
            """deployments:
  - {name: custom, type: lxc, enabled: yes, required_secrets: [old_secret]}
  - {name: another, type: lxc, enabled: yes, required_secrets: [shared_secret]}
""",
            """deployments:
  - {name: custom, type: lxc, enabled: yes, required_secrets: [shared_secret, new_secret]}
""",
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        secrets_line = next(line for line in result.stdout.splitlines() if line.startswith("SECRETS:"))
        self.assertNotIn("old_secret", secrets_line)
        self.assertEqual(secrets_line.count("shared_secret"), 1)
        self.assertIn("new_secret", secrets_line)

    def test_conditional_secret_requirement_respects_enabled_provider_override(self):
        main = """deployments:
  - name: consumer
    type: lxc
    enabled: yes
    required_secrets:
      - {name: needed_secret, unless_enabled: provider}
  - {name: provider, type: lxc, enabled: yes}
"""
        result = self.run_deployment(main)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("needed_secret", result.stdout)
        result = self.run_deployment(
            main, "deployments:\n  - {name: provider, type: lxc, enabled: no}\n"
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("needed_secret", result.stdout)

    def test_invalid_configuration_fails_before_deployment(self):
        for settings in (
            "deployments: [\n",
            "deployments:\n  - {name: bad, type: lxc, enabled: maybe}\n",
            "deployments:\n  - {name: bad, type: invalid, enabled: yes}\n",
            "deployments:\n  - {name: bad, type: lxc, enabled: yes, required_secrets: wrong}\n",
            "deployments:\n  - {name: bad, type: lxc, enabled: yes, required_secrets: ['a,b']}\n",
            "deployments:\n  - {name: bad, type: lxc, enabled: yes, required_secrets: [{name: secret}]}\n",
            "deployments:\n  - {name: bad, type: lxc, enabled: yes, required_secrets: [{name: secret, unless_enabled: 42}]}\n",
            "deployments:\n  - {name: bad, type: lxc, enabled: yes}\n"
            "  - {name: bad, type: lxc, enabled: no}\n",
            "deployCloudflare: yes\n",
            "deployments:\n  - {name: truenas_storage, type: task, enabled: yes}\n",
        ):
            with self.subTest(settings=settings):
                result = self.run_deployment(settings)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Invalid deployment configuration", result.stderr)
                self.assertNotIn("SECRETS:", result.stdout)
                self.assertNotIn("LXC:", result.stdout)

    def test_deployment_failure_stops_following_entries(self):
        result = self.run_deployment(
            """deployments:
  - {name: first, type: lxc, enabled: yes}
  - {name: next, type: lxc, enabled: yes}
""",
            fail="first",
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("LXC:first", result.stdout)
        self.assertNotIn("LXC:next", result.stdout)

    def test_truenas_setup_requires_and_targets_generated_vm_inventory(self):
        source = ROOT / "proxmox/ansible/playbooks/vms/trueNAS-setup.yml"
        plays = yaml.safe_load(source.read_text())
        self.assertEqual(plays[2]["hosts"], "{{ vm_type }}")
        probe = self.proxmox / "inventory-probe.yml"
        probe.write_text(yaml.safe_dump([{
            "hosts": "localhost",
            "connection": "local",
            "gather_facts": False,
            "tasks": [plays[0]["tasks"][0]],
        }]))
        inventory = self.proxmox / "inventory.ini"
        env = os.environ.copy()
        env.pop("ANSIBLE_CONFIG", None)
        for contents, succeeds in (
            ("[nas]\n192.0.2.100\n", False),
            ("[trueNAS]\n192.0.2.100\n", True),
        ):
            with self.subTest(succeeds=succeeds):
                inventory.write_text(contents)
                result = subprocess.run(
                    ["ansible-playbook", "-i", str(inventory), "-e", "vm_type=trueNAS", str(probe)],
                    cwd=self.proxmox,
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=30,
                )
                self.assertEqual(result.returncode == 0, succeeds, result.stdout + result.stderr)
                if not succeeds:
                    self.assertIn("generated VM inventory", result.stdout)


if __name__ == "__main__":
    unittest.main()
