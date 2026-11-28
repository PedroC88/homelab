# MikroTik Configuration

This directory contains the Ansible automation for configuring a MikroTik RouterOS device. The deployment validates the router interface layout, creates bridges and DHCP networks, enables DHCP on WAN interfaces, and manages a dedicated management interface.

## ⚠️ Configuration Impact

Review the configuration carefully before the first run:

- Static bridge ports are removed and the existing bridges are recreated.
- Physical interfaces not listed as WAN, bridge, or management interfaces are disabled.
- IP services not listed in `mikrotik_0_ip_services` are disabled, and listed services are enabled.
- Non-management DHCP servers, DHCP networks, IP pools, and pool chains are planned and removed.
- The automation requires each configured WAN, bridge, and management interface to be unique and physically distinct.
- Management access must remain on an interface that is not a bridge port.

There is no full configuration backup or router reset in this automation. Perform and verify your own RouterOS backup before deployment.

## Initial Factory Reset and Management Setup

Complete these steps before the first automated configuration run. They assume the default values in [ansible/variables/mikrotik-variables.yml](ansible/variables/mikrotik-variables.yml) and [ansible/variables/configure-mikrotik-variables.yml](ansible/variables/configure-mikrotik-variables.yml).

1. Create a RouterOS backup if the device already contains configuration you need.
2. Connect by physical cable and open WinBox or the RouterOS terminal.
3. Factory reset the router with no default configuration:

   ```routeros
   /system reset-configuration no-defaults=yes
   ```

   Confirm the reset when prompted. The router will reboot and erase all existing configuration.

4. Connect the workstation to a `ether5` and set its address to `192.168.88.10/24`. Do not add a gateway unless it is required for an external connection.
5. Open a RouterOS terminal and enable the management interface:

   ```routeros
   /interface ethernet set ether5 disabled=no
   ```

6. Configure management networking manually, using the values in [ansible/variables/configure-mikrotik-variables.yml](ansible/variables/configure-mikrotik-variables.yml):

   1. Assign the management IP address to `ether5` (the example uses the default `192.168.88.1/24`):

      ```routeros
      /ip address add address=192.168.88.1/24 interface=ether5
      ```

   2. Create a DHCP pool, server, and network entry for the management subnet, with the server attached to `ether5`. Adjust the pool range to match your subnet and keep it clear of statically assigned addresses:

      ```routeros
      /ip pool add name=management-pool ranges=192.168.88.100-192.168.88.200
      /ip dhcp-server add name=management-dhcp interface=ether5 address-pool=management-pool disabled=no
      /ip dhcp-server network add address=192.168.88.0/24 gateway=192.168.88.1
      ```

   3. Verify that the workstation can reach `192.168.88.1` before continuing.

7. Confirm that RouterOS SSH is enabled and that you can authenticate to the router through WinBox or SSH. The automation later creates `mikrotik_0_id_ed25519` and requires you to install the public key for the configured management user.

For a model or cabling layout that does not use `ether5`, choose a different management port and update `management_0_interfaces`, the WAN and bridge port lists, and the router address if necessary.

## Prerequisites

- A Linux workstation with Bash and Ansible installed.
- SSH access to the router for the initial management setup.
- A `community.routeros` Ansible collection, installed through `requirements.yml`.
- Physical interface names that match the router model.
- The management interface configured with network access to the workstation.

Install the required collection when `installDependencies` is enabled:

```bash
cd network/mikrotik/
ansible-galaxy install -r requirements.yml
```

## Configuration

### Deployment Control

Configure [configure-mikrotik.yml](configure-mikrotik.yml):

```yaml
skipSilently: yes
installDependencies: no
configureMikrotik: yes
```

- `skipSilently` hides messages for disabled deployment steps.
- `installDependencies` runs `ansible-galaxy install -r requirements.yml`.
- `configureMikrotik` runs the MikroTik playbook.

### Router Access

Configure [ansible/variables/mikrotik-variables.yml](ansible/variables/mikrotik-variables.yml):

```yaml
mikrotik_0_host_ip: 192.168.88.1
mikrotik_0_username: ansible
```

