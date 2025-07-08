# Proxmox Infrastructure Analysis and Terraform Code Generation

This directory contains tools to analyze your existing Proxmox infrastructure and generate Terraform code to manage it as Infrastructure as Code.

## Files Overview

### Analysis Scripts
- **`analyze-proxmox-standalone.py`** - Standalone Python script that connects to Proxmox via SSH and generates Terraform code
- **`run-analysis.ps1`** - PowerShell wrapper script for Windows users
- **`analyze-simple.tf`** - Terraform-based analysis (simpler version)
- **`analyze-infrastructure.tf`** - Terraform-based analysis (comprehensive version)

### Configuration Files
- **`analyze-variables.tf`** - Variables for Terraform-based analysis
- **`terraform-analyze.tfvars.example`** - Example variables file

## Quick Start

### Option 1: Standalone Python Script (Recommended)

1. **Prerequisites**:
   - Python 3.x installed
   - SSH access to your Proxmox server
   - SSH key-based authentication configured (or password-less sudo)

2. **Run the analysis**:
   ```bash
   python3 analyze-proxmox-standalone.py <proxmox_host> <proxmox_user> [output_dir]
   ```

   Example:
   ```bash
   python3 analyze-proxmox-standalone.py 192.168.4.30 root ./generated
   ```

3. **Windows users can use PowerShell**:
   ```powershell
   .\run-analysis.ps1 -ProxmoxHost "192.168.4.30" -ProxmoxUser "root" -OutputDir ".\generated"
   ```

### Option 2: Terraform-based Analysis

1. **Setup variables**:
   ```bash
   cp terraform-analyze.tfvars.example terraform.tfvars
   # Edit terraform.tfvars with your values
   ```

2. **Run analysis**:
   ```bash
   terraform init
   terraform apply -target=null_resource.run_analysis
   ```

## Generated Files

The analysis will create the following files in the output directory:

- **`main.tf`** - Main Terraform configuration with provider setup
- **`variables.tf`** - Variable definitions
- **`containers.tf`** - LXC container resources
- **`vms.tf`** - VM resources
- **`terraform.tfvars.example`** - Example variables file
- **`analysis_summary.md`** - Detailed analysis summary

## What Gets Analyzed

### Containers (LXC)
- Container ID and name
- Resource allocation (CPU, memory)
- Storage configuration
- Network settings
- Template information
- Status and boot configuration

### Virtual Machines
- VM ID and name
- Resource allocation (CPU, memory, sockets)
- Boot configuration
- OS type and agent settings
- Status information

### Storage
- Storage pools and types
- Usage statistics
- Availability information

## Prerequisites

### SSH Access
The analysis requires SSH access to your Proxmox server. Ensure:
- SSH is enabled on Proxmox
- You have key-based authentication configured
- Your user has sufficient permissions to run `pct`, `qm`, and `pvesm` commands

### API Token (for Terraform usage)
To use the generated Terraform code, you'll need a Proxmox API token:
1. Go to Datacenter → Permissions → API Tokens
2. Create a new token with appropriate permissions
3. Update the `terraform.tfvars` file with your token details

## Using the Generated Terraform Code

1. **Review the generated files** in the output directory
2. **Copy terraform.tfvars.example to terraform.tfvars**
3. **Update terraform.tfvars** with your actual API credentials:
   ```hcl
   proxmox_api_url          = "https://192.168.4.30:8006/api2/json"
   proxmox_api_token_id     = "your-token-id@pam!your-token-name"
   proxmox_api_token_secret = "your-secret-token-value"
   proxmox_node            = "proxmox"
   ```
4. **Initialize Terraform**: `terraform init`
5. **Plan deployment**: `terraform plan`
6. **Review and customize** the generated resources as needed
7. **Apply changes**: `terraform apply`

## Important Notes

### Resource Management
- The generated configurations represent the current state of your infrastructure
- You may need to adjust resource specifications (CPU, memory, disk) for your needs
- Network configurations may require manual adjustment
- VM disk configurations need manual review

### Best Practices
- Always test in a non-production environment first
- Consider using `terraform import` for existing resources instead of recreating them
- Review and customize the generated code before applying
- Keep backups of your current configuration

### Limitations
- Network configurations are simplified and may need manual adjustment
- VM disk configurations require detailed parsing and manual setup
- Some advanced features may not be captured in the initial analysis
- Templates and ISO images need to be available on the target system

## Troubleshooting

### SSH Connection Issues
```bash
# Test SSH connection
ssh root@192.168.4.30 "pct list"

# If key authentication fails, you may need to setup SSH keys
ssh-keygen -t ed25519 -f ~/.ssh/proxmox_key
ssh-copy-id -i ~/.ssh/proxmox_key.pub root@192.168.4.30
```

### Permission Issues
Ensure your user has permissions to run Proxmox commands:
```bash
# These commands should work without errors
pct list
qm list
pvesm status
```

### Python Issues
```bash
# Ensure Python 3 is installed
python3 --version

# Install required modules if needed
pip3 install subprocess json os sys re datetime
```

## Advanced Usage

### Customizing the Analysis
You can modify the `analyze-proxmox-standalone.py` script to:
- Add more detailed network parsing
- Include additional VM configurations
- Analyze backup configurations
- Parse user permissions and roles

### Integration with CI/CD
The analysis scripts can be integrated into CI/CD pipelines for:
- Infrastructure drift detection
- Automated documentation generation
- Compliance checking
- Change management workflows

## Support and Contribution

This tool is designed to provide a starting point for managing Proxmox infrastructure with Terraform. The generated code may need customization for your specific environment and requirements.

For issues or improvements, please review the generated code and adapt it to your needs. The analysis provides a foundation that can be extended and customized as needed.
