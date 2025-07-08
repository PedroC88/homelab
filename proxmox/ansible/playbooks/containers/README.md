# Proxmox Container Deployment with Terraform

This playbook has been rewritten to use Terraform for container deployment instead of direct `pct` commands.

## How it works

1. **Template Discovery**: The playbook still uses the original logic to find and download the latest container template from Proxmox
2. **Configuration Generation**: It generates a container-specific `.tfvars` file using the Jinja2 template
3. **Terraform Deployment**: It uses Terraform to create and configure the container using the generated `.tfvars` file

## File Structure

```
proxmox/
├── ansible/
│   └── playbooks/
│       └── containers/
│           ├── install-container.yml          # Main playbook (updated)
│           ├── example-config.ini             # Example configuration
│           └── templates/
│               └── container-config.tfvars.j2 # Template for generating .tfvars
└── terraform/
    ├── main.tf                               # Terraform provider configuration
    ├── variables.tf                          # Variable definitions
    ├── containers.tf                         # Container resource definitions
    ├── proxmox-infrastructure.tfvars         # Infrastructure-wide settings
    └── container-{type}.tfvars               # Generated container-specific settings
```

## Usage

1. Set up your inventory file with container configuration:

```ini
[proxmox]
proxmox-node1.local

[proxmox:vars]
container_type=plex
container_template_filter=ubuntu-22.04
container_id=100
container_hostname=plex.local
container_description=Plex Media Server
container_memory=4096
container_cores=2
container_unprivileged=true
container_onboot=true
container_start=true
container_storage=local-lvm
container_storage_size=8G
```

2. Run the playbook:

```bash
ansible-playbook -i inventory.ini install-container.yml -e "container_type=plex"
```

## What happens

1. The playbook downloads the latest template
2. It generates `container-plex.tfvars` based on your configuration
3. It runs Terraform to create the container using both `proxmox-infrastructure.tfvars` and `container-plex.tfvars`
4. It verifies the container is running

## Benefits

- **Consistent**: Uses the same Terraform configuration for all container deployments
- **Reusable**: Easy to deploy multiple containers with different configurations
- **Maintainable**: All infrastructure is now managed through Terraform
- **Traceable**: Terraform state tracks all infrastructure changes
