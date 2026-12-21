# Overview

Containers are the preferred way of running any services in this project since they are more lightweight than regular VMs, however, the tradeoffs on security are real, and some services are so dependent on the Kernel that they can't even be (practically) ran as containers, for those instances only we would VMs.

# Setting up a new container

Assuming we want deploy a new service called myExampleService, you essentially need 3 things to set up and deploy a new container

## A variables file

Create a new variables file at `proxmox/ansible/variables/containers/myExampleService-variables.yml`. The path and the _-variables.yml_ suffix are required, as this is the expected format on the _deploy-container_ function.

A tipical variables file for containers looks like this:

```yml
# LXC Container Details
container_type: "lxc"                                  # There was an effort to also support oidc containers but it was abandoned, lxc is the only supported type
container_id: <int>                                    # An id for the container, which will also be the last octect of the container's IPv4 address
container_name: "myExampleService"                     # It can be any name, but it's encouraged to use the same name as the file name, for consistency
container_hostname: "myExampleService.local"           # It can be any hostname, but it's encouraged to use the same as "name" + .local for consistency
container_description: "My example service container"  # A description for the container, this will be displayed on the container's summary tab on Proxmox
container_memory: <int>                                # Total amount of RAM in MB to be directly assigned to the container
container_swap: <int>                                  # Additional RAM as SWAP in MB for the container (total RAM = MEMORY + SWAP)
container_cores: <int>                                 # Total cores count to be assigned to the container
container_unprivileged: <bool>                         # Whether the container is priviledged or unprivileded (: true is recommended, see more details below)
container_nesting: <bool>                              # Whether to enable nesting on the container (: true is recommended)
container_onboot: <bool>                               # Whether the container starts automatically on server boot
container_start: <bool>                                # Whether the container is started immediately after deployment
container_storage: "lvm-local"                         # Storage Pool where the container disks will be deployed
container_storage_size: <int>                          # Disk size in GB for the container
container_template: "debian-13-standard_13.1-2_amd64.tar.zst" # Name of the template to be used for the container (must be available in your Proxmox instance for download)
container_mac_address: ""                              # Optional property to specify a MAC Address as XX:XX:XX:XX:XX:XX, useful to redeploy with DHCP reservations

# Container-Specific Configuration
container_default_user_group: "myExampleService"       # Name of the default group for the serice account
container_default_user: "myExampleService"             # Name of the service account
container_default_user_home_path: "/var/lib/{{ container_default_user }}" # Home path for the service account
container_default_install_root_ca: false               # Optional; Installs the root CA independently of leaf certificate generation.
site_ssl_certificates:                                 # Optional; omit or set false when no certificate is needed
  - name: "{{ container_name }}"
    ip_address: "{{ proxmox_network_subnet }}.{{ container_id }}"
    install_in_container: true
```

Use `dns_names` instead of `ip_address` for FQDN certificates. Set
`install_in_container: true` to deploy a certificate to the container's `.ssl`
directory; otherwise the service setup handles deployment.

### Important Considerations ⚠️

