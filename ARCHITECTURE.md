# Architecture Overview

This document provides a comprehensive overview of the HomeLab Proxmox infrastructure management system architecture, design patterns, and component relationships.

## 🏗️ System Architecture

### High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              Control Workstation                                │
├─────────────────────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐       │
│  │    Bash     │───▶│   Ansible   │───▶│  Terraform  │───▶│  Generated  │     │
│  │   Scripts   │    │Configuration│    │    Plans    │    │Configuration│       │
│  └─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘       │
│                                                                                 │
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐                          │
│  │    SSL      │    │     SSH     │    │    API      │                          │
│  │Certificates │    │    Keys     │    │   Tokens    │                          │
│  └─────────────┘    └─────────────┘    └─────────────┘                          │
└─────────────────────────────────────────────────────────────────────────────────┘
                                       │
                                       │ HTTPS API Calls
                                       │ SSH Connections
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────────┐
│                                Proxmox VE Server                                │
├─────────────────────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐       │
│  │   Proxmox   │    │     LXC     │    │   Storage   │    │   Network   │       │
│  │  VE Core    │    │ Containers  │    │   Backend   │    │   Bridge    │       │
│  └─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘       │
│                                                                                 │
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐                          │
│  │    Plex     │    │ qBittorrent │    │   Future    │                          │
│  │ Container   │    │ Container   │    │ Container   │                          │
│  │192.168.4.100│    │192.168.4.101│    │192.168.4.102│                          │
│  └─────────────┘    └─────────────┘    └─────────────┘                          │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔧 Component Architecture

### Configuration Management Layer

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                        Configuration Management (Ansible)                       │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Variables     │    │   Templates     │    │   Playbooks     │              │
│  │                 │    │                 │    │                 │              │
│  │ • Infrastructure│───▶│ • Jinja2        │───▶│ • Container     │             │
│  │ • Containers    │    │ • Terraform     │    │ • Services      │              │
│  │ • Security      │    │ • Inventories   │    │ • SSL/SSH       │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Inventories   │    │   Requirements  │    │   Generated     │              │
│  │                 │    │                 │    │                 │              │
│  │ • Root Access   │    │ • Collections   │    │ • TF Variables  │              │
│  │ • Container     │    │ • Dependencies  │    │ • SSH Keys      │              │
│  │ • Dynamic       │    │ • Python Libs   │    │ • SSL Certs     │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────────┘
```
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Variables     │    │    Templates    │    │   Playbooks     │              │
│  │                 │    │                 │    │                 │              │
│  │ • Infrastructure│───▶│ • Jinja2 (.j2) │───▶│ • Container     │              │
│  │ • Containers    │    │ • Terraform     │    │   Installation  │              │
│  │ • Security      │    │   Variables     │    │ • Service Setup │              │
│  │ • Source Paths  │    │ • Config Files  │    │ • Permissions   │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Inventory     │    │   Requirements  │    │   Generated     │              │
│  │                 │    │                 │    │                 │              │
│  │ • Host Groups   │    │ • Collections   │    │ • .tfvars Files │              │
│  │ • SSH Config    │    │ • Dependencies  │    │ • Configurations│              │
│  │ • Connection    │    │ • Versions      │    │ • Scripts       │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Infrastructure Provisioning Layer

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                    Infrastructure Provisioning (Terraform)                      │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Providers     │    │   Resources     │    │   Variables     │              │
│  │                 │    │                 │    │                 │              │
│  │ • Proxmox API   │───▶│ • LXC Containers│───▶│ • Infrastructure│             │
│  │ • Version Lock  │    │ • Templates     │    │ • Container     │              │
│  │ • Configuration │    │ • Downloads     │    │ • Generated     │              │
│  │ • Authentication│    │ • Networking    │    │ • Validated     │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   State Mgmt    │    │   Data Sources  │    │   Provisioners  │              │
│  │                 │    │                 │    │                 │              │
│  │ • Local State   │    │ • Template Info │    │ • Idmap Config  │              │
│  │ • Remote State  │    │ • Version Data  │    │ • Permissions   │              │
│  │ • Lock Management│   │ • Node Status   │    │ • Local Scripts │              │
│  │ • State Tracking│    │ • Storage Info  │    │ • Remote Exec   │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Security Architecture

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                           Security Layer                                        │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │ Authentication  │    │   Authorization │    │   Encryption    │              │
│  │                 │    │                 │    │                 │              │
│  │ • API Tokens    │───▶│ • Role-Based    │───▶│ • HTTPS/TLS     │             │
│  │ • SSH Keys      │    │ • Privileges    │    │ • Certificate   │              │
│  │ • Certificate   │    │ • Permissions   │    │   Management    │              │
│  │   Validation    │    │ • Access Control│    │ • Key Rotation  │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Container     │    │   Network       │    │   Resource      │              │
│  │   Security      │    │   Security      │    │   Isolation     │              │
│  │                 │    │                 │    │                 │              │
│  │ • Unprivileged  │    │ • Bridge        │    │ • User Namespaces│              │
│  │ • User Mapping  │    │   Isolation     │    │ • CPU/Memory    │              │
│  │ • Filesystem    │    │ • Firewall      │    │   Limits        │              │
│  │   Permissions   │    │ • Port Security │    │ • Storage Quotas│              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔄 Data Flow Architecture

### Deployment Flow

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   User      │───▶│ Bash Script │───▶│  Ansible    │───▶│ Terraform   │
│ Execution   │    │   (Main)    │    │ Playbooks   │    │   Apply     │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
                          │                   │                   │
                          ▼                   ▼                   ▼
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│  SSL Cert   │    │   Variables │    │  Templates  │    │ Container   │
│ Generation  │    │ Processing  │    │ Generation  │    │ Creation    │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
                          │                   │                   │
                          ▼                   ▼                   ▼
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│ SSH Key     │    │  Config     │    │ .tfvars     │    │   Idmap     │
│ Deployment  │    │Validation   │    │ Files       │    │ Configuration│
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
                                                                │
                                                                ▼
                                                   ┌─────────────┐
                                                   │ Service     │
                                                   │Configuration│
                                                   └─────────────┘
```

