import os
from pathlib import Path
import errno
import pty
import select
import shlex
import shutil
import subprocess
import tempfile
import time
import unittest

import yaml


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
        settings = "skipSilently: yes\n"
        if flag:
            flags = [flag] if isinstance(flag, str) else flag
            settings += "".join(f"{item}: yes\n" for item in flags)
        (self.proxmox / "configure-proxmox.yml").write_text(settings)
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
            ("deployNginxProxy", api, "grafana_edit_token"),
            ("deployCharterNextCloud", api, "nas_app_manager_api_key"),
            ("deployHassVM", 'proxmox_api_token_id: "example-id"\n', "proxmox_api_token_secret"),
            ("deployHassVM", 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "  "\n', "proxmox_api_token_secret"),
            ("configureTrueNasStorage", "[invalid yaml", "proxmox_api_token_id"),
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

    def test_api_credentials_are_required_without_a_deployment(self):
        for flag, secrets, missing in (
            (None, 'proxmox_api_token_secret: "example-secret"\n', "proxmox_api_token_id"),
            ("updateContainers", 'proxmox_api_token_id: "example-id"\n', "proxmox_api_token_secret"),
        ):
            with self.subTest(flag=flag):
                result = self.run_deployment(flag, secrets)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(missing, result.stdout + result.stderr)
                self.assertFalse(self.marker.exists())

    def test_ssh_only_workflow_accepts_api_secrets(self):
        secrets = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        result = self.run_deployment("updateContainers", secrets)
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
            "deployFirewalls",
            'proxmox_api_token_id: "example-id"\n'
            'proxmox_api_token_secret: "example-secret"\n',
            curl_exit=0,
        )
        self.assertIn("All assertions passed", result.stdout + result.stderr)
        self.assertNotIn("example-secret", result.stdout + result.stderr)

    def test_ssh_only_workflow_rejects_invalid_secrets(self):
        result = self.run_deployment("deployFirewalls", "[invalid yaml", curl_exit=0)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("proxmox_api_token_id", result.stdout + result.stderr)
        self.assertIn("secrets.example.yml", result.stdout + result.stderr)
        self.assertFalse(self.marker.exists())

    def test_first_run_tokens_can_be_created_after_service_starts(self):
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        for flag in ("deployFireFlyContainer", "enableProxmoxHardwareMonitoring", "configureTrueNasStorage"):
            with self.subTest(flag=flag):
                result = self.run_deployment(flag, api)
                self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    def test_combined_deployments_defer_new_service_credentials(self):
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        for flags in (
            ["deployTrueNasVM", "configureTrueNasStorage", "deployCharterNextCloud"],
            ["enableProxmoxHardwareMonitoring", "deployNginxProxy"],
        ):
            with self.subTest(flags=flags):
                result = self.run_deployment(flags, api)
                self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    def test_service_tasks_report_missing_tokens(self):
        cases = (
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


class FireflyTokenTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        source = ROOT / "proxmox" / "ansible" / "playbooks" / "containers" / "firefly-setup.yml"
        plays = yaml.safe_load(source.read_text())
        names = {
            "Obtaining the Firefly API token",
            "Setting Firefly API token",
        }
        tasks = [task for task in plays[0]["tasks"] if task.get("name") in names]
        self.assertEqual(len(tasks), len(names))
        tasks[0]["ansible.builtin.include_tasks"] = str(
            ROOT / "proxmox/ansible/playbooks/tasks/obtain-local-secret.yml"
        )
        tasks.append({
            "name": "Checking selected token",
            "ansible.builtin.assert": {"that": "user_token_input.user_input == 'example-firefly-token'"},
            "no_log": True,
        })
        self.secrets = root / "secrets.yml"
        self.secrets.write_text('proxmox_api_token_id: "example-id"\nfirefly_user_token: ""\n')
        self.secrets.chmod(0o600)
        self.playbook = root / "token-test.yml"
        self.playbook.write_text(yaml.safe_dump([{
            "hosts": "localhost", "connection": "local", "gather_facts": False,
            "vars": {
                "firefly_url": "https://example.invalid:11700",
                "local_secrets_file": str(self.secrets),
            },
            "tasks": tasks,
        }]))

    def run_token_playbook(self, configured=None, reply=None, use_saved=False):
        command = ["ansible-playbook", "-i", "localhost,", str(self.playbook)]
        if configured is not None:
            self.secrets.write_text(yaml.safe_dump({"firefly_user_token": configured}))
        if configured is not None or use_saved:
            command.extend(["-e", f"@{self.secrets}"])
        if reply is None:
            result = subprocess.run(command, input="", capture_output=True, text=True, timeout=60)
            return result.returncode, result.stdout + result.stderr

        master, slave = pty.openpty()
        process = subprocess.Popen(
            ["script", "-q", "-e", "-c", shlex.join(command), "/dev/null"],
            stdin=slave, stdout=slave, stderr=slave,
        )
        os.close(slave)
        output = bytearray()
        replies = [reply] if isinstance(reply, str) else reply
        sent = 0
        deadline = time.monotonic() + 60
        try:
            while time.monotonic() < deadline:
                ready, _, _ = select.select([master], [], [], 0.2)
                if ready:
                    try:
                        chunk = os.read(master, 8192)
                    except OSError as exc:
                        if exc.errno != errno.EIO:
                            raise
                        break
                    if not chunk:
                        break
                    output.extend(chunk)
                    if sent < len(replies) and output.count(b"input is hidden") > sent:
                        os.write(master, (replies[sent] + "\n").encode())
                        sent += 1
                elif process.poll() is not None:
                    break
            else:
                self.fail("Firefly token prompt timed out")
            return process.wait(timeout=5), output.decode(errors="replace")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)

    def test_existing_token_is_used_without_prompting(self):
        code, output = self.run_token_playbook(configured="example-firefly-token")
        self.assertEqual(code, 0, output)
        self.assertNotIn("input is hidden", output)
        self.assertNotIn("example-firefly-token", output)

    def test_new_install_prompts_without_echoing_token(self):
        code, output = self.run_token_playbook(reply="example-firefly-token")
        self.assertEqual(code, 0, output)
        self.assertIn("input is hidden", output)
        self.assertIn("https://example.invalid:11700", output)
        self.assertNotIn("example-firefly-token", output)
        self.assertEqual(yaml.safe_load(self.secrets.read_text()), {
            "proxmox_api_token_id": "example-id",
            "firefly_user_token": "example-firefly-token",
        })
        self.assertEqual(self.secrets.stat().st_mode & 0o777, 0o600)
        code, output = self.run_token_playbook(use_saved=True)
        self.assertEqual(code, 0, output)
        self.assertNotIn("input is hidden", output)
        self.assertNotIn("example-firefly-token", output)

    def test_missing_secrets_file_fails_without_creating_one(self):
        self.secrets.unlink()
        code, output = self.run_token_playbook(reply="example-firefly-token")
        self.assertNotEqual(code, 0)
        self.assertIn("Cannot save firefly_user_token", output)
        self.assertIn("secrets.example.yml", output)
        self.assertFalse(self.secrets.exists())
        self.assertNotIn("example-firefly-token", output)

    def test_empty_token_fails_with_instructions(self):
        code, output = self.run_token_playbook(reply="")
        self.assertNotEqual(code, 0)
        self.assertIn("firefly_user_token is required", output)
        self.assertIn("secrets.yml", output)

    def test_unattended_missing_token_fails(self):
        code, output = self.run_token_playbook()
        self.assertNotEqual(code, 0)
        self.assertIn("firefly_user_token is required", output)

    def test_multiple_ai_keys_are_persisted_and_reused(self):
        source = ROOT / "proxmox/ansible/playbooks/containers/firefly_integrator-setup.yml"
        tasks = yaml.safe_load(source.read_text())[0]["tasks"]
        names = {
            "Validating configured AI model API keys",
            "Initializing the AI model to API key map",
            "Obtaining API keys for the AI models",
        }
        selected = [task for task in tasks if task.get("name") in names]
        self.assertEqual(len(selected), len(names))
        selected[-1]["ansible.builtin.include_tasks"] = str(
            ROOT / "proxmox/ansible/playbooks/tasks/obtain-ai-model-key.yml"
        )
        selected.append({
            "name": "Checking selected model keys",
            "ansible.builtin.assert": {
                "that": [
                    "ai_model_api_keys['old/model'] == 'old-key'",
                    "ai_model_api_keys['first/model'] == 'first-key'",
                    "ai_model_api_keys['second/model'] == 'second-key'",
                ],
            },
            "no_log": True,
        })
        self.secrets.write_text(
            'proxmox_api_token_id: "example-id"\n'
            'firefly_integrator_ai_keys:\n  old/model: "old-key"\n'
        )
        self.playbook.write_text(yaml.safe_dump([{
            "hosts": "localhost", "connection": "local", "gather_facts": False,
            "vars": {
                "local_secrets_file": str(self.secrets),
                "himalaya_email_accounts": [
                    {"ai_model": "old/model"},
                    {"ai_model": "first/model"},
                    {"ai_model": "second/model"},
                    {"ai_model": "first/model"},
                ],
            },
            "tasks": selected,
        }]))
        code, output = self.run_token_playbook(
            reply=["first-key", "second-key"], use_saved=True
        )
        self.assertEqual(code, 0, output)
        self.assertNotIn("first-key", output)
        self.assertNotIn("second-key", output)
        self.assertEqual(yaml.safe_load(self.secrets.read_text()), {
            "proxmox_api_token_id": "example-id",
            "firefly_integrator_ai_keys": {
                "old/model": "old-key",
                "first/model": "first-key",
                "second/model": "second-key",
            },
        })
        self.assertEqual(self.secrets.stat().st_mode & 0o777, 0o600)
        code, output = self.run_token_playbook(use_saved=True)
        self.assertEqual(code, 0, output)
        self.assertNotIn("input is hidden", output)

    def test_truenas_prompt_value_is_available_to_next_host(self):
        source = ROOT / "proxmox/ansible/playbooks/vms/trueNAS-setup.yml"
        plays = yaml.safe_load(source.read_text())
        task = next(
            task for task in plays[0]["tasks"]
            if task.get("name") == "Obtaining the TrueNAS API key"
        )
        task["ansible.builtin.include_tasks"] = str(
            ROOT / "proxmox/ansible/playbooks/tasks/obtain-local-secret.yml"
        )
        self.secrets.write_text('nas_app_manager_api_key: ""\n')
        self.playbook.write_text(yaml.safe_dump([
            {
                "hosts": "localhost", "connection": "local", "gather_facts": False,
                "vars": {"local_secrets_file": str(self.secrets)},
                "tasks": [
                    task,
                    {"name": "Adding a simulated NAS", "ansible.builtin.add_host": {
                        "name": "simulated-nas", "ansible_connection": "local",
                    }},
                ],
            },
            {
                "hosts": "simulated-nas", "gather_facts": False,
                "vars": plays[2]["vars"],
                "tasks": [{
                    "name": "Checking the NAS runtime key",
                    "ansible.builtin.assert": {"that": "truenas_runtime_api_key == 'example-nas-key'"},
                    "no_log": True,
                }],
            },
        ]))
        code, output = self.run_token_playbook(reply="example-nas-key", use_saved=True)
        self.assertEqual(code, 0, output)
        self.assertNotIn("example-nas-key", output)
        self.assertEqual(yaml.safe_load(self.secrets.read_text())["nas_app_manager_api_key"], "example-nas-key")

    def test_monitor_gets_token_after_grafana_is_ready(self):
        source = ROOT / "proxmox/ansible/playbooks/containers/monitor-setup.yml"
        names = [task.get("name") for task in yaml.safe_load(source.read_text())[1]["tasks"]]
        self.assertLess(names.index("Installing Grafana"), names.index("Creating Grafana provisioning directories"))
        self.assertLess(names.index("Waiting for Grafana to be ready"), names.index("Obtaining the Grafana API token"))
        self.assertLess(names.index("Obtaining the Grafana API token"), names.index("Configuring Loki datasource for Grafana"))
        nginx = ROOT / "proxmox/ansible/playbooks/containers/nginx-setup.yml"
        nginx_tasks = yaml.safe_load(nginx.read_text())[-2]["tasks"]
        datasource = next(task for task in nginx_tasks if task.get("name") == "Retrieving the Loki Datasource UID from Grafana")
        self.assertTrue(datasource["ansible.builtin.uri"]["url"].endswith("{{ grafana_loki_datasource }}"))


if __name__ == "__main__":
    unittest.main()
