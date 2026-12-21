#!/usr/bin/env python3
import re
import sys
from pathlib import Path

try:
    import yaml
except ImportError:
    sys.exit("PyYAML is required to read deployment settings; install it for python3.")


SPECIAL_TYPES = {
    "trueNAS": "vm",
    "truenas_storage": "task",
    "monitor": "lxc",
    "hass": "vm",
    "mount_points": "task",
    "plex": "lxc",
}


def load_deployments(path):
    with path.open(encoding="utf-8") as source:
        settings = yaml.safe_load(source)
    if settings is None:
        return []
    if not isinstance(settings, dict):
        raise ValueError(f"{path}: expected a YAML mapping")

    legacy = [
        key for key in settings
        if isinstance(key, str)
        and (
            (re.match(r"^deploy[A-Z]", key) and key != "deployFirewalls")
            or key in {
                "configureTrueNasStorage",
                "configureMountPoints",
                "enableProxmoxHardwareMonitoring",
            }
        )
    ]
    if legacy:
        raise ValueError(
            f"{path}: legacy deployment settings must be converted to deployments: "
            + ", ".join(legacy)
        )

    deployments = settings.get("deployments", [])
    if not isinstance(deployments, list):
        raise ValueError(f"{path}: deployments must be a list")
    names = set()
    for entry in deployments:
        if (
            not isinstance(entry, dict)
            or not {"name", "type", "enabled"} <= entry.keys()
            or set(entry) - {"name", "type", "enabled", "required_secrets"}
        ):
            raise ValueError(
                f"{path}: each deployment must contain name, type, and enabled; "
                "required_secrets is optional"
            )
        name, kind, enabled = entry["name"], entry["type"], entry["enabled"]
        if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", name):
            raise ValueError(f"{path}: invalid deployment name {name!r}")
        if name in names:
            raise ValueError(f"{path}: duplicate deployment name {name!r}")
        names.add(name)
        if kind not in ("vm", "lxc", "task"):
            raise ValueError(f"{path}: invalid type for deployment {name!r}")
        if name in SPECIAL_TYPES and kind != SPECIAL_TYPES[name]:
            raise ValueError(f"{path}: {name!r} must have type {SPECIAL_TYPES[name]!r}")
        if kind == "task" and name not in ("truenas_storage", "mount_points"):
            raise ValueError(f"{path}: unknown custom task {name!r}")
        if not isinstance(enabled, bool):
            raise ValueError(f"{path}: enabled for {name!r} must be yes or no")
        secrets = entry.get("required_secrets", [])
        if not isinstance(secrets, list):
            raise ValueError(f"{path}: required_secrets for {name!r} must be a list")
        for secret in secrets:
            if isinstance(secret, str):
                secret_name = secret
            elif isinstance(secret, dict) and set(secret) == {"name", "unless_enabled"}:
                secret_name = secret["name"]
                provider = secret["unless_enabled"]
                if not isinstance(provider, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", provider):
                    raise ValueError(f"{path}: invalid unless_enabled for {name!r}")
            else:
                raise ValueError(f"{path}: invalid secret requirement for {name!r}")
            if not isinstance(secret_name, str) or not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", secret_name):
                raise ValueError(f"{path}: invalid secret name for {name!r}")
    return deployments


def main():
    if len(sys.argv) not in (2, 3):
        raise ValueError("expected main settings and optional extension settings paths")
    deployments = load_deployments(Path(sys.argv[1]))
    if len(sys.argv) == 3:
        extension = load_deployments(Path(sys.argv[2]))
        extension_names = {entry["name"] for entry in extension}
        deployments = [
            entry for entry in deployments if entry["name"] not in extension_names
        ] + extension
    enabled_names = {entry["name"] for entry in deployments if entry["enabled"]}
    required_secrets = {}
    for entry in deployments:
        if not entry["enabled"]:
            continue
        for secret in entry.get("required_secrets", []):
            if isinstance(secret, str):
                required_secrets[secret] = None
            elif secret["unless_enabled"] not in enabled_names:
                required_secrets[secret["name"]] = None
    print("secrets" + "".join(f",{name}" for name in required_secrets))
    for entry in deployments:
        print(f'{entry["name"]}\t{entry["type"]}\t{str(entry["enabled"]).lower()}')


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, yaml.YAMLError) as exc:
        sys.exit(f"Invalid deployment configuration: {exc}")
