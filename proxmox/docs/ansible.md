# Ansible Configuration Management 📋

This directory contains the Ansible configuration management components of the Homelab system. Ansible handles configuration generation, service installation, and ongoing management of the Proxmox infrastructure and containers.

## 🎯 Purpose

The Ansible configuration serves as the control layer that:

- **Manages configuration templates and variables** with dynamic generation
- **Generates Terraform configuration files** from templates using Jinja2
- **Orchestrates container deployment and setup** with proper sequencing
- **Handles SSL certificates and SSH key management** with error resilience
- **Configures container services** with automated installation and setup
- **Provides idempotent operations** that can be safely run multiple times

## 📁 Directory Structure

```
ansible/
├── ansible.cfg                       # Ansible configuration
├── inventories/                      # Host and group definitions
│   ├── nas-inventory.ini             # NAS inventory file
│   ├── nginx-inventory.ini           # Proxy server inventory file
│   ├── pve1-inventory.ini            # Main inventory file
│   └── containers/                   # Container-specific inventories
│   └── vms/                          # VM-specific inventories
├── playbooks/                        # Automation playbooks
│   ├── containers/                   # Container-specific playbooks
│   ├── proxmox/                      # Proxmox server configuration
│   └── vms/                          # Virtual machine playbooks
└── variables/                        # Configuration variables
    ├── nas-infrastructure.yml        # NAS infrastructure config
    ├── proxmox-infrastructure.yml    # Core infrastructure config
    ├── public-domain.yml             # Public Domain services config
    ├── requirements.yml              # Ansible requirements
    ├── source-code-variables.yml     # Auto-generated paths
    ├── containers/                   # Container configurations
    ├── templates/                    # Jinja2 templates
    └── vms/                          # Virtual machine configurations
```

## 🔧 Configuration Files

### Ansible Configuration and Inventories

- `ansible/ansible.cfg` contains the main configuration for ansible when executing the playbooks
   ```
   [ssh_connection]
   ssh_args = -o StrictHostKeyChecking=accept-new
   ```

- `ansible/variables/requirements.yml` contains the Ansible requirements for running the Playbooks, it's used when _installAnsible_ is _yes_ in `configure_proxmox.yml`
   ```yml
   collections:
   - name: community.general
   ```

- `ansible/inventories/pve1-inventory.ini` must be manually created and contains the inventory file for the Proxmox server, the Ansible API key location is updated dinamically
   ```ini
   [pve1]
   <proxmox_ip>

   [pve1:vars]
   ansible_user=<username>
   ansible_ssh_private_key_file=./tmp/ssh_keys/proxmox_id_ed25519

   [defaults]
   interpreter_python=auto_silent
   ```
- All other inventory files are created dinamically as needed by the scripts.


### Variables

- `nas-infrastructure.yml`, `proxmox-infrastructure.yml` and `public-domain.yml` contain non-secret infrastructure settings. Credentials belong in the ignored `secrets.yml` file described below.
- `source-code-variables.yml` serves the same purpose, but it's created dinamically and the user doesn't have to do anything with it
- `templates\` contains all the jinja2 templates used during playbooks execution
- `containers\` and `vms\` have all the variables for each of services supported by this project

### Secrets

From the repository root, create a local file from the committed empty template:

```bash
cp -n proxmox/ansible/variables/secrets.example.yml proxmox/ansible/variables/secrets.yml
chmod 600 proxmox/ansible/variables/secrets.yml
```

The copy command does not overwrite an existing secrets file. Set the required values in `secrets.yml`; never commit it. The deployment script always validates the Proxmox API token and also checks credentials needed by enabled deployments:

| Deployment | Required values |
|---|---|
| Every run | `proxmox_api_token_id`, `proxmox_api_token_secret` |
| Cloudflare | `public_domain_provider_tunnel_installer_token` |
| Charter Nextcloud or Paperless without TrueNAS deployment | `nas_app_manager_api_key` |
| Nginx Grafana integration without monitor setup | `grafana_edit_token` |

TrueNAS storage setup, monitor setup, Firefly setup and Firefly Integrator prompt for missing service credentials when needed and save them in the local file for later runs. For unattended runs, set the relevant values beforehand. The integrator uses `firefly_integrator_token` and the model-name-to-key mapping `firefly_integrator_ai_keys`; these are separate from Firefly setup's `firefly_user_token`. VM password entries are optional when using SSH key authentication.

The local file is loaded by `configure-proxmox.sh` on every run. If present, the ignored `ansible/variables/secrets-extension.yml` is also loaded and its values take precedence. Ansible must already be installed for this validation, including when using the `installAnsible` option. For a playbook invoked directly, supply the files explicitly with `-e @ansible/variables/secrets.yml` and, if needed, `-e @ansible/variables/secrets-extension.yml` from the `proxmox` directory. Generated SSH keys and certificates remain in the ignored `tmp/` directories; generated Terraform variables, state, and verbose logs can also contain secrets and must not be shared. An ignore rule does not remove secrets already committed to Git history.

Deployment entries declare preflight credential names in `required_secrets`:

```yaml
deployments:
  - name: example
    type: lxc
    enabled: yes
    required_secrets:
      - example_token
      - { name: generated_token, unless_enabled: token_generator }
```

Only enabled entries contribute requirements. The conditional form skips
preflight validation of `generated_token` when `token_generator` is enabled,
matching workflows that prompt for a credential during setup. It does not check
deployment order: place the generator before the consumer. Omit
`required_secrets` or use `[]` for no additional preflight requirements; this
does not list credentials that setup can prompt for later. The Proxmox API token
remains required for every run. Extension entries replace matching public
entries completely, including their secret requirements; repeat the required
names when overriding an entry. Store extension values in the ignored
`secrets-extension.yml`, not in tracked configuration.

### Playbooks

The `proxmox\`, `containers\` and `vms\` directories contain the playbooks to deploy and setup each of those services, there's no specific rule or format on how those playbooks are structure since they will essentially depend on the installation and configuration instructions for each service being deployed. You can review the [containers.md](containers.md) and [vms.md](vms.md) documentation for additional details.

## 📊 Performance and Best Practices

### Ansible Optimization

#### Efficient Task Design
- Use `changed_when` to control change detection
- Implement proper error handling with `failed_when`
- Use `tags` for selective execution
- Leverage `ansible.builtin.include_vars` for dynamic variables

#### Connection Optimization
```ini
# ansible.cfg optimizations
[ssh_connection]
ssh_args = -o ControlMaster=auto -o ControlPersist=60s
pipelining = True
```

## 🔄 Maintenance and Updates

### Regular Maintenance

#### Update Ansible Collections
```bash
# Update all collections
ansible-galaxy collection install -r variables/requirements.yml --upgrade

# Check collection versions
ansible-galaxy collection list
```

#### Configuration Validation
```bash
# Validate all playbooks
find playbooks/ -name "*.yml" -exec ansible-playbook --syntax-check {} \;

# Test inventory
ansible-inventory -i inventories/proxmox-inventory.ini --list
```

#### Backup Configuration
```bash
# Backup variables
tar -czf variables-backup-$(date +%Y%m%d).tar.gz variables/

# Backup entire Ansible directory
tar -czf ansible-backup-$(date +%Y%m%d).tar.gz ../ansible/
```

## 🔍 Debugging and Troubleshooting

### Common Issues

#### Connection Problems
```bash
# Test connectivity
ansible all -i inventories/proxmox-inventory.ini -m ping

# Check SSH access
ansible all -i inventories/proxmox-inventory.ini -m command -a "hostname"
```
