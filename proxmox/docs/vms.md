# Overview

Containers are the preferred way of running any services in this project since they are more lightweight than regular VMs, however, the tradeoffs on security are real, and some services are so dependent on the Kernel that they can't even be (practically) ran as containers, for those instances only we would VMs.

# Setting up a new VM

Assuming we want deploy a new service called myExampleService, you essentially need 3 things to set up and deploy a new VM

## A variables file

Create a new variables file at `proxmox/ansible/variables/vms/myExampleService-variables.yml`. The path and the _-variables.yml_ suffix are required, as this is the expected format on the _deploy-vm_ function.

A tipical variables file for containers looks like this:

```yml
# Hardware Configuration
vm_id: <int>                          # An id for the VM, which will all be the last octect of the VM's IPv4 address
vm_type: "myService"                  # It can be any name, but it's encouraged to use the same name as the file name, for consistency
vm_hostname: "myService.local"        # It can be any hostname, but it's encouraged to use the same "name" + .local for consistency
vm_description: "My Example Service"  # A description of the VM, this will be displayed on VM's summary tab on Proxmox
vm_memory_total: <int>                # Total amount of RAM in MBV to be directly assigned to the VM
vm_memory_swap: <int>                 # Additional RAM as SWAP in MB for the vm
vm_cores: <int>                       # Total cores count to be assigned to the VM
vm_onboot: <bool>                     # Whether the VM starts automatically on server boot
vm_start: <bool>                      # Whether the VM is started immediately after deployment
vm_startup_order: <int>               # Startup order for the VM
vm_startup_delay: <int>               # Delay in seconds to start other services after this VM

# Storage Configuration
vm_storage: "lvm-local"               # Storage Pool where the VM disks will be deployed
vm_storage_size: <int>                # Disk size in GB for the VM
vm_disk_0_url: <string>               # URL of the disk to be mounted (see type and content below)
vm_disk_0_content_type: <string>      # Use "import" for raw and qcow2 images; and "iso" for ISO images
vm_disk_0_file_format: <string>       # File format for imported disk images (e.g., "qcow2", "raw", "iso")
vm_disk_0_interface: "virtio0"
vm_disk_0_mount_as_cdrom: <bool>
vm_network_mac_address: ""            # Optional propertu to specify a MAC Address as XX:XX:XX:XX:XX:XX, usefull to redeploy with DHCP reservations

# System Configuration
vm_os_type: "<string>"                # OS type use l26 for Linux Kernels 2.6-6x
vm_bios_type: "<string>"              # Use ovmf for UEFI or seabios otherwise
vm_qemu_agent_enabled: <bool>         # Whether the QEMU agent is available on the VM
vm_generate_ssl_certificate: true     # Optional; generate a certificate and key locally, defaults to false

# User Accounts
vm_setup_cloud_init: <bool>           # Set to true if the VM being deployed supports configuration with a Cloud Init drive
vm_root_user: "root"                  # User account of the root user. Used when Cloud Init is enabled
vm_root_password: "{{ <service>_vm_root_password | default('') }}" # Optional; set the value in secrets.yml
vm_default_user: "<string>"           # User account. Used when Cloud Init is enabled
vm_default_user_group: "<string>"     # Group for the user account. Used when Cloud Init is enabled
vm_default_user_password: "{{ <service>_vm_default_user_password | default('') }}" # Optional; set the value in secrets.yml if needed
vm_default_user_home_path: "/var/lib/{{ vm_default_user }}" # Home path for the user account. Used when Cloud Init is enabled

```

VM certificates are installed and tested manually. Existing pairs are reused; incomplete pairs stop deployment without being overwritten.

### Important Considerations ⚠️

- For `vm_storage_size`, using a value lower than the virtual disk being imported will cause the deployment to fail, as Terraform will attempt to shrink the disk which is not supported
- The URL for `vm_disk_0_url` is downloaded locally to the tmp folder and then imported in Proxmox, this allows to quickly redeploy without having to redownload the image every time.
- No warning is given if storage is over allocated, you need to carefully manage your disks storage to avoid overallocation
- Addtional variables can be added as needed to the template to be used in the setup file.

## A Setup file

Create a new setup file at `proxmox/ansible/playbooks/vms/myExampleService-setup.yml`. The path and the _-setup.yml_ suffix are required, as this is the expected format on the _deploy-container_ function.

There is practically no standard code for the ansible playbook, you would write your playbook that deploys and configures the services that you need, as you would on any other computer, normally following the regular install instructions from the service provider, for the OS selected on the _container_template_ variable, should work.

The recommended approach, when deploying a VM that uses an ISO image and requires manually installation, is to have an initial task that prints instructions on the screen for all the manual work needed and pauses the play until the user presses enter, at which point the manual steps should be completed and the automation can continue.

<!--
Just be sure to include the following play at end of the playbook, to ensure that the Container's state after deployment matches the _container_start_ variable.

``` yml
# Stop Container
- name: Start/Stop container {{ container_id }} - {{ container_name }} as per settings
  hosts: <proxmox_host>
  become: yes
  tasks:
    - name: "Stopping container when requested"
      ansible.builtin.shell:
        cmd: pct stop {{ container_id }}
      when: not (container_start | default(false))

    - name: "Getting container status"
      ansible.builtin.command:
        cmd: pct status {{ container_id }}
      register: container_status

    - name: "Displaying container status"
      debug:
        msg: "Container {{ container_id }} status: {{ container_status.stdout }}"
```
-->

