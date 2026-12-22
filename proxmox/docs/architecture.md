# Architecture

This document provides an architectural overview of the Homelab Proxmox infrastructure management system — how it's structured, how components relate, and how deployments work. Technical implementation details and step-by-step procedures are covered in the other docs.

---

## System Overview

The system is an Infrastructure-as-Code solution that automates the deployment and configuration of services on a single Proxmox VE node. A Linux workstation acts as the control machine, driving both Terraform (infrastructure provisioning) and Ansible (configuration management) through a central Bash orchestration layer.

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         Control Workstation                                 │
│                                                                             │
│  configure-proxmox.yml  ──▶  configure-proxmox.sh  ──▶  load-helper-       │
│  (deployment flags)           (orchestrator)              functions.sh      │
│                                     │                     (utilities)       │
│                          ┌──────────┴──────────┐                           │
│                          ▼                     ▼                           │
│                    Terraform              Ansible                          │
│               (provision infra)    (configure services)                    │
└──────────────────────────┬─────────────────────┬──────────────────────────┘
                           │  Proxmox API / SSH   │
                           ▼                     ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                           Proxmox VE Node (pve1)                            │
│                                                                             │
│  ┌───────────┐  ┌───────────┐  ┌───────────┐  ┌───────────┐               │
│  │ LXC       │  │ LXC       │  │  VM       │  │  VM       │   ...         │
│  │ Container │  │ Container │  │           │  │           │               │
│  └───────────┘  └───────────┘  └───────────┘  └───────────┘               │
│                                                                             │
│  Storage: local (templates) · thin pools (container root) · NAS mounts     │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## Toolchain

### Orchestration: Bash

`configure-proxmox.sh` is the single entry point for all deployments. It reads operation flags and an ordered `deployments` list from `configure-proxmox.yml`, plus the optional extension file. Each enabled entry invokes the appropriate VM or container deployment, or an existing custom workflow. Supporting utilities (SSL cert generation, SSH key generation, path validation, etc.) live in `load-helper-functions.sh`.

### Infrastructure Provisioning: Terraform

Terraform provisions the raw Proxmox resources using the `bpg/proxmox` provider. Three provisioning templates exist under `terraform/`:

| Path | Purpose |
|------|---------|
| `terraform/lxc/` | LXC unprivileged containers |
| `terraform/vms/` | Virtual machines (QEMU/KVM) |
| `terraform/oci/` | OCI-format containers |

Each deployed service has its own instance folder (e.g. `terraform/lxc/instances/pbs/`) containing the `.tfvars` file generated at deploy time.

### Configuration Management: Ansible

Ansible handles everything that happens inside a provisioned resource — OS hardening, user creation, service installation, and application configuration. Playbooks are split into three categories:

| Path | Purpose |
|------|---------|
| `ansible/playbooks/containers/` | Per-service container setup playbooks |
| `ansible/playbooks/vms/` | Per-service VM setup playbooks |
| `ansible/playbooks/proxmox/` | Host-level Proxmox configuration (storage, firewalls, hardware monitoring, permissions, mount points) |

---

## Deployment Flow

When a standard service entry has `enabled: yes` in `configure-proxmox.yml`, the orchestrator runs the following steps for that service:

```
1. Read service variables
   └── ansible/variables/containers/<service>-variables.yml
        or ansible/variables/vms/<service>-variables.yml

2. Generate Terraform config
   └── Ansible renders Jinja2 templates → writes .tfvars to terraform/.../instances/<service>/

3. Provision infrastructure
   └── terraform init + terraform apply
       └── Creates the LXC container or VM on the Proxmox node

4. Generate Ansible inventory
   └── Ansible renders ansible-inventory.ini.j2 → writes to ansible/inventories/

5. Bootstrap SSH access
   └── deploy-container.yml / install-virtual-machine.yml
       └── Generates ED25519 key pair, deploys public key to the new resource

6. Configure the service
   └── <service>-setup.yml
       └── Creates users, installs packages, deploys config files, starts services
```

The firewall deployment is always included (controlled internally by per-flag variables in `deploy-firewall.yml`) and runs independently of the service deployments.

---

## Configuration Structure

All user-editable settings live under `ansible/variables/`. The files are organized by scope:

```
ansible/variables/
├── proxmox-infrastructure.yml    # Proxmox server IP, API token, network subnet, storage names
├── nas-infrastructure.yml        # TrueNAS IP, API key, pool and dataset names
├── public-domain.yml             # Cloudflare tunnel token and public domain name
├── user-account.yml              # Default OS user account template
├── source-code-variables.yml     # Absolute paths resolved at runtime by the orchestrator
├── requirements.yml              # Ansible Galaxy collection dependencies
├── templates/                    # Jinja2 templates used to generate Terraform and inventory files
├── containers/                   # One YAML file per container service
├── vms/                          # One YAML file per VM service
└── security/                     # Firewall rules and security configuration
```