### Configuration Flow

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                         Configuration Data Flow                                 │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ Variables → Template Engine → Generated Config → State Management → Deployment │
│                                                                                 │
│ ┌─────────┐   ┌─────────┐   ┌─────────┐   ┌─────────┐   ┌─────────┐            │
│ │ YAML    │──▶│ Jinja2  │──▶│ .tfvars │──▶│ TF State│──▶│ Proxmox │            │
│ │ Files   │   │ Engine  │   │ Files   │   │ Tracking│   │ API     │            │
│ └─────────┘   └─────────┘   └─────────┘   └─────────┘   └─────────┘            │
│                                                                                 │
│ Infrastructure Variables → Infrastructure Template → Infrastructure Config      │
│ Container Variables      → Container Template      → Container Config          │
│ Security Variables       → Security Template       → Security Config           │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🏭 Service Architecture

### Container Service Model

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                            Container Service Architecture                       │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Base Layer    │    │  Service Layer  │    │ Application     │              │
│  │                 │    │                 │    │    Layer        │              │
│  │ • Ubuntu LTS    │───▶│ • SSH Server    │───▶│ • Plex Media    │             │
│  │ • System Packages│   │ • User Accounts │    │ • qBittorrent   │              │
│  │ • Dependencies  │    │ • Service Mgmt  │    │ • Custom Apps   │              │
│  │ • Security      │    │ • Log Management│    │ • Web Interfaces│              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │   Network       │    │   Storage       │    │   Security      │              │
│  │   Layer         │    │   Layer         │    │   Layer         │              │
│  │                 │    │                 │    │                 │              │
│  │ • Static IP     │    │ • LVM Storage   │    │ • Unprivileged  │              │
│  │ • Bridge Network│    │ • Filesystem    │    │ • User Mapping  │              │
│  │ • Port Mapping  │    │ • Mount Points  │    │ • Resource      │              │
│  │ • DNS Config    │    │ • Backup Points │    │   Limits        │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Service Deployment Pattern

