# {ServiceName}

## 🎯 Overview

{ServiceName} is a {container/vm} {Brief service overview of what the service is for}

## 🚀 Deployment

### Service

- Set {enable-variable} in `configure-proxmox.yml`
   ``` yml
   {enableVariable}: yes
   ```

- {path to serviceName-variables.yml}
- {path to serviceName-setup.yml}

### Firewall
- Enable {control-variable} in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  {control-variable}
  ```
- {path to serviceName-firewall.yml}

## Networking

- {list of source + protocol + port that can connect to this service}