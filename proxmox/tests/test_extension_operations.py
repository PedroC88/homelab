import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
PLAYBOOKS = ROOT / "proxmox/ansible/playbooks/proxmox"
HAS_EXTENSION = (PLAYBOOKS / "deploy-firewall-extension-pre.yml").is_file()


class ExtensionOperationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="homelab-extension-test-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.proxmox = self.root / "proxmox"
        self.playbooks = self.proxmox / "ansible/playbooks/proxmox"
        self.variables = self.proxmox / "ansible/variables"
        self.bin = self.root / "bin"
        self.log = self.root / "commands.log"
        self.bin.mkdir()
        self.playbooks.parent.mkdir(parents=True)
        self.variables.parent.mkdir(parents=True, exist_ok=True)

        (self.bin / "pvesh").write_text(
            "#!/bin/bash\n"
            "printf '%s\\n' \"$*\" >> \"$TEST_LOG\"\n"
            "if [[ $* == *'/config --output-format json'* ]]; then\n"
            "  echo '{\"net0\":\"virtio=AA,bridge=vmbr0,firewall=1\"}'\n"
            "elif [[ $* == *'/firewall/rules --output-format json'* ]]; then\n"
            "  echo '[]'\n"
            "fi\n"
        )
        (self.bin / "pct").write_text(
            "#!/bin/bash\n"
            "printf 'pct %s\\n' \"$*\" >> \"$TEST_LOG\"\n"
            "if [[ $1 == status ]]; then echo 'status: running'; fi\n"
        )
        for path in self.bin.iterdir():
            path.chmod(0o755)

    def copy_fixture(self, extension):
        def ignore(_directory, names):
            ignored = {"secrets.yml", "secrets-extension.yml"}
            if not extension:
                ignored.update(name for name in names if "-extension" in name)
            return ignored.intersection(names)

        shutil.copytree(PLAYBOOKS, self.playbooks, ignore=ignore)
        shutil.copytree(ROOT / "proxmox/ansible/variables", self.variables, ignore=ignore)
        templates = self.playbooks.parent / "containers/templates"
        templates.mkdir(parents=True)
        shutil.copy2(
            ROOT / "proxmox/ansible/playbooks/containers/templates/corredores-git-credentials.j2",
            templates,
        )

    def run_playbook(self, name, variables):
        env = {
            **os.environ,
            "PATH": f"{self.bin}{os.pathsep}{os.environ['PATH']}",
            "TEST_LOG": str(self.log),
            "ANSIBLE_NOCOLOR": "1",
        }
        return subprocess.run(
            ["ansible-playbook", "-i", "pve1,", "-c", "local",
             "-e", json.dumps({"ansible_shell_executable": "/bin/bash", **variables}),
             str(self.playbooks / name)],
            cwd=self.proxmox, env=env, capture_output=True, text=True, timeout=180,
        )

    def test_base_only_firewall_and_updates_run_without_extensions(self):
        self.copy_fixture(extension=False)
        result = self.run_playbook("deploy-firewall.yml", {
            "deploy_nas_firewall": True, "deploy_proxies_firewall": True,
            "proxmox_network_subnet": "192.0.2",
            "firewall_ipset_control_devices": "ipset_control_devices",
        })
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        log = self.log.read_text()
        self.assertIn("--dport 11401,11700", log)
        self.assertNotIn("15102", log)
        self.assertNotIn("15001", log)

        self.log.unlink()
        result = self.run_playbook("update-services.yml", {"update_pbs": True})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("pct status 101", self.log.read_text())

    @unittest.skipUnless(HAS_EXTENSION, "Extension files are not present")
    def test_extension_firewalls_and_update_run_alongside_base(self):
        self.copy_fixture(extension=True)
        settings = self.variables / "deploy-firewall-extension.yml"
        settings.write_text(settings.read_text().replace(": false", ": true"))
        result = self.run_playbook("deploy-firewall.yml", {
            "deploy_nas_firewall": True, "deploy_proxies_firewall": True,
            "proxmox_network_subnet": "192.0.2",
            "firewall_ipset_control_devices": "ipset_control_devices",
        })
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        log = self.log.read_text()
        self.assertIn("--dport 11401,11700,15001,15050,15100", log)
        self.assertIn("--source +ipset_charter_nextcloud --proto tcp --dport 15102", log)
        self.assertIn("--dport 443,15101,15102", log)
        self.assertIn("/lxc/150/firewall/rules --type in --action ACCEPT --enable 1 --source +ipset_services_proxy --proto tcp --dport 15001,15050", log)
        self.assertIn("/lxc/151/firewall/rules --type in --action ACCEPT --enable 1 --source +ipset_services_proxy --proto tcp --dport 15100", log)

        self.log.unlink()
        settings = self.variables / "update-services-extension.yml"
        settings.write_text(settings.read_text().replace(": false", ": true"))
        result = self.run_playbook("update-services.yml", {
            "update_pbs": True, "corredores_charter_git_token": "fixture-token",
        })
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("fixture-token", result.stdout + result.stderr)
        log = self.log.read_text()
        self.assertIn("pct status 101", log)
        self.assertIn("pct status 150", log)
        self.assertIn("pct status 151", log)
        self.assertIn("pct reboot 150", log)
        self.assertIn("pct reboot 151", log)

    @unittest.skipUnless(HAS_EXTENSION, "Extension files are not present")
    def test_extension_tasks_are_disabled_without_settings_files(self):
        self.copy_fixture(extension=True)
        (self.variables / "update-services-extension.yml").unlink()
        (self.variables / "deploy-firewall-extension.yml").unlink()
        for playbook in ("update-services.yml", "deploy-firewall.yml"):
            with self.subTest(playbook=playbook):
                result = self.run_playbook(playbook, {})
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.log.exists())

    @unittest.skipUnless(HAS_EXTENSION, "Extension files are not present")
    def test_missing_update_secret_fails_before_base_updates(self):
        self.copy_fixture(extension=True)
        result = self.run_playbook("update-services.yml", {
            "update_pbs": True, "update_chartin_sites": True,
        })
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("corredores_charter_git_token", result.stdout + result.stderr)
        self.assertFalse(self.log.exists())


if __name__ == "__main__":
    unittest.main()