```
Container Lifecycle: Creation → Configuration → Security → Service → Monitoring

┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│  Template   │───▶│   Create    │───▶│   Idmap     │───▶│   Start     │
│  Download   │    │ Container   │    │  Configure  │    │ Container   │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
                          │                   │                   │
                          ▼                   ▼                   ▼
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│ Validation  │    │  Resource   │    │ Permission  │    │   Service   │
│ & Checks    │    │ Allocation  │    │    Fix      │    │   Setup     │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
```

## 🔐 Security Architecture Deep Dive

### User Namespace Mapping (Idmap)

```
Host UID/GID Range    Container UID/GID Range    Security Benefit
─────────────────────────────────────────────────────────────────
0-999 (System)   →   (Unmapped)               System protection
100000000-100065535 → 0-65535 (Container 100) Process isolation
101000000-101065535 → 0-65535 (Container 101) Container separation
102000000-102065535 → 0-65535 (Container 102) Resource boundaries

┌─────────────────────────────────────────────────────────────────┐
│                    Container Security Model                     │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│ Host Filesystem:                                               │
│ ├── /var/lib/lxc/100/rootfs/ (owned by 100000000:100000000)   │
│ ├── /var/lib/lxc/101/rootfs/ (owned by 101000000:101000000)   │
│ └── /var/lib/lxc/102/rootfs/ (owned by 102000000:102000000)   │
│                                                                 │
│ Container View (ID 100):                                       │
│ ├── / (appears as root:root, actually 100000000:100000000)    │
│ ├── /home/user (appears as user:user, actually 100001000)     │
│ └── /var/lib/app (appears as app:app, actually 100001001)     │
└─────────────────────────────────────────────────────────────────┘
```

### Network Security Architecture

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              Network Isolation                                 │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐                      │
│  │   Internet   │    │   Gateway    │    │   Physical   │                      │
│  │              │───▶│  Router      │───▶│   Host NIC   │                      │
│  │   Access     │    │ (Firewall)   │    │              │                      │
│  └──────────────┘    └──────────────┘    └──────────────┘                      │
│                                                  │                             │
│                                                  ▼                             │
│  ┌─────────────────────────────────────────────────────────────────┐           │
│  │                    Proxmox Host                                │           │
│  │                                                                │           │
│  │  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐     │           │
│  │  │    vmbr0     │───▶│   iptables   │───▶│   Containers │     │           │
│  │  │   Bridge     │    │   Firewall   │    │   Network    │     │           │
│  │  └──────────────┘    └──────────────┘    └──────────────┘     │           │
│  └─────────────────────────────────────────────────────────────────┘           │
│                                                  │                             │
│                                                  ▼                             │
│  ┌─────────────────────────────────────────────────────────────────┐           │
│  │                Container Network                                │           │
│  │                                                                │           │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐         │           │
│  │  │ Container 100│  │ Container 101│  │ Container 102│         │           │
│  │  │192.168.4.100 │  │192.168.4.101 │  │192.168.4.102 │         │           │
│  │  │   (Plex)     │  │(qBittorrent) │  │  (Future)    │         │           │
│  │  └──────────────┘  └──────────────┘  └──────────────┘         │           │
│  └─────────────────────────────────────────────────────────────────┘           │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔄 Extensibility Architecture

### Plugin/Extension Points

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                            Extension Architecture                               │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Container     │    │   Service       │    │   Network       │             │
│  │   Templates     │    │   Playbooks     │    │   Configuration │             │
│  │                 │    │                 │    │                 │             │
│  │ • New Apps      │───▶│ • Setup Scripts │───▶│ • Port Mapping  │             │
│  │ • Resource      │    │ • Config Tasks  │    │ • Firewall      │             │
│  │   Profiles      │    │ • Dependencies  │    │ • Load Balancer │             │
│  │ • Custom Config │    │ • User Mgmt     │    │ • VPN Access    │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Monitoring    │    │   Backup        │    │   CI/CD         │             │
│  │   Integration   │    │   Strategy      │    │   Pipeline      │             │
│  │                 │    │                 │    │                 │             │
│  │ • Metrics       │    │ • Snapshots     │    │ • GitOps        │             │
│  │ • Logging       │    │ • Replication   │    │ • Testing       │             │
│  │ • Alerting      │    │ • Recovery      │    │ • Deployment    │             │
│  │ • Dashboards    │    │ • Validation    │    │ • Rollback      │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Container Type Extension Pattern

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                         Adding New Container Types                              │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ 1. Variables Definition                                                         │
│    └── proxmox/ansible/variables/containers/newapp-variables.yml               │
│                                                                                 │
│ 2. Playbook Creation                                                           │
│    └── proxmox/ansible/playbooks/containers/newapp-setup.yml                   │
│                                                                                 │
│ 3. Template Integration                                                         │
│    └── Jinja2 templates automatically handle new variables                     │
│                                                                                 │
│ 4. Deployment Integration                                                       │
│    └── Update configure-proxmox.sh or create standalone deployment             │
│                                                                                 │
│ 5. Service Configuration                                                        │
│    └── Application-specific installation and configuration steps               │
│                                                                                 │
│ Extension Flow:                                                                │
│ Variables → Template → Terraform → Container → Ansible → Service Ready         │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 📊 Resource Management Architecture