`mikrotik_0_host_ip` is the address used for SSH and `mikrotik_0_username` is the RouterOS management account.
Specify the account name without a terminal suffix. Ansible appends `+cet512w` to the SSH login to select RouterOS terminal behavior and a wider command line; the RouterOS account and public key still use the unsuffixed name. See the [RouterOS collection SSH guide](https://docs.ansible.com/projects/ansible/latest/collections/community/routeros/docsite/ssh-guide.html).

### Network Settings

Configure [ansible/variables/configure-mikrotik-variables.yml](ansible/variables/configure-mikrotik-variables.yml).

The management interface is separate from WAN and bridge interfaces:

```yaml
management_0_interfaces:
- interface: ether5
  description: Management interface 0
  ip_address: 192.168.88.1/24
  network: 192.168.88.0
  default_gateway: 192.168.88.1
```

WAN interfaces receive DHCP clients:

```yaml
mikrotik_0_wan_interfaces:
- ether1
```

DNS servers are assigned to all configured DHCP network entries:

```yaml
mikrotik_0_dns_servers:
- 192.168.4.105
- 10.0.0.1
```

Only IP services listed in `mikrotik_0_ip_services` remain enabled:

```yaml
mikrotik_0_ip_services:
- winbox
- www
- ssh
```

Each bridge entry creates a RouterOS bridge, assigns its ports, and creates an address, pool, DHCP network, and DHCP server:

```yaml
mikrotik_0_bridges:
- name: general
  ports:
  - ether6
  - ether7
  dhcp_server:
    interface: general
    lease_time: 1h
    network: 192.168.4.0/24
    address_pools:
      - 192.168.4.10-192.168.4.99
    default_gateway: 192.168.4.1
```

Bridge names, bridge ports, WAN interfaces, and management interfaces must not overlap. The playbook verifies that every configured interface exists on the router before changing bridge or DHCP settings.

## Running the Deployment

Run the script from this directory because it uses relative paths:

```bash
cd network/mikrotik/
./configure-mikrotik.sh
```

The script:

1. Loads the repository global helpers and creates the local temporary directory.
2. Regenerates the source-code variables used by Ansible.
3. Optionally installs `community.routeros`.
4. Runs `ansible/playbooks/configure-mikrotik.yml`.

## First-Run SSH Key Setup

On the first run, the bootstrap play creates:

```text
tmp/ssh_keys/mikrotik_0_id_ed25519
tmp/ssh_keys/mikrotik_0_id_ed25519.pub
```

The script also generates `ansible/inventories/mikrotik-inventory.ini` from the router variables. Before continuing past the pause:

1. Connect to the router with WinBox or another RouterOS management tool.
2. Upload the `.pub` file through `Files`.
3. Create the configured management user, if it does not already exist.
4. Import the uploaded key under `System > Users > SSH Keys`.
5. Confirm the key is assigned to the management user.
6. Return to the terminal and press Enter.

The bootstrap play creates the key and prints the exact IP, username, key path, and public-key path.

### SSH Host Key Mismatch After a Reset

The router's SSH host key identifies the router; it is separate from the management user's SSH key. A factory reset or replacing a device at the same address may change the host key. A mismatch can also indicate that you are connecting to the wrong device or that the connection is being intercepted. Do not disable host-key checking or remove the old key until you have verified the router's identity.

1. On the router, using a trusted local connection such as WinBox, check its host-key fingerprint (on RouterOS versions that display it):

   ```routeros
   /ip ssh print
   ```

   Note the `host-key-fingerprint`. If it is not shown, verify the host key by another trusted method before proceeding.
2. On the workstation, inspect the existing entry for the configured router IP:

   ```bash
   ssh-keygen -F 192.168.88.1
   ```

3. If you have confirmed the router and expect the old key to have changed, remove the stale entry from the workstation's default known-hosts file:

   ```bash
   ssh-keygen -R 192.168.88.1
   ```

   Replace the IP in these commands with `mikrotik_0_host_ip` if it differs. If you use a custom known-hosts file or a non-default SSH port, use the appropriate `ssh-keygen` options and host identifier.
4. After importing the management public key on the reset router, connect from the workstation and compare the fingerprint in the SSH prompt with the fingerprint obtained directly from the router. Accept it only if they match:

   ```bash
   ssh -i ../../tmp/ssh_keys/mikrotik_0_id_ed25519 ansible@192.168.88.1
   ```

   This example runs from `network/mikrotik/`; substitute your management username and IP. Once the verified host key is saved, exit SSH and rerun `./configure-mikrotik.sh`.

The `ansible-pylibssh not installed, falling back to paramiko` warning indicates a transport fallback; it is not the host-key mismatch itself.

## What the Playbook Configures

The playbook is organized into these phases:

- Generates the inventory and management SSH key.
- Preflights the configured WAN, bridge, and management interfaces.
- Plans existing DHCP servers, pools, networks, and addresses.
- Removes static bridge ports and recreates configured bridges.
- Enables WAN and bridge interfaces.
- Disables physical Ethernet interfaces not included in the configuration.
- Enables a DHCP client on each WAN interface.
- Removes non-management DHCP servers and networks.
- Recreates configured bridge addresses, address pools, DHCP networks, and DHCP servers.

The DHCP planner preserves the management DHCP chain and removes configuration that is not present in the desired bridge configuration.

## Testing

Run the DHCP planning unit tests and the RouterOS result-condition checks from this directory:

```bash
python3 -m unittest tests/test_dhcp_plan.py
ansible-playbook -i localhost, tests/test-routeros-result.yml
```

These tests cover DHCP planning edge cases and verify that connection failures and missing RouterOS success markers are reported as failures.

## Generated Files

The deployment writes or updates:

```text
ansible/inventories/mikrotik-inventory.ini
ansible/variables/source-code-variables.yml
tmp/ssh_keys/mikrotik_0_id_ed25519
tmp/ssh_keys/mikrotik_0_id_ed25519.pub
```

Keep private SSH keys out of source control.
