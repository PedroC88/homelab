# Terraform Directory Structure

This directory has been reorganized to better match the Ansible structure and support templated configuration generation.

## Directory Structure

```
terraform/
├── main.tf                    # Main Terraform configuration (current)
├── main-restructured.tf       # Proposed new structure
├── variables.tf               # Variable definitions
├── providers.tf               # Provider configuration
├── convert-config.sh          # Script to convert Ansible YAML to Terraform tfvars
├── variables/                 # Variable templates and configurations
│   ├── proxmox-infrastructure.tfvars.j2  # Template for infrastructure config
│   └── containers/
│       └── container-config.tfvars.j2    # Template for container config
├── resources/                 # Resource definitions (organized by type)
│   ├── containers.tf          # Container resources
│   └── vms.tf                 # VM resources (for future use)
└── config/                    # Generated configuration files
    ├── proxmox-infrastructure.tfvars
    └── container-*.tfvars
```

## Templates

### Infrastructure Template (`variables/proxmox-infrastructure.tfvars.j2`)
This template generates the infrastructure configuration from Ansible variables:
- Proxmox API configuration
- Network settings
- Storage configuration

### Container Template (`variables/containers/container-config.tfvars.j2`)
This template generates container-specific configuration:
- Container identity (ID, hostname, description)
- Resource allocation (memory, cores)
- Storage configuration
- Runtime settings

## Conversion Process

### Method 1: Script-based conversion
Use the `convert-config.sh` script to convert Ansible YAML to Terraform tfvars:
```bash
# Generate infrastructure configuration
./convert-config.sh infrastructure

# Generate container configuration
./convert-config.sh container plex

# Generate all configurations
./convert-config.sh all
```

### Method 2: Template-based conversion (through Ansible)
Update the Ansible playbook to generate both infrastructure and container configurations:
```bash
# Generate infrastructure tfvars
ansible-playbook -i inventory.ini generate-terraform-config.yml

# Generate container tfvars
ansible-playbook -i inventory.ini generate-container-config.yml -e "container_type=plex"
```

## Usage

1. **Generate configuration files** from Ansible variables
2. **Review and edit** the generated `.tfvars` files
3. **Run Terraform** with the generated configuration:
   ```bash
   terraform init
   terraform plan -var-file="config/proxmox-infrastructure.tfvars" -var-file="config/container-plex.tfvars"
   terraform apply -var-file="config/proxmox-infrastructure.tfvars" -var-file="config/container-plex.tfvars"
   ```

## Migration from Current Structure

To migrate from the current structure to the new one:

1. Use the conversion script to generate new configuration files
2. Test the new configuration with `terraform plan`
3. Apply the changes with `terraform apply`
4. Update the Ansible playbooks to use the new structure

## Benefits

- **Organized**: Clear separation of concerns (infrastructure vs. containers)
- **Templated**: Generate configuration from Ansible variables
- **Consistent**: Same organizational pattern as Ansible
- **Reusable**: Easy to create new containers by copying and modifying templates
- **Maintainable**: Configuration changes made in one place propagate everywhere