### Resource Allocation Strategy

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                          Resource Management Model                              │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ Host Resources (Example):                                                      │
│ ├── CPU: 8 cores                                                              │
│ ├── Memory: 32 GB                                                             │
│ ├── Storage: 500 GB                                                           │
│ └── Network: 1 Gbps                                                           │
│                                                                                 │
│ Container Allocation:                                                          │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Container 100 (Plex)     │ 4 cores │ 8 GB  │ 100 GB │       │               │
│ │ Container 101 (Torrents) │ 2 cores │ 4 GB  │ 50 GB  │       │               │
│ │ Container 102 (Future)   │ 2 cores │ 4 GB  │ 50 GB  │       │               │
│ │ Host Reserved           │ 2 cores │ 16 GB │ 300 GB │       │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Resource Constraints:                                                          │
│ • CPU: Soft limits (CPU shares)                                               │
│ • Memory: Hard limits (OOM killer)                                            │
│ • Storage: LVM quotas and limits                                              │
│ • Network: Bridge bandwidth shaping                                           │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Storage Architecture

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                             Storage Architecture                                │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ Host Storage Layout:                                                           │
│                                                                                 │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │                    Physical Disk                           │               │
│ │                                                             │               │
│ │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │               │
│ │  │    Boot     │  │     LVM     │  │   Templates │         │               │
│ │  │ Partition   │  │   Volume    │  │   Storage   │         │               │
│ │  │   (ext4)    │  │   Group     │  │   (local)   │         │               │
│ │  └─────────────┘  └─────────────┘  └─────────────┘         │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                            │                                                   │
│                            ▼                                                   │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │              LVM Logical Volumes                            │               │
│ │                                                             │               │
│ │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │               │
│ │  │ Container   │  │ Container   │  │ Container   │         │               │
│ │  │    100      │  │    101      │  │    102      │         │               │
│ │  │   Root FS   │  │   Root FS   │  │   Root FS   │         │               │
│ │  └─────────────┘  └─────────────┘  └─────────────┘         │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Mount Points in Containers:                                                   │
│ • /           → Container root filesystem (LVM)                                │
│ • /tmp        → tmpfs (memory)                                                 │
│ • /var/log    → journald (host managed)                                       │
│ • /media      → Optional host mount (for Plex)                                │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔧 Operational Architecture

