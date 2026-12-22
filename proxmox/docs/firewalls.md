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

An overlay extension may add `ansible/variables/deploy-firewall-extension.yml`
for its flags, `ansible/playbooks/proxmox/deploy-firewall-extension-pre.yml`
for preparation before base rules, and task files in
`ansible/playbooks/proxmox/firewalls-extension/`. Extension tasks run in filename
order after the base rules. Each file or directory is optional. Reuse shared
tasks through `{{ playbook_dir }}/firewalls/`.

The preparation tasks may define `extension_proxy_ports`,
`extension_nas_console_ports`, `extension_nas_monitor_ports`, and
`extension_nas_rules` to add cross-service permissions to the base proxy and
NAS firewalls before their policies are applied. The rule template accepts
`firewall_extra_rules` in addition to `firewall_rules`.

### Initial Setup

1. In `configure-proxmox.yml` set _deployFirewalls_ to _yes_. This can be permamently set to _yes_ but causes a lot of skipped output if firewalls are not being deployed. This is an overall control flag to determine if the `deploy-firewall.yml` playbook is executed at all, but that script has it's own control variables to determine which firewalls will be deployed
2. In `deploy-firewall.yml`, enable `deploy_proxmox_firewall` and any other service firewall you wish to deploy
3. _deploy_proxmox_firewall_ controls whether [99_proxmox.yml](../ansible/playbooks/proxmox/firewalls/99_proxmox.yml) is executed. This playbook creates:
   - A _local_network_ alias and sets it to proxmox ip. Needed to disable Proxmox's default behavior of allowing any device on the same vnet to access the UI
   - An _ipset_control_devices_ ip set to define the devices that can access the Proxmox UI
   - An _ipset_home_network_ IP set containing the configured Proxmox subnet (currently `192.168.4.0/24`) and `192.168.6.0/24` for service firewall rules.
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

### Migrating from the home network alias

Create `ipset_home_network` with `192.168.4.0/24` and `192.168.6.0/24` before changing any service rules. Update existing
`home_network` alias references to `+ipset_home_network` for NAS SMB, Pi-hole
DNS (TCP and UDP), Plex, and any other manually managed rules. Verify the
updated rules, then remove the old `home_network` alias only after no rules
reference it. The playbook leaves the old alias in place for this transition.

If `ipset_home_network` already exists, add any missing subnet and remove
members other than those two; the datacenter firewall playbook also reconciles
the set when run.

The MikroTik VLAN firewall must also permit traffic between VLANs; membership
in the Proxmox IP set does not override router rules.

### Inbound access by firewall

The table describes configured Proxmox rules, not guarantees of end-to-end
connectivity. All guest policies using the shared template also allow TCP 22
from `ipset_control_devices`. Unless stated otherwise, ports below are TCP.
The control set is `192.168.4.0/24`; the home set contains both
`192.168.4.0/24` and `192.168.6.0/24`. Control devices therefore receive all
home network access in addition to their control-only access.
Other sets represent the corresponding services, not whole subnets. Rules
without a source apply to all sources, including both networks. Ports are based
on the current service variables.

Service addresses in `192.168.4.0/24` also belong to the control set and
therefore receive control-device access, regardless of their service IP set.

| Firewall | Access beyond shared SSH |
| --- | --- |
| Proxmox host 99 | Control: 22 and 8006. |
| TrueNAS VM 100 | Control: 443, 445; home: 445; `ipset_services_monitor`: 443. Extensions may add ports and rules. |
| PBS 101 | Control and `ipset_services_monitor`: 8007. |
| Grafana/Prometheus 102 | Control: 3000, 9090. |
| Nginx proxy 103 | `ipset_services_domain` and `ipset_services_monitor`: 11401, 11700. Extensions may add ports. |
| Cloudflare 104 | No additional inbound rules. |
| Pi-hole 105 | Control: 443 and DNS 53 TCP/UDP; home: DNS 53 TCP/UDP; `ipset_services_monitor`: 443. |
| Tailscale 107 | Any IPv4 source: UDP 41641. |
| OpenRGB 108 | Control: 6742; `ipset_services_monitor`: 5742. |
| Services monitor 109 | Control: 3000. |
| Home Assistant VM 110 | Control and `ipset_services_monitor`: 8123; any source: UDP 1900, 5353, 5540 and IGMP. |
| Plex 111 | Control and home: 32400. |
| Torrents 112 | Control: 8443; any IPv4 source: 23902 TCP/UDP. |
| Arr 113 | Control: 11300, 11301, 11350. |
| Paperless 114 | Control, `ipset_services_proxy`, `ipset_services_monitor`, and `ipset_services_n8n`: 11401. |
| n8n 115 | Control, `ipset_services_proxy`, and `ipset_services_monitor`: 11501. |
| Firefly 117 | Control, `ipset_services_proxy`, `ipset_services_monitor`, and `ipset_services_firefly_integrator`: 11700. |
| AI 118 | Control and `ipset_services_firefly_integrator`: 11800. |
| Firefly integrator 119 | Control: 11900. |

### Important Considerations

- _ipset_control_devices_ contains the configured Proxmox subnet, currently `192.168.4.0/24`; _ipset_home_network_ contains that subnet and `192.168.6.0/24`.
- The control-device setup adds the configured subnet but does not remove any pre-existing members; review that IP set manually for unexpected entries.
- It's highly recommended to always deploy the firewalls for any enabled service, otherwise the virtual resource is wide open to any incoming connection (from a network perspective)
- Some services modify other services (e.g. a new website on a specific port might require a new port on the proxy firewall). Always deploy a service rules from the service's script, updating resources from other scripts makes maintenance harder.
- For VMs, enable the firewall on every network interface in Proxmox before deploying the VM policy; deployment stops if an interface is not enabled.
- Port variables for externally or manually configured services must match their actual listening ports. Changing a firewall variable alone does not reconfigure such a service; deploy the service and its firewall together when applicable.
- Service IP sets add the configured service address but do not remove old entries. If a resource ID changes, review its IP set and remove obsolete addresses manually. The home network IP set is reconciled separately.
- Avoid passing `container_id` as an Ansible extra variable to the firewall playbook: extra variables override the per-service ID used to resolve derived ports.