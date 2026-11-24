# Firewalls Deployment Overview

The usage of in-virtual-resource firewalls is discouraged though not forbidden. You are free to setup in-service firewalls such as UFW or any other, but it makes managing them a lot harder, since you no longer have a single point of configuration as the recommended approach allows, through the Proxmox UI and API.

## 🎯 Purpose

The Ansible configuration serves as the control layer that:

- **Reduce attacks surface area** by limiting the open ports on each service to those spefically needed
- **Enhance security** by controlling the network ranges or ip addresses that have access to each port
- **Simplify the security deployment** by automatically creating groups for home_network, control_devices, and individual services

## 📁 Directory Structure

```
proxmox
├── configure-proxmox.yml             # Config file to enable or disable deployed resources
└── ansible/
    └── playbooks/                    # Automation playbooks
        └── proxmox/                  # Proxmox server configuration
            ├── deploy-firewall.yml   # Main script to deploy all firewalls
            └── firewalls/            # Individual services' firewalls
                └── template.yml      # Shared templates for all individual services' initial config
```

## 🚀 Deploying the Firewall

Service policies load IDs and ports from the corresponding files in `ansible/variables/containers/` or `ansible/variables/vms/`. Policies that permit access to another service's ports load those values from that service's variables. The legacy Pi-hole and Tailscale policies have no matching variable files and remain manually configured.

### Initial Setup

1. In `configure-proxmox.yml` set _deployFirewalls_ to _yes_. This can be permamently set to _yes_ but causes a lot of skipped output if firewalls are not being deployed. This is an overall control flag to determine if the `deploy-firewall.yml` playbook is executed at all, but that script has it's own control variables to determine which firewalls will be deployed
2. In `deploy-firewall.yml`, enable `deploy_proxmox_firewall` and any other service firewall you wish to deploy
3. _deploy_proxmox_firewall_ controls whether [99_proxmox.yml](../ansible/playbooks/proxmox/firewalls/99_proxmox.yml) is executed. This playbook creates:
   - A _local_network_ alias and sets it to proxmox ip. Needed to disable Proxmox's default behavior of allowing any device on the same vnet to access the UI
   - An _ipset_control_devices_ ip set to define the devices that can access the Proxmox UI
   - A _home_network_ alias to define all devices that make up the home network so they can be referenced in services firewalls'.
   - Two rules to only allow access to the server from _ip_set_control_devices_ on ports 22 and 8006
4. The other variables control which firewalls under _firewalls/_ will be deployed. The all rely on `template.yml`, to
   - open port 22 to _ip_control_devices_
   - deploys the individual rules listed on the playbook
   - drop everything else

A generic container firewall script follows this pattern:
```yml
- name: Loading the service firewall configuration
  ansible.builtin.include_tasks: variables/load.yml
  when: <deploy_myExampleService_firewall>
  vars:
    firewall_variables_file: containers/<service>-variables.yml

- name: Running the service firewall template
  ansible.builtin.include_tasks: template.yml
  when: <deploy_myExampleService_firewall>
  vars:
    container_id: "{{ firewall_resource_id }}"
    container_name: "{{ firewall_config.container_name }}"
    firewall_ipset_name: <new_ip_set_for_the_service_group> # A new ip set will be created for the service (to be available in other firewalls)
    firewall_rules:
      - source: "<incoming_range>" # Use +set_name for ip sets; or alias names directly
        proto: <protocol>          # TCP or UDP (or others), only one is supported per rule
        dports: "{{ firewall_config.service_port }}"
        action: ACCEPT             # ACCEPT / DROP
        log: info                  # Log level
        comment: <string>          # Optional. Comment for the rule
```

You can add as many rules as supported by Proxmox

### Important Considerations

- _ip_set_control_devices_ and _home_network_ currently have the same values, I created them separately to support vlan segmentation if the environment supports it.
- It's highly recommended to always deploy the firewalls for any enabled service, otherwise the virtual resource is wide open to any incoming connection (from a network perspective)
- Some services modify other services (e.g. a new website on a specific port might require a new port on the proxy firewall). Always deploy a service rules from the service's script, updating resources from other scripts makes maintenance harder.
- For VMs, enable the firewall on every network interface in Proxmox before deploying the VM policy; deployment stops if an interface is not enabled.
- Port variables for externally or manually configured services must match their actual listening ports. Changing a firewall variable alone does not reconfigure such a service; deploy the service and its firewall together when applicable.
- IP sets add the configured service address but do not remove old entries. If a resource ID changes, review its IP set and remove obsolete addresses manually.
- Avoid passing `container_id` as an Ansible extra variable to the firewall playbook: extra variables override the per-service ID used to resolve derived ports.