### Monitoring and Observability

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                          Operational Monitoring                                │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ System Level:                                                                  │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Proxmox Host                                               │               │
│ │ ├── CPU/Memory/Disk utilization                            │               │
│ │ ├── Network traffic and connections                        │               │
│ │ ├── System logs (/var/log/pve/)                           │               │
│ │ └── Container resource usage                               │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Container Level:                                                               │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Individual Containers                                       │               │
│ │ ├── Service status and health                              │               │
│ │ ├── Application logs (journald)                            │               │
│ │ ├── Performance metrics                                    │               │
│ │ └── Network connectivity                                   │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Application Level:                                                             │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Service-Specific Monitoring                                 │               │
│ │ ├── Plex: Transcoding, library scans                      │               │
│ │ ├── qBittorrent: Downloads, seeding status                │               │
│ │ ├── Web interface availability                             │               │
│ │ └── API endpoints responsiveness                           │               │
│ └─────────────────────────────────────────────────────────────┘               │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Backup and Recovery Strategy

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                         Backup and Recovery Architecture                       │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ Configuration Backup:                                                         │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ • Version Control (Git)                                     │               │
│ │   ├── Infrastructure configuration                          │               │
│ │   ├── Container variables                                   │               │
│ │   ├── Playbooks and templates                              │               │
│ │   └── Documentation                                         │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Infrastructure Backup:                                                        │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ • Terraform State                                           │               │
│ │   ├── Local state files                                     │               │
│ │   ├── Remote state (optional)                              │               │
│ │   └── Resource configuration                                │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Container Backup:                                                              │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ • Proxmox Snapshots                                         │               │
│ │   ├── Filesystem-level snapshots                           │               │
│ │   ├── Application-consistent backups                       │               │
│ │   └── Incremental backup support                           │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Data Backup:                                                                   │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ • Application Data                                          │               │
│ │   ├── Database exports                                      │               │
│ │   ├── Configuration files                                  │               │
│ │   ├── User data                                            │               │
│ │   └── Media libraries (as needed)                          │               │
│ └─────────────────────────────────────────────────────────────┘               │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🚀 Scalability Architecture

### Horizontal Scaling Patterns

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                           Scaling Architecture                                  │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│ Single Node (Current):                                                        │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Proxmox Host                                               │               │
│ │ ├── Container 100-110                                      │               │
│ │ ├── Local Storage                                          │               │
│ │ └── Local Network                                          │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Multi-Node (Future):                                                          │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Proxmox Cluster                                            │               │
│ │ ├── Node 1: Containers 100-110                            │               │
│ │ ├── Node 2: Containers 200-210                            │               │
│ │ ├── Node 3: Containers 300-310                            │               │
│ │ ├── Shared Storage (Ceph/GlusterFS)                       │               │
│ │ └── Cluster Network                                        │               │
│ └─────────────────────────────────────────────────────────────┘               │
│                                                                                 │
│ Service Distribution:                                                          │
│ ┌─────────────────────────────────────────────────────────────┐               │
│ │ Load Balancer                                              │               │
│ │ ├── Web Services (HAProxy/Nginx)                          │               │
│ │ ├── Database Clustering                                    │               │
│ │ ├── Media Processing Distribution                          │               │
│ │ └── Backup/Monitoring Services                             │               │
│ └─────────────────────────────────────────────────────────────┘               │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔍 Design Principles

### 1. Infrastructure as Code (IaC)
- **Declarative Configuration**: All infrastructure defined in version-controlled files
- **Reproducible Deployments**: Identical environments from same configuration
- **Change Management**: All changes tracked and auditable
- **State Management**: Current state tracked and managed

### 2. Security by Design
- **Principle of Least Privilege**: Minimal permissions required
- **Defense in Depth**: Multiple security layers
- **Zero Trust Network**: No implicit trust relationships
- **Container Isolation**: Strong process and filesystem separation

### 3. Modularity and Extensibility
- **Loosely Coupled Components**: Independent, replaceable modules
- **Standard Interfaces**: Consistent patterns for extension
- **Plugin Architecture**: Easy addition of new container types
- **Configuration Driven**: Behavior controlled by configuration

### 4. Operational Excellence
- **Automation First**: Manual tasks minimized
- **Self-Documenting**: Code and configuration explain themselves
- **Monitoring Built-in**: Observability from the start
- **Recovery Oriented**: Designed for failure scenarios

## 📈 Performance Considerations

### Resource Optimization
- **CPU Scheduling**: Fair share scheduling with limits
- **Memory Management**: Proper memory limits and swap handling
- **I/O Optimization**: Storage performance tuning
- **Network Optimization**: Bandwidth allocation and QoS

### Container Efficiency
- **Lightweight Base Images**: Ubuntu minimal templates
- **Shared Libraries**: Common dependencies shared
- **Resource Monitoring**: Continuous performance tracking
- **Right-sizing**: Appropriate resource allocation

---

This architecture provides a solid foundation for a scalable, secure, and maintainable HomeLab infrastructure that can grow with your needs while maintaining security and operational excellence.

