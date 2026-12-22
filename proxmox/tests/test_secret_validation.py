import os
from pathlib import Path
import errno
import base64
import http.server
import pty
import select
import shlex
import shutil
import subprocess
import tempfile
import threading
import time
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[2]
EXTENSION_SETTINGS = ROOT / "proxmox" / "configure-proxmox-extension.yml"
CHARTIN_SETUP = ROOT / "proxmox/ansible/playbooks/containers/chartin_sites-setup.yml"
CHARTIN_VARIABLES = ROOT / "proxmox/ansible/variables/containers/chartin_sites-variables.yml"
CHARTIN_UPDATE = ROOT / "proxmox/ansible/playbooks/proxmox/updates-extension/150_chartin_sites.yml"
EXTENSION_UPDATE_PREFLIGHT = ROOT / "proxmox/ansible/playbooks/proxmox/update-services-extension-preflight.yml"
EXTENSION_DEPLOYMENTS = {}
if EXTENSION_SETTINGS.is_file():
    extension_config = yaml.safe_load(EXTENSION_SETTINGS.read_text()) or {}
    EXTENSION_DEPLOYMENTS = {
        entry["name"]: entry for entry in extension_config.get("deployments", [])
    }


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
            "proxmox/load-deployments.py",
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

    def run_deployment(self, flag, secrets=None, curl_exit=1, extension=None, extension_secrets=None):
        settings = "skipSilently: yes\n"
        if flag:
            flags = [flag] if isinstance(flag, str) else flag
            deployment_flags = {
                "deployCloudflare": ("cloudflare", "lxc"),
                "deployChartinSites": ("chartin_sites", "lxc"),
                "deployNginxProxy": ("nginx", "lxc"),
                "deployCharterNextCloud": ("charter_nextcloud", "lxc"),
                "deployPaperlessNgx": ("paperless_ngx", "lxc"),
                "deployHassVM": ("hass", "vm"),
                "deployFireFlyContainer": ("firefly", "lxc"),
                "enableProxmoxHardwareMonitoring": ("monitor", "lxc"),
                "deployTrueNasVM": ("trueNAS", "vm"),
            }
            settings += "".join(f"{item}: yes\n" for item in flags if item not in deployment_flags)
            config = yaml.safe_load((ROOT / "proxmox" / "configure-proxmox.yml").read_text())
            deployments = {entry["name"]: entry for entry in config["deployments"]}
            deployments.update(EXTENSION_DEPLOYMENTS)
            entries = []
            for item in flags:
                if item in deployment_flags:
                    name, _ = deployment_flags[item]
                    entry = dict(deployments[name])
                    entry["enabled"] = True
                    entries.append(entry)
            if entries:
                settings += yaml.safe_dump({"deployments": entries}, sort_keys=False)
        (self.proxmox / "configure-proxmox.yml").write_text(settings)
        extension_file = self.proxmox / "configure-proxmox-extension.yml"
        if extension is None:
            extension_file.unlink(missing_ok=True)
        else:
            extension_file.write_text(extension)
        secret_file = self.variables / "secrets.yml"
        if secrets is None:
            secret_file.unlink(missing_ok=True)
        else:
            secret_file.write_text(secrets)
        extension_secret_file = self.variables / "secrets-extension.yml"
        if extension_secrets is None:
            extension_secret_file.unlink(missing_ok=True)
        else:
            extension_secret_file.write_text(extension_secrets)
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
            ("deployChartinSites", api, "corredores_charter_git_token"),
            ("deployChartinSites", api + 'corredores_charter_git_token: "  "\n',
             "corredores_charter_git_token"),
            ("deployNginxProxy", api, "grafana_edit_token"),
            ("deployCharterNextCloud", api, "nas_app_manager_api_key"),
            ("deployPaperlessNgx", api, "nas_app_manager_api_key"),
            ("deployHassVM", 'proxmox_api_token_id: "example-id"\n', "proxmox_api_token_secret"),
            ("deployHassVM", 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "  "\n', "proxmox_api_token_secret"),
            ("deployTrueNasVM", "[invalid yaml", "proxmox_api_token_id"),
        ):
            with self.subTest(flag=flag):
                extension_services = {
                    "deployChartinSites": "chartin_sites",
                    "deployCharterNextCloud": "charter_nextcloud",
                }
                if flag in extension_services and extension_services[flag] not in EXTENSION_DEPLOYMENTS:
                    self.skipTest("Service is provided by the private extension")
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

    @unittest.skipUnless("charter_nextcloud" in EXTENSION_DEPLOYMENTS, "Service is provided by the private extension")
    def test_charter_nextcloud_accepts_its_required_secrets(self):
        secrets = (
            'proxmox_api_token_id: "example-id"\n'
            'proxmox_api_token_secret: "example-secret"\n'
            'nas_app_manager_api_key: "example-nas-key"\n'
        )
        result = self.run_deployment("deployCharterNextCloud", secrets)
        self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    @unittest.skipUnless("chartin_sites" in EXTENSION_DEPLOYMENTS, "Service is provided by the private extension")
    def test_chartin_sites_accepts_its_required_token_without_logging_it(self):
        result = self.run_deployment(
            "deployChartinSites",
            'proxmox_api_token_id: "example-id"\n'
            'proxmox_api_token_secret: "example-secret"\n'
            'corredores_charter_git_token: "example-git-token"\n',
        )
        self.assertTrue(self.marker.exists(), result.stdout + result.stderr)
        self.assertNotIn("example-git-token", result.stdout + result.stderr)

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

    def test_extension_secret_is_validated_before_network_access(self):
        extension = (
            "deployments:\n"
            "  - {name: custom, type: lxc, enabled: yes, required_secrets: [custom_secret]}\n"
        )
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        result = self.run_deployment(None, api, extension=extension)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("custom_secret", result.stdout + result.stderr)
        self.assertFalse(self.marker.exists())

        result = self.run_deployment(
            None, api + 'custom_secret: "example-custom"\n', extension=extension
        )
        self.assertTrue(self.marker.exists(), result.stdout + result.stderr)
        self.assertNotIn("example-custom", result.stdout + result.stderr)

    def test_extension_secrets_are_validated_and_forwarded(self):
        extension = "deployments:\n  - {name: custom, type: lxc, enabled: yes, required_secrets: [custom_secret]}\n"
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        self.install_firewall_probe("custom_secret == 'extension-value'")
        result = self.run_deployment(
            "deployFirewalls", api + 'custom_secret: "base-value"\n', curl_exit=0,
            extension=extension, extension_secrets='custom_secret: "extension-value"\n',
        )
        self.assertIn("All assertions passed", result.stdout + result.stderr)
        self.assertNotIn("extension-value", result.stdout + result.stderr)
        self.assertNotIn("base-value", result.stdout + result.stderr)

        result = self.run_deployment(
            None, api + 'custom_secret: "base-value"\n', extension=extension,
            extension_secrets='custom_secret: ""\n',
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("custom_secret", result.stdout + result.stderr)
        self.assertFalse(self.marker.exists())

    def test_invalid_extension_secrets_fail_before_network_access(self):
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        for contents in ("[invalid yaml", "- not-a-mapping\n"):
            with self.subTest(contents=contents):
                result = self.run_deployment(None, api, extension_secrets=contents)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("secrets-extension.yml", result.stdout + result.stderr)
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
        for flag in ("deployFireFlyContainer", "enableProxmoxHardwareMonitoring", "deployTrueNasVM"):
            with self.subTest(flag=flag):
                result = self.run_deployment(flag, api)
                self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    def test_combined_deployments_defer_new_service_credentials(self):
        api = 'proxmox_api_token_id: "example-id"\nproxmox_api_token_secret: "example-secret"\n'
        for flags in (
            ["deployTrueNasVM", "deployCharterNextCloud"],
            ["deployTrueNasVM", "deployPaperlessNgx"],
            ["enableProxmoxHardwareMonitoring", "deployNginxProxy"],
        ):
            with self.subTest(flags=flags):
                if "deployCharterNextCloud" in flags and "charter_nextcloud" not in EXTENSION_DEPLOYMENTS:
                    self.skipTest("Service is provided by the private extension")
                result = self.run_deployment(flags, api)
                self.assertTrue(self.marker.exists(), result.stdout + result.stderr)

    def test_service_tasks_report_missing_tokens(self):
        cases = (
            ("cloudflare", "cloudflare", "Validating Cloudflare tunnel token",
             "public_domain_provider_tunnel_installer_token"),
            ("chartin_sites", "chartin_sites", "Validating the Corredores Charter GitHub token",
             "corredores_charter_git_token"),
        )
        for service, host, task, variable in cases:
            with self.subTest(service=service):
                if service == "chartin_sites" and not CHARTIN_SETUP.is_file():
                    self.skipTest("Service is provided by the private extension")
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
                self.assertIn("secrets", result.stdout + result.stderr)

    @unittest.skipUnless(EXTENSION_UPDATE_PREFLIGHT.is_file(), "Update is provided by the private extension")
    def test_website_update_requires_token_before_other_updates(self):
        result = subprocess.run(
            ["ansible-playbook", "-i", "pve1,", "-c", "local",
             "-e", '{"update_chartin_sites": true}',
             str(ROOT / "proxmox/ansible/playbooks/proxmox/update-services.yml")],
            capture_output=True, text=True, timeout=60,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("corredores_charter_git_token", result.stdout + result.stderr)
        self.assertNotIn("Updating Proxmox hosts", result.stdout)


@unittest.skipUnless(CHARTIN_SETUP.is_file() and CHARTIN_VARIABLES.is_file()
                     and CHARTIN_UPDATE.is_file() and EXTENSION_UPDATE_PREFLIGHT.is_file(),
                     "Service is provided by the private extension")
class ChartinGitCredentialTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.token = "example/git:@+%token"
        self.credentials = self.root / "git-credentials"
        self.playbook = self.root / "test.yml"
        self.secret_file = self.root / "secrets.yml"
        self.secret_file.write_text(yaml.safe_dump({"corredores_charter_git_token": self.token}))
        self.template = ROOT / "proxmox/ansible/playbooks/containers/templates/corredores-git-credentials.j2"

    def run_playbook(self, tasks, extra_vars=None, env=None):
        self.playbook.write_text(yaml.safe_dump([{
            "hosts": "localhost", "connection": "local", "gather_facts": False,
            "vars": extra_vars or {}, "tasks": tasks,
        }]))
        return subprocess.run(
            ["ansible-playbook", "-i", "localhost,", str(self.playbook), "-e", f"@{self.secret_file}"],
            capture_output=True, text=True, timeout=60, env=env,
        )

    def test_disabled_website_updates_do_not_require_token(self):
        tasks = yaml.safe_load(EXTENSION_UPDATE_PREFLIGHT.read_text())
        task = next(item for item in tasks if item.get("name") == "Validating the Corredores Charter GitHub token for updates")
        self.secret_file.write_text("{}\n")
        result = self.run_playbook([task], {"update_chartin_sites": False})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_git_credential_template_authenticates_without_storing_a_remote_token(self):
        source = ROOT / "proxmox/ansible/playbooks/containers/chartin_sites-setup.yml"
        tasks = yaml.safe_load(source.read_text())[0]["tasks"]
        block = next(item for item in tasks if item.get("name") == "Saving the Corredores Charter GitHub credential")
        task = block["block"][0]
        task["ansible.builtin.template"]["src"] = str(self.template)
        task["ansible.builtin.template"]["dest"] = str(self.credentials)
        task["ansible.builtin.template"].pop("owner")
        task["ansible.builtin.template"].pop("group")
        result = self.run_playbook([task])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn(self.token, result.stdout + result.stderr)
        self.assertEqual(self.credentials.stat().st_mode & 0o777, 0o600)
        credential = subprocess.run(
            ["git", "-c", "credential.helper=", "-c", f"credential.helper=store --file={self.credentials}",
             "credential", "fill"],
            input="protocol=https\nhost=github.com\n\n", capture_output=True, text=True, timeout=10,
            env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
        )
        self.assertEqual(credential.returncode, 0, credential.stderr)
        self.assertIn(f"password={self.token}\n", credential.stdout)
        config = yaml.safe_load(
            (ROOT / "proxmox/ansible/variables/containers/chartin_sites-variables.yml").read_text()
        )
        self.assertNotIn("@", config["corredores_charter_git_repository"])

    def test_update_refreshes_credential_and_removes_old_remote_secret(self):
        source = CHARTIN_UPDATE
        names = {
            "Loading the Chartin Sites configuration",
            "Preparing the Corredores Charter GitHub credential",
            "Checking the Corredores Charter repository",
            "Updating the Corredores Charter website",
        }
        tasks = [task for task in yaml.safe_load(source.read_text()) if task.get("name") in names]
        self.assertEqual(len(tasks), len(names))
        tasks[0]["ansible.builtin.include_vars"]["file"] = str(
            ROOT / "proxmox/ansible/variables/containers/chartin_sites-variables.yml"
        )
        tasks[1]["block"][1]["ansible.builtin.template"]["src"] = str(self.template)
        binary = self.root / "bin"
        binary.mkdir()
        pct = binary / "pct"
        pct.write_text(
            "#!/bin/sh\n"
            "printf '%s\\n' \"$*\" >> \"$TEST_PCT_LOG\"\n"
            "if [ \"$1\" = push ]; then\n"
            "  if [ \"${TEST_FAIL_PUSH:-0}\" = 1 ]; then exit 1; fi\n"
            "  install -m 600 \"$3\" \"$TEST_CREDENTIAL_DEST\"\n"
            "fi\n"
            "case \"$*\" in *'remote get-url origin'*) "
            "printf '%s\\n' 'https://x-access-token:old-example-token@github.com/example/repo.git';; esac\n"
            "exit 0\n"
        )
        pct.chmod(0o755)
        log = self.root / "pct.log"
        env = {
            **os.environ,
            "PATH": str(binary) + os.pathsep + os.environ["PATH"],
            "TEST_PCT_LOG": str(log),
            "TEST_CREDENTIAL_DEST": str(self.credentials),
        }
        result = self.run_playbook(tasks, {"update_chartin_sites": True}, env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn(self.token, result.stdout + result.stderr)
        self.assertNotIn("old-example-token", result.stdout + result.stderr)
        calls = log.read_text()
        self.assertIn("remote set-url origin https://github.com/", calls)
        self.assertIn("credential.helper=store --file=/root/.config/homelab/corredores-git-credentials", calls)
        git_calls = [line for line in calls.splitlines() if " git " in line]
        self.assertEqual(len(git_calls), 3)
        for call in git_calls:
            self.assertIn("safe.directory=/etc/caddy/sites/corredores_charter", call)
        self.assertNotIn(self.token, calls)
        push = next(line for line in calls.splitlines() if line.startswith("push 150 "))
        self.assertFalse(Path(push.split()[2]).exists())
        self.assertEqual(self.credentials.stat().st_mode & 0o777, 0o600)
        env["TEST_FAIL_PUSH"] = "1"
        result = self.run_playbook(tasks, {"update_chartin_sites": True}, env)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Could not transfer", result.stdout + result.stderr)
        push = [line for line in log.read_text().splitlines() if line.startswith("push 150 ")][-1]
        self.assertFalse(Path(push.split()[2]).exists())

    def test_update_restores_directory_traversal_without_changing_git_metadata(self):
        source = CHARTIN_UPDATE
        task = next(item for item in yaml.safe_load(source.read_text())
                    if item.get("name") == "Restoring website directory traversal permissions")
        verify = next(item for item in yaml.safe_load(source.read_text())
                      if item.get("name") == "Verifying website directory traversal permissions")
        site = self.root / "site"
        assets = site / "assets"
        nested = assets / "images"
        metadata = site / ".git"
        nested.mkdir(parents=True)
        metadata.mkdir()
        asset = nested / "image.png"
        asset.write_text("image")
        nested.chmod(0o640)
        metadata.chmod(0o700)
        assets.chmod(0o644)
        task["ansible.builtin.command"]["argv"][5] = str(site)
        verify["ansible.builtin.command"]["argv"][5] = str(site)
        binary = self.root / "bin"
        binary.mkdir()
        pct = binary / "pct"
        pct.write_text('#!/bin/sh\nshift 3\nexec "$@"\n')
        pct.chmod(0o755)
        env = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"]}

        result = self.run_playbook([task], {"update_chartin_sites": False}, env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(assets.stat().st_mode & 0o777, 0o644)

        enabled = {"update_chartin_sites": True, "chartin_git_repository": {"rc": 0}}
        result = self.run_playbook([verify], enabled, env)
        self.assertNotEqual(result.returncode, 0)

        result = self.run_playbook([task, verify], enabled, env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(assets.stat().st_mode & 0o777, 0o755)
        self.assertEqual(nested.stat().st_mode & 0o777, 0o751)
        self.assertEqual(metadata.stat().st_mode & 0o777, 0o700)
        self.assertEqual(asset.stat().st_mode & 0o777, 0o644)

        result = self.run_playbook([task, verify], enabled, env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("changed=0", result.stdout)

    def test_clone_uses_credential_without_saving_it_in_origin(self):
        repository = self.root / "website.git"
        worktree = self.root / "source"
        subprocess.run(["git", "init", "--bare", str(repository)], capture_output=True, check=True)
        subprocess.run(["git", "init", str(worktree)], capture_output=True, check=True)
        (worktree / "index.html").write_text("test site\n")
        subprocess.run(["git", "-C", str(worktree), "add", "index.html"], capture_output=True, check=True)
        subprocess.run(
            ["git", "-C", str(worktree), "-c", "user.name=Test", "-c",
             "user.email=test@example.invalid", "commit", "-m", "test"],
            capture_output=True, check=True,
        )
        subprocess.run(
            ["git", "-C", str(worktree), "push", str(repository), "HEAD:refs/heads/main"],
            capture_output=True, check=True,
        )
        subprocess.run(["git", "--git-dir", str(repository), "symbolic-ref", "HEAD", "refs/heads/main"],
                       capture_output=True, check=True)
        subprocess.run(["git", "--git-dir", str(repository), "update-server-info"],
                       capture_output=True, check=True)
        expected = "Basic " + base64.b64encode(f"x-access-token:{self.token}".encode()).decode()
        directory = str(self.root)

        class GitHandler(http.server.SimpleHTTPRequestHandler):
            def __init__(self, *args, **kwargs):
                super().__init__(*args, directory=directory, **kwargs)

            def do_GET(self):
                if self.headers.get("Authorization") != expected:
                    self.send_response(401)
                    self.send_header("WWW-Authenticate", 'Basic realm="test"')
                    self.end_headers()
                    return
                super().do_GET()

            def log_message(self, format, *args):
                pass

        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), GitHandler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            host = f"127.0.0.1:{server.server_port}"
            template = self.root / "credentials.j2"
            template.write_text(self.template.read_text().replace("https://", "http://").replace("github.com", host))
            setup = yaml.safe_load(
                (ROOT / "proxmox/ansible/playbooks/containers/chartin_sites-setup.yml").read_text()
            )[0]["tasks"]
            credential_block = next(item for item in setup if item.get("name") == "Saving the Corredores Charter GitHub credential")
            credential_task = credential_block["block"][0]
            credential_task["ansible.builtin.template"].update(src=str(template), dest=str(self.credentials))
            credential_task["ansible.builtin.template"].pop("owner")
            credential_task["ansible.builtin.template"].pop("group")
            clone_block = next(item for item in setup if item.get("name") == "Deploying Corredores Charter website")
            clone = clone_block["block"][0]
            destination = self.root / "checkout"
            url = f"http://{host}/website.git"
            clone["ansible.builtin.git"].update(repo=url, dest=str(destination))
            clone["environment"]["GIT_CONFIG_VALUE_1"] = f"store --file={self.credentials}"
            result = self.run_playbook([credential_task, clone])
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertNotIn(self.token, result.stdout + result.stderr)
            self.assertEqual((destination / "index.html").read_text(), "test site\n")
            origin = subprocess.check_output(
                ["git", "-C", str(destination), "remote", "get-url", "origin"], text=True
            ).strip()
            self.assertEqual(origin, url)
        finally:
            server.shutdown()
            thread.join(timeout=10)
            server.server_close()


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