Each service variable file defines the complete desired state for that service: hardware sizing, network identity, application settings, and (optionally) per-service firewall rules under `security/`.

---

## Network Architecture

All resources share a single flat network on the Proxmox bridge (`vmbr0`). The container or VM ID is used as the last octet of the IP address, making IDs and IPs interchangeable for operational purposes.

```
Subnet: 192.168.4.0/24  |  Gateway: 192.168.4.1  |  Proxmox node: 192.168.4.99

  Container/VM ID → IP
  100  → 192.168.4.100  (TrueNAS)
  101  → 192.168.4.101  (PBS)
  102  → 192.168.4.102  (Monitor)
  103  → 192.168.4.103  (Nginx Proxy)
  104  → 192.168.4.104  (Cloudflare Tunnel)
  ...and so on for all services
```

MAC addresses are explicitly set per service variable file to support stable DHCP reservations across redeployments.

### External Access

Two containers handle external access:

- **Nginx Proxy (103)** — Reverse proxy for internal LAN access to services.
- **Cloudflare Tunnel (104)** — Exposes selected services publicly under the `chartin.app` domain without opening inbound firewall ports.

### Firewall

Proxmox's built-in firewall is configured per container/VM via the `pvesh` CLI. The firewall architecture follows a default-deny inbound policy with explicit allow rules added per service. Rules are organized by service group in `ansible/playbooks/proxmox/firewalls/` and centrally orchestrated by `deploy-firewall.yml`.

---

## Security Architecture

Security is layered across the host, containers, and workstation:

| Layer | Mechanism |
|-------|-----------|
| **API Authentication** | Proxmox API token (no root password used for automation) |
| **SSH Access** | Per-service ED25519 key pairs, generated and deployed at provision time, stored in `tmp/ssh_keys/` |
| **TLS** | Self-signed Root CA and certificates are stored in `tmp/ssl_certs/`. Existing certificate pairs are reused; incomplete pairs stop deployment. Containers opt in via `site_ssl_certificates` for IP or FQDN certificates; site setup playbooks deploy FQDN certificates to Nginx/Caddy. Root CA installation remains independent. |
| **Container Isolation** | All LXC containers run unprivileged with user namespace mapping (idmap) |
| **Network** | Per-container Proxmox firewall with default-deny inbound policy |

Proxmox host certificate filenames use `proxmox_node` from
`ansible/variables/proxmox-infrastructure.yml` (for example, `pve1.crt` and
`pve1.key`). The Proxmox SSH key retains its `proxmox_id_ed25519` name.

### User Namespace Mapping

Each unprivileged LXC container gets an isolated UID/GID range on the host. The offset is derived from the container ID:

```
Host UID offset = container_id × 65536

Container 101 (PBS):  host UIDs 6,619,136 – 6,684,671
Container 111 (Plex): host UIDs 7,274,496 – 7,340,031

A UID of 0 inside container 111 maps to UID 7,274,496 on the host —
it has no meaningful host privileges.
```

---

## Storage Architecture

```
Proxmox Host
├── local                   Container/VM templates (ISO images, LXC tarballs)
├── local-zfs            Container root filesystems (fast local NVMe)
├── nas-thin-pool           VM disks backed by NAS storage
└── Mount points (on host)
    ├── /mnt/smb/plex               SMB share from TrueNAS (media library)
    └── /mnt/smb/plex-torrent       SMB share from TrueNAS (download staging)

Bind mounts pass the host mount points directly into the relevant containers.
```

TrueNAS (VM 100) is the primary network storage provider. The Proxmox host mounts TrueNAS shares, then passes them into containers via LXC bind mounts so service processes access NAS data as if it were local storage.

---
## Key Design Decisions

**Container ID = IP last octet** — Eliminates a layer of IP address management. The ID is the single source of truth for a service's network identity.

**Ordered deployment manifest** — `configure-proxmox.yml` lists services in deployment order. Each entry's `enabled` field includes or excludes it from a run.

**Generated configuration files** — Terraform `.tfvars` and Ansible inventory files are never edited by hand; they are always produced from Ansible variable files via Jinja2 templates. This keeps the YAML variable files as the single source of truth.

**Ephemeral credentials in `tmp/`** — SSH keys and SSL certificates are generated fresh per deployment into `tmp/`, which is not committed to version control. After deployment these should be moved to secure off-repo storage.

**Separate VM path for GUI-only installers** — Services that require manual installation (TrueNAS, Home Assistant) use a two-phase approach: the VM is provisioned first, manual installation is completed via the Proxmox web console, and then the automated configuration phase runs against the live service.