### Configuration Processing Flow

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   YAML      │    │   Jinja2    │    │  Terraform  │    │   Proxmox   │
│ Variables   │───▶│ Templates   │───▶│  .tfvars    │───▶│    API      │
│             │    │             │    │             │    │             │
│• Infrastructure ││• .j2 Files  │    │• Generated  │    │• Container  │
│• Containers │    │• Conditionals│    │• Validated  │    │  Creation   │
│• Security   │    │• Loops      │    │• Versioned  │    │• Resource   │
│• Paths      │    │• Filters    │    │• Tracked    │    │  Management │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
```

### Security Flow

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   Local     │    │   Generate  │    │   Deploy    │    │   Proxmox   │
│  System     │───▶│Certificates │───▶│    SSL      │───▶│   Server    │
│             │    │  & Keys     │    │  & Keys     │    │             │
│• Helper     │    │• SSL Certs  │    │• HTTPS      │    │• Web UI     │
│  Functions  │    │• SSH Keys   │    │• SSH Auth   │    │• API Access │
│• Temp       │    │• CA Trust   │    │• Passwordless│    │• Secure     │
│  Storage    │    │• Security   │    │• Automated  │    │  Automation │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
```

## 🌐 Network Architecture

### Network Topology

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              Network Infrastructure                              │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Gateway       │    │   Proxmox VE    │    │   Workstation   │             │
│  │ 192.168.4.1     │    │ 192.168.4.99    │    │ 192.168.4.x     │             │
│  │                 │    │                 │    │                 │             │
│  │ • Router        │◀──▶│ • Host Server   │◀──▶│ • Control Node  │             │
│  │ • DHCP Server   │    │ • Hypervisor    │    │ • Ansible       │             │
│  │ • Internet      │    │ • Web UI:8006   │    │ • Terraform     │             │
│  │   Gateway       │    │ • API Access    │    │ • SSH Client    │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Container     │    │   Container     │    │   Container     │             │
│  │ 192.168.4.100   │    │ 192.168.4.101   │    │ 192.168.4.102   │             │
│  │                 │    │                 │    │                 │             │
│  │ • Plex Media    │    │ • Future App    │    │ • Future App    │             │
│  │ • Port 32400    │    │ • TBD           │    │ • TBD           │             │
│  │ • LXC Bridge    │    │ • LXC Bridge    │    │ • LXC Bridge    │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Network Configuration

```yaml
# Network Parameters
network_subnet: "192.168.4"      # /24 subnet
network_netmask: "24"             # Subnet mask
network_gateway: "192.168.4.1"    # Default gateway

# Container IP Assignment
container_ip: "${network_subnet}.${container_id}"
# Example: 192.168.4.100 for container_id: 100
```

## 🔐 Security Architecture

### Authentication Flow

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                             Authentication Architecture                          │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Workstation   │    │   Proxmox VE    │    │   Containers    │             │
│  │                 │    │                 │    │                 │             │
│  │ ┌─────────────┐ │    │ ┌─────────────┐ │    │ ┌─────────────┐ │             │
│  │ │ API Tokens  │ │───▶│ │ API Service │ │    │ │ SSH Access  │ │             │
│  │ │ (Ansible)   │ │    │ │ (Port 8006) │ │    │ │ (Port 22)   │ │             │
│  │ └─────────────┘ │    │ └─────────────┘ │    │ └─────────────┘ │             │
│  │                 │    │                 │    │                 │             │
│  │ ┌─────────────┐ │    │ ┌─────────────┐ │    │ ┌─────────────┐ │             │
│  │ │ SSH Keys    │ │───▶│ │ SSH Service │ │───▶│ │ Container   │ │             │
│  │ │ (Terraform) │ │    │ │ (Port 22)   │ │    │ │ Management  │ │             │
│  │ └─────────────┘ │    │ └─────────────┘ │    │ └─────────────┘ │             │
│  │                 │    │                 │    │                 │             │
│  │ ┌─────────────┐ │    │ ┌─────────────┐ │    │ ┌─────────────┐ │             │
│  │ │ SSL Certs   │ │───▶│ │ HTTPS/TLS   │ │    │ │ Service     │ │             │
│  │ │ (Browser)   │ │    │ │ (Port 8006) │ │    │ │ Ports       │ │             │
│  │ └─────────────┘ │    │ └─────────────┘ │    │ └─────────────┘ │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### Security Layers