## Update the configuration files and execute the configuration script

- Add a new entry to `proxmox/configure-proxmox.yml`
- Update `proxmox/configure-proxmox.sh` as follows:
   - Add an `ifdeployMyExampleService` variable and parse the configuration yaml:
      ``` bash
     ifdeployMyExampleService=$(grep -E '^deployMyExampleService: yes' "$deploymentSettings")
      ```
   - Add a new block to the install script to deploy your VM
      ``` bash
      # Deploy the example VM using Ansible
      if [[ ! -z $ifdeployMyExampleService ]]; then
          deploy-vm "myExampleService" true || exit 1
      elif [[ ! $ifSkipSilently ]]; then
          echo -e "${YELLOW}Skipping example Virtual Machine deployment.${NC}"
      fi
      ```
      - The second parameter to `deploy-vm` is whether the setup is ran automatically after deploying the terraform template.

- Execute `configure-proxmox.sh` from a bash terminal

After the container is deployed with Terraform, to set it up, the following ansible parameters are passed
``` bash
-i "./ansible/inventories/pve1-inventory.ini" \
-i "./ansible/inventories/nas-inventory.ini" \
-i "./ansible/inventories/nginx-inventory.ini" \
-i "./ansible/inventories/vms/$vm_name-inventory.ini" \
-e "@./ansible/variables/source-code-variables.yml" \
-e "@./ansible/variables/proxmox-infrastructure.yml" \
-e "@./ansible/variables/nas-infrastructure.yml" \
-e "@./ansible/variables/public-domain.yml" \
-e "@./ansible/variables/containers/nginx-variables.yml" \
-e "@./ansible/variables/vms/$vm_name-variables.yml" \
ansible/playbooks/vms/$vm_name-setup.yml; then
```

See that each setup, in addition to the container variables will automatically receive inventories and variables for the proxmox host, NAS and proxy services. This allows you to integrate your service with any of these other services, e.j. automatically setting up an S3 storage in the NAS for a service that requires it, or adding new services to the network proxy.

## 🔄 Template System

The system uses Jinja2 templates to generate Terraform configuration dynamically.

### Using the templates

The templates are automatically imported by the `install-virtual-machine.yml` playbook with these tasks:
``` yml
- name: Generating infrastructure terraform .tfvars file
  template:
    src: "{{ variable_templates_dir }}/proxmox-infrastructure.tfvars.j2"
    dest: "{{ terraform_templates_vms_dir }}/variables/proxmox-infrastructure-variables.tfvars"
    backup: no
  delegate_to: localhost

- name: Generating VM-specific terraform .tfvars file
  template:
    src: "{{ variable_templates_dir }}/virtual-machine-config.tfvars.j2"
    dest: "{{ terraform_templates_vms_dir }}/variables/vm-{{ vm_type }}-variables.tfvars"
    backup: no
  delegate_to: localhost
```

And this is the container's template (`templates/container-config.tfvars.j2`)
``` twig
# {{ vm_type | title }} Virtual Machine Configuration
# Generated by Ansible on {{ ansible_date_time.iso8601 }}
# This file contains settings specific to the {{ vm_type }} Virtual machine

# VM Identity
vm_id                    = {{ vm_id }}
vm_hostname              = "{{ vm_hostname }}"
vm_description           = "{{ vm_description }}"

# VM Settings
vm_os_type               = "{{ vm_os_type | lower }}"
vm_bios_type             = "{{ vm_bios_type | lower }}"
vm_onboot                = {{ vm_onboot | lower }}
vm_start                 = {{ vm_start | lower }}
vm_qemu_agent_enabled    = {{ vm_qemu_agent_enabled | lower }}
vm_startup_order         = {{ vm_startup_order }}
vm_startup_delay         = {{ vm_startup_delay }}
vm_storage               = "{{ vm_storage }}"
vm_storage_size          = "{{ vm_storage_size }}"

# VM Hardware
vm_memory_total          = {{ vm_memory_total }}
vm_memory_floating       = {{ vm_memory_swap }}
vm_cores                 = {{ vm_cores }}
vm_disk_0_interface      = "{{ vm_disk_0_interface | lower }}"
vm_disk_0_img_path       = "{{ vm_disk_0_img_path }}"
vm_disk_0_mount_as_cdrom = {{ vm_disk_0_mount_as_cdrom | lower}}
vm_disk_0_content_type   = "{{ vm_disk_0_content_type | lower }}"
vm_disk_0_file_format    = "{{ vm_disk_0_file_format | lower }}"
vm_vga_type              = "{% if vm_vga_type is defined %}{{ vm_vga_type | lower }}{% else %}std{% endif %}"
vm_network_mac_address   = {% if vm_network_mac_address is defined %}"{{ vm_network_mac_address | lower }}"{% else %}null{% endif +%}

{% if network_gateway is defined %}
# VM Networking
network_gateway          = "{{ network_gateway }}"

{% endif %}
{% if vm_setup_cloud_init is defined and vm_setup_cloud_init %}
# VM Default Account
vm_setup_cloud_init      = {{ vm_setup_cloud_init | lower }}
vm_root_user             = "{{ vm_root_user }}"
vm_root_password         = "{{ vm_root_password }}"
vm_root_ssh_key_path     = "{{ ssh_keys_dir }}/{{ vm_type }}_id_ed25519.pub"

{% endif %}
```