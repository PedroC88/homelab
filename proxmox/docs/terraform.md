# Terraform Infrastructure Configuration 🏗️

This directory contains the Terraform infrastructure-as-code components for managing Proxmox VE resources. Terraform handles the provisioning and lifecycle management of LXC containers and virtual machines with proper state tracking and rollback capabilities.

## 🎯 Purpose

The Terraform configuration provides:

- **Infrastructure Provisioning**: Automated creation of containers and VMs
- **Configuration Generation**: Dynamic configuration from Ansible templates
- **Resource Isolation**: Separate configurations for different services

## 📁 Directory Structure

```
terraform/
├── lxc/                              # Containers infrastructure
│   ├── main.tf                       # Containers providers configuration
│   ├── variables.tf                  # Containers variables definitions
│   ├── container.tf                  # Containers resources definition
│   └── instances/                    # Directory for individual containers templates
├── oci/                              # OCI Containers (unsupported, do not use)
└── vms/                              # VMs infrastructure
    ├── main.tf                       # VMs providers configuration
    ├── variables.tf                  # VMs variables definitions
    ├── virtual-machine.tf            # VMs resources definition
    └── instances/                    # Directory for individual VMs templates
```

## 🚀 Usage and Operations

The Terraform templates aren't used directly and you don't need to interact with them in any way (you can, but you don't have to). These templates are already part of the ansible deployment scripts, which are configured to create new variables from the Jinja2 template and then copy the base scripts into specifc directories for the virtual resource being deployed.

When the ansible scripts are executed, they first create a new _instance_ directory under _lxc/instances_ or _vms/instances_. For example, if deploying a new _myExampleService_ container
- A new `lxc/instances/myExampleService` directory will be created
- The 3 core files will be copied over to the directory
- A variables file will be created by Ansible, using a Jinja2 template and the `myExampleService-variables.yml`, and also placed in the directory
- The appropriate terraform commands will be issued to plan and aply the new templates to effectively deploy a new container to Proxmox

You can then inspect the newly created files under_lxc/intances/myExampleService_ if you have any issue deploying the infrastructure.