1. **Network Security**:
   - Firewall rules on container interfaces
   - Network segmentation via bridges
   - IP-based access control

2. **Authentication Security**:
   - API token-based authentication
   - SSH key-based access
   - No password storage

3. **Transport Security**:
   - HTTPS for API communications
   - SSH for system access
   - Self-signed certificates for internal use

4. **Container Security**:
   - Unprivileged containers by default
   - Resource limits (CPU, memory)
   - Isolated filesystem namespaces

## 🚀 Deployment Architecture

### Deployment Pipeline

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              Deployment Pipeline                                │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Initialize    │    │   Configure     │    │   Provision     │             │
│  │                 │    │                 │    │                 │             │
│  │ • System Update │───▶│ • SSL Setup     │───▶│ • Template Gen  │             │
│  │ • Prereq Check  │    │ • SSH Keys      │    │ • Terraform     │             │
│  │ • Ansible       │    │ • API Tokens    │    │ • Container     │             │
│  │   Install       │    │ • Validation    │    │   Creation      │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Configure     │    │   Validate      │    │   Monitor       │             │
│  │                 │    │                 │    │                 │             │
│  │ • App Install   │───▶│ • Health Check  │───▶│ • Status Check  │             │
│  │ • Service Setup │    │ • Connectivity  │    │ • Log Analysis  │             │
│  │ • Permissions   │    │ • Functionality │    │ • Performance   │             │
│  │ • Startup       │    │ • Security      │    │ • Maintenance   │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 📊 State Management Architecture

### State Flow

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                             State Management                                    │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Ansible       │    │   Terraform     │    │   Proxmox       │             │
│  │   State         │    │   State         │    │   State         │             │
│  │                 │    │                 │    │                 │             │
│  │ • Variables     │───▶│ • .tfstate      │───▶│ • Containers    │             │
│  │ • Templates     │    │ • .tfstate.backup│    │ • Templates     │             │
│  │ • Generated     │    │ • Resource      │    │ • Storage       │             │
│  │   Config        │    │   Tracking      │    │ • Networks      │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   File System   │    │   Temporary     │    │   Backup/       │             │
│  │   State         │    │   State         │    │   Recovery      │             │
│  │                 │    │                 │    │                 │             │
│  │ • Config Files  │    │ • SSH Keys      │    │ • Snapshots     │             │
│  │ • Certificates  │    │ • SSL Certs     │    │ • Config        │             │
│  │ • Logs          │    │ • Plans         │    │   Backups       │             │
│  │ • Scripts       │    │ • Locks         │    │ • State Export  │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔄 Extensibility Architecture

### Plugin/Extension Points

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                            Extension Architecture                               │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Container     │    │   Service       │    │   Network       │             │
│  │   Templates     │    │   Playbooks     │    │   Configuration │             │
│  │                 │    │                 │    │                 │             │
│  │ • New Apps      │───▶│ • Setup Scripts │───▶│ • Port Mapping  │             │
│  │ • Resource      │    │ • Config Tasks  │    │ • Firewall      │             │
│  │   Profiles      │    │ • Dependencies  │    │ • Load Balancer │             │
│  │ • OS Templates  │    │ • Health Checks │    │ • DNS Config    │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
│                                                                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐             │
│  │   Monitoring    │    │   Backup        │    │   Integration   │             │
│  │   & Alerting    │    │   & Recovery    │    │   & Webhooks    │             │
│  │                 │    │                 │    │                 │             │
│  │ • Metrics       │    │ • Snapshots     │    │ • CI/CD         │             │
│  │ • Logs          │    │ • Schedules     │    │ • Notifications │             │
│  │ • Dashboards    │    │ • Retention     │    │ • External      │             │
│  │ • Notifications │    │ • Restoration   │    │   Systems       │             │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

This architecture provides a scalable, maintainable, and secure foundation for managing Proxmox infrastructure with modern DevOps practices.
