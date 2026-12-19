import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class SecretValidationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="homelab test ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.proxmox = self.root / "proxmox"
        self.variables = self.proxmox / "ansible" / "variables"
        self.variables.mkdir(parents=True)

        for relative in (
            "global-helpers.sh",
            "proxmox/configure-proxmox.sh",
            "proxmox/load-helper-functions.sh",
            "proxmox/ansible/ansible.cfg",
            "proxmox/ansible/playbooks/proxmox/validate-secrets.yml",
        ):
            target = self.root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, target)

        (self.variables / "proxmox-infrastructure.yml").write_text(
            'proxmox_network_subnet: "192.0.2"\n'
            'proxmox_server_ip: "192.0.2.1"\n'
            'proxmox_server_port: "8006"\n'
        )
        self.bin = self.root / "bin"
        self.bin.mkdir()
        curl = self.bin / "curl"
        curl.write_text('#!/bin/sh\n: > "$TEST_CURL_CALLED"\nexit "${TEST_CURL_EXIT:-1}"\n')
        curl.chmod(0o755)
        self.marker = self.root / "curl-called"

    def run_deployment(self, flag, secrets=None, curl_exit=1):
        (self.proxmox / "configure-proxmox.yml").write_text(
            f"skipSilently: yes\n{flag}: yes\n"
        )
        secret_file = self.variables / "secrets.yml"
        if secrets is None:
            secret_file.unlink(missing_ok=True)
        else:
            secret_file.write_text(secrets)
        self.marker.unlink(missing_ok=True)
        env = os.environ.copy()
        env["PATH"] = str(self.bin) + os.pathsep + env["PATH"]
        env["TEST_CURL_CALLED"] = str(self.marker)
        env["TEST_CURL_EXIT"] = str(curl_exit)
        return subprocess.run(
            ["bash", "./configure-proxmox.sh"],
            cwd=self.proxmox,
            env=env,
            capture_output=True,
            text=True,
            timeout=60,
        )

    def test_missing_file_fails_before_network_access(self):
        result = self.run_deployment("deployCloudflare")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("secrets.example.yml", result.stderr)
        self.assertIn("missing or unreadable", result.stderr)
        self.assertFalse(self.marker.exists())

    def test_enabled_workflows_report_missing_required_values(self):
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        for flag, secrets, missing in (
            ("deployCloudflare", api, "public_domain_provider_tunnel_installer_token"),
            ("configureTrueNasStorage", "", "nas_app_manager_api_key"),
            ("deployNginxProxy", api, "grafana_edit_token"),
            ("deployCharterNextCloud", api, "nas_app_manager_api_key"),
            ("deployHassVM", 'proxmox_api_token_id: "example-id"\n', "proxmox_api_token_secret"),
            ("deployHassVM", 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "  "\n', "proxmox_api_token_secret"),
            ("configureTrueNasStorage", "[invalid yaml", "nas_app_manager_api_key"),
        ):
            with self.subTest(flag=flag):
                result = self.run_deployment(flag, secrets)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(missing, result.stdout + result.stderr)
                self.assertIn("secrets.example.yml", result.stdout + result.stderr)
                self.assertFalse(self.marker.exists())

    def test_valid_secrets_reach_the_next_step_without_being_logged(self):
        secrets = (
            'proxmox_api_token_id: "example-id"\n'
            'proxmox_api_token_secret: "example-secret"\n'
            'public_domain_provider_tunnel_installer_token: "example-tunnel-token"\n'
        )
        result = self.run_deployment("deployCloudflare", secrets)
        self.assertTrue(self.marker.exists(), result.stdout + result.stderr)
        self.assertNotIn("example-secret", result.stdout + result.stderr)
        self.assertNotIn("example-tunnel-token", result.stdout + result.stderr)

    def test_charter_nextcloud_accepts_its_required_secrets(self):
        secrets = (
            'proxmox_api_token_id: "example-id"\n'
            'proxmox_api_token_secret: "example-secret"\n'
            'nas_app_manager_api_key: "example-nas-key"\n'
        )
        result = self.run_deployment("deployCharterNextCloud", secrets)
        self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    def test_ssh_only_workflow_does_not_require_api_secrets(self):
        result = self.run_deployment("updateContainers")
        self.assertTrue(self.marker.exists(), result.stdout + result.stderr)
        self.assertNotIn("Required secrets file", result.stderr)

    def install_firewall_probe(self, assertion):
        inventory = self.proxmox / "ansible" / "inventories"
        inventory.mkdir()
        (inventory / "pve1-inventory.ini").write_text(
            "[local]\nlocalhost ansible_connection=local\n"
        )
        (self.variables / "source-code-variables.yml").write_text("{}\n")
        playbook = self.proxmox / "ansible" / "playbooks" / "proxmox" / "deploy-firewall.yml"
        playbook.write_text(
            "- hosts: localhost\n"
            "  gather_facts: false\n"
            "  tasks:\n"
            "    - name: Confirming secrets are forwarded\n"
            "      ansible.builtin.assert:\n"
            f"        that: {assertion}\n"
        )

    def test_existing_ansible_invocations_receive_the_secrets_file(self):
        self.install_firewall_probe("proxmox_api_token_secret == 'example-secret'")
        result = self.run_deployment(
            "deployFirewalls: yes\nconfigureTrueNasStorage",
            'proxmox_api_token_secret: "example-secret"\n'
            'nas_app_manager_api_key: "example-nas-key"\n',
            curl_exit=0,
        )
        self.assertIn("All assertions passed", result.stdout + result.stderr)
        self.assertNotIn("example-secret", result.stdout + result.stderr)

    def test_ssh_only_workflow_ignores_invalid_unused_secrets(self):
        self.install_firewall_probe("proxmox_api_token_secret is not defined")
        result = self.run_deployment("deployFirewalls", "[invalid yaml", curl_exit=0)
        self.assertIn("All assertions passed", result.stdout + result.stderr)

    def test_first_run_tokens_can_be_created_after_service_starts(self):
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        for flag in ("deployFireFlyContainer", "enableProxmoxHardwareMonitoring"):
            with self.subTest(flag=flag):
                result = self.run_deployment(flag, api)
                self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    def test_service_tasks_report_missing_tokens(self):
        cases = (
            ("firefly", "localhost", "Validating Firefly API token", "firefly_user_token"),
            ("monitor", "monitor", "Validating Grafana API token", "grafana_edit_token"),
            ("cloudflare", "cloudflare", "Validating Cloudflare tunnel token",
             "public_domain_provider_tunnel_installer_token"),
        )
        for service, host, task, variable in cases:
            with self.subTest(service=service):
                result = subprocess.run(
                    [
                        "ansible-playbook", "-i", f"{host},", "-c", "local",
                        "-e", "container_id=1", "-e", f"container_name={host}",
                        "--start-at-task", task,
                        str(ROOT / "proxmox" / "ansible" / "playbooks" /
                            "containers" / f"{service}-setup.yml"),
                    ],
                    capture_output=True,
                    text=True,
                    timeout=60,
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(variable, result.stdout + result.stderr)
                self.assertIn("secrets.yml", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
