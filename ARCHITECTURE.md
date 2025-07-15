# Architecture Overview

This document provides a comprehensive overview of the HomeLab Proxmox infrastructure management system architecture.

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
│  │    Plex     │    │   Future    │    │   Future    │                          │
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
│  │ • Config        │    │ • Downloads     │    │ • Generated     │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
│                                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐              │
│  │     State       │    │     Outputs     │    │     Plans       │              │
│  │                 │    │                 │    │                 │              │
│  │ • Local State   │    │ • Container IPs │    │ • Execution     │              │
│  │ • Resource      │    │ • Resource IDs  │    │ • Validation    │              │
│  │   Tracking      │    │ • Status Info   │    │ • Changes       │              │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘              │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## 🔄 Data Flow Architecture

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
