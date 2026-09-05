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

A generic service update script must look like this:
``` yml
- name: Running container firewall template for 100
  ansible.builtin.include_tasks: template.yml
  when: deploy_nas_firewall
  vars:
    container_id: "100"
    firewall_ipset_name: ipset_services_nas
    firewall_rules:
      - source: "+ipset_control_devices"
        proto: tcp
        dports: "443,15101"
        action: ACCEPT
        log: info
      - source: "+ipset_charter_nextcloud"
        proto: tcp
        dports: "15102"
        action: ACCEPT
        log: info
      - source: "+ipset_services_monitor"
        proto: tcp
        dports: "443,15101,15102"
        action: ACCEPT
        log: info
      - source: "home_network"
        proto: tcp
        dports: "445" # SMB
        action: ACCEPT
        log: info
```

### Initial Setup

1. In `configure-proxmox.yml` set _deployFirewalls_ to _yes_. This can be permamently set to _yes_ but causes a lot of skipped output if firewalls are not being deployed. This is an overall control flag to determine if the `deploy-firewall.yml` playbook is executed at all, but that script has it's own control variables to determine which firewalls will be deployed
2. In `deploy-firewall.yml`, enable `deploy_proxmox_firewall` and any other service firewall you wish to deploy
3. _deploy_proxmox_firewall_ controls whether [proxmox.yml](../ansible/playbooks/proxmox/firewalls/proxmox.yml) playook is executed. This template creates:
   - A _local_network_ alias and sets it to proxmox ip. Needed to disable Proxmox's default behavior of allowing any device on the same vnet to access the UI
   - An _ipset_control_devices_ ip set to define the devices that can access the Proxmox UI
   - A _home_network_ alias to define all devices that make up the home network so they can be referenced in services firewalls'.
   - Two rules to only allow access to the server from _ip_set_control_devices_ on ports 22 and 8006
4. The other variables control which firewalls under _firewalls/_ will be deployed. The all rely on `template.yml`, to
   - open port 22 to _ip_control_devices_
   - deploys the individual rules listed on the playbook
   - drop everything else

A generic service firewall script must look like this:
```yml
- name: Running container firewall template for <container_id>
  ansible.builtin.include_tasks: template.yml
  when: <deploy_myExampleService_firewall>
  vars:
    container_id: "<container_id>"
    firewall_ipset_name: <new_ip_set_for_the_service_group> # A new ip set will be created for the service (to be available in other firewalls)
    firewall_rules:
      - source: "<incoming_range>" # Use +set_name for ip sets; or alias names directly
        proto: <protocol>          # TCP or UDP (or others), only one is supported per rule
        dports: "443,15101"        # Destination ports
        action: ACCEPT             # ACCEPT / DROP
        log: info                  # Log level
        comment: <string>          # Optional. Comment for the rule
```

You can add as many rules as supported by Proxmox

### Important Considerations

- _ip_set_control_devices_ and _home_network_ currently have the same values, I created them separately to support vlan segmentation if the environment supports it.
- It's highly recommended to always deploy the firewalls for any enabled service, otherwise the virtual resource is wide open to any incoming connection (from a network perspective)
- Some services modify other services (e.g. a new website on a specific port might require a new port on the proxy firewall). Always deploy a service rules from the service's script, updating resources from other scripts makes maintenance harder.