- No warning is given if storage is over allocated, you need to carefully manage your disks storage to avoid overallocation
- Setting _unpriviledged_ to `false` carries security risks that you should understand before doing so, see [Proxmox documentation](https://pve.proxmox.com/pve-docs/chapter-pct.html#pct_general) for more details.
- Container users and groups are mapped to the host as `container_id + 00000`. For example, for a container with id 101
   - Container uids and gids 0-999 map to host uids and gids 10100000...10100999
   - root is id 0, so it maps to host 10100000
- Because of this, even with unpriviledged containers, you can manage the access each account has on the host which helps with MOST scenarios (granted, not all).
- Setting _nesting_ to `false` will break applications like docker or other virtualized apps inside the container, and MAY break regular systemd features depending on the OS, you should fully understand the impact of disabling this for the target OS before doing so.
- Addtional variables can be added as needed to the template to be used in the setup file.

## A Setup file

Create a new setup file at `proxmox/ansible/playbooks/containers/myExampleService-setup.yml`. The path and the _-setup.yml_ suffix are required, as this is the expected format on the _deploy-container_ function.

There is practically no standard code for the ansible playbook, you would write your playbook that deploys and configures the services that you need, as you would on any other computer, normally following the regular install instructions from the service provider, for the OS selected on the _container_template_ variable, should work.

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

## Update the configuration files and execute the configuration script

- Add a new entry to `proxmox/configure-proxmox.yml`
- Update `proxmox/configure-proxmox.sh` as follows:
   - Add an `ifdeployMyExampleService` variable and parse the configuration yaml:
      ``` bash
     ifdeployMyExampleService=$(grep -E '^deployMyExampleService: yes' "$deploymentSettings")
      ```
   - Add a new block to the install script to deploy your container
      ``` bash
      # Deploy My Example Service using Ansible
      if [[ ! -z $ifdeployMyExampleService ]]; then
          deploy-container "myExampleService" || exit 1
      elif [[ ! $ifSkipSilently ]]; then
          echo -e "${YELLOW}Skipping My Example Template container deployment.${NC}"
      fi
      ```
- Execute `configure-proxmox.sh` from a bash terminal

After the container is deployed with Terraform, to set it up, the following ansible parameters are passed
``` bash
-i "./ansible/inventories/proxmox-inventory.ini" \
-i "./ansible/inventories/nas-inventory.ini" \
-i "./ansible/inventories/nginx-inventory.ini" \
-i "./ansible/inventories/monitor-inventory.ini" \
-i "./ansible/inventories/containers/$container_name-inventory.ini" \
-e "@./ansible/variables/source-code-variables.yml" \
-e "@./ansible/variables/proxmox-infrastructure.yml" \
-e "@./ansible/variables/nas-infrastructure.yml" \
-e "@./ansible/variables/public-domain.yml" \
-e "@./ansible/variables/containers/nginx-variables.yml" \
-e "@./ansible/variables/containers/monitor-variables.yml" \
-e "@./ansible/variables/containers/$container_name-variables.yml" \
ansible/playbooks/containers/${container_name}-setup.yml; then
```

See that each setup, in addition to the container variables will automatically receive inventories and variables for the proxmox host, NAS, proxy, monitor services and domain services. This allows you to integrate your service with any of these other services, e.j. automatically setting up an S3 storage in the NAS for a service that requires it, or deploying metrics and dashboards to the monitor service to also monitor your services, or integrating your service with domain services such as CloudFlare tunnels.

## 🔄 Template System

The system uses Jinja2 templates to generate Terraform configuration dynamically.

### Using the templates

The templates are automatically imported by the `deploy-container.yml` playbook with these tasks:
``` yml
- name: "Generating infrastructure terraform .tfvars file"
  template:
    src: "{{ variable_templates_dir }}/proxmox-infrastructure.tfvars.j2"
    dest: "{{ terraform_dir }}/{{ container_type }}/instances/{{ container_name }}/proxmox-infrastructure.tfvars"
    backup: no
  delegate_to: localhost

- name: "Generating container-specific terraform .tfvars file"
  template:
    src: "{{ variable_templates_dir }}/container-config.tfvars.j2"
    dest: "{{ terraform_dir }}/{{ container_type }}/instances/{{ container_name }}/{{ container_name }}.tfvars"
    backup: no
  delegate_to: localhost
```

And this is the container's template (`templates/container-config.tfvars.j2`)
``` twig
# {{ container_name | title }} Container Configuration
# Generated by Ansible on {{ ansible_date_time.iso8601 }}
# This file contains settings specific to the {{ container_name }} container

# Container Identity
container_id          = {{ container_id }}
container_hostname    = "{{ container_hostname }}"
container_description = "{{ container_description }}"
container_template    = "{{ container_template }}"

# Container Configuration
container_unprivileged = {{ container_unprivileged | lower }}
container_nesting      = {{ container_nesting | lower }}
container_onboot       = {{ container_onboot | lower }}
container_start        = {{ container_start | lower }}

# Container hardware
container_memory       = {{ container_memory }}
container_swap         = {% if container_swap is defined %} {{ container_swap }} {% else %} 0 {% endif +%}
container_cores        = {{ container_cores }}
container_storage      = "{{ container_storage }}"
container_storage_size = "{{ container_storage_size }}"

{% if container_network_gateway is defined or container_mac_address is defined %}
# Container Networking
{% endif %}
{% if container_network_gateway is defined %}
network_gateway = "{{ container_network_gateway }}"
{% endif %}

{% if container_mac_address is defined %}
container_mac_address = "{{ container_mac_address }}"
{% endif %}

{% if container_default_environment_variables is defined %}
#Container Environment Variables
environment_variables = {
{% for key, value in container_default_environment_variables.items() %}
    {{ key }} = "{{ value }}"
{% endfor %}
}
{% endif %}
```