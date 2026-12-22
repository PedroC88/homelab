# nginx

## 🎯 Overview

Nginx is a containerized reverse proxy and traffic routing layer that fronts internal and public homelab services with centralized request handling and virtual host control. URL: https://nginx.org/

## 🚀 Deployment

### Service

- Set `enabled: yes` for `nginx` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: nginx, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/nginx-variables.yml`
- `ansible/playbooks/containers/nginx-setup.yml`

### Firewall
- Enable deploy_proxies_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_proxies_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/proxies.yml`

## Networking

```yml
- Source: "+ipset_services_domain"
  Protocol: "tcp"
  Port: "15001,15100"

- Source: "+ipset_services_monitor"
  Protocol: "tcp"
  Port: "15001,15100"
```

## Integrating with Nginx

To integrate a service with Nginx you need to deploy the integration with your service's playbook. In addition, if firewalls are enabled, you must update the nginx firewall yaml to allow connectivity on the new incoming ports.

Nginx listens over HTTP by default. Services that generate an Nginx certificate
can opt in to HTTPS by setting `nginx_ssl_enabled: true` in their proxy play.

### Containers

Add the following play to your container:
``` yaml
- name: Configure Proxy
  hosts: nginx
  vars:
    ansible_user: root                                 # User account for the play execution on Nginx
    service_name: "{{ container_name }}"               # Service name being added to Nginx
    service_port: "{{ container_id }}01"               # Port to listen on the Proxy and forward requests to on the target service
    service_container_id: "{{ public_domain_tunnel_container_id }}" # Port where requests come from to update the real ip header, should be the tunnel if one is being used
    domain_name: "{{ domain_name_corredorescharter }}" # Public domain name if needed
    origin_protocol: "http"
    proxy_user: "{{ nginx_proxy_user }}"               # SHOULD'T BE HARD-CODED BUT CONTAINER_USER REFERENCES THE CURRENT CONTAINER USER, NOT THE USER ON THE NGINX HOST
    proxy_user_group: "{{ nginx_proxy_user_group }}"   # SHOULD'T BE HARD-CODED BUT CONTAINER_USER REFERENCES THE CURRENT CONTAINER USER, NOT THE USER ON THE NGINX HOST
  tasks:
    - name: Include Nginx server configuration tasks
      ansible.builtin.include_tasks: templates/nginx-server-add.yml
```
