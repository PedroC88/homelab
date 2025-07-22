# Changelog

All notable changes to the Proxmox Infrastructure Management project.

## [2025.07.21] - Latest Updates

### 🔧 SSH and SSL Certificate Management
#### Fixed
- **SSH parameter handling in SSL certificate installation**: Resolved variable expansion issues when SSH keys are optional
- **Conditional SSH key usage**: Proper handling of scenarios with and without SSH key files
- **Variable expansion errors**: Fixed "invalid option" errors in SSH commands

#### Improved
- **Error resilience**: Better error handling and recovery mechanisms in SSL installation
- **Conditional execution**: Clean separation of SSH key and non-SSH key code paths
- **Parameter validation**: Enhanced validation of optional parameters

### 🐳 Container Management
#### Added
- **Idmap configuration**: Automatic user namespace mapping for unprivileged containers
- **Permission correction**: Filesystem ownership fixes after idmap changes
- **Start sequence control**: Containers created stopped, configured, then optionally started
- **SSH automation**: Automated SSH server setup and key deployment in containers

#### Fixed
- **Permission issues**: Resolved filesystem permission problems after idmap configuration
- **Container startup**: Proper sequencing to prevent permission conflicts
- **Duplicate idmap entries**: Cleanup of existing entries before adding new ones

#### Improved
- **Security isolation**: Each container gets unique 65536 UID/GID range
- **User management**: Automated user creation with sudo privileges
- **Service automation**: Automated service installation and configuration

### 🚀 Service Configuration
#### Added
- **qBittorrent-nox setup**: Complete automation for torrents container
- **License acceptance**: Automated handling with timeout mechanisms
- **Service management**: Systemd service configuration and startup

#### Improved
- **Error handling**: Robust timeout and retry mechanisms
- **User separation**: Services run as dedicated non-root users
- **Logging**: Enhanced service status monitoring and debugging

### 📖 Documentation
#### Updated
- **Complete documentation refresh**: All README files updated with recent changes
- **Troubleshooting sections**: Enhanced with container-specific debugging information
- **Architecture documentation**: Updated flow diagrams and process descriptions
- **Code examples**: Updated with current configurations and best practices

## Previous Versions

### Container Infrastructure
- Initial Terraform configuration for LXC containers
- Ansible playbook automation for deployment
- Basic SSL certificate and SSH key management
- Template-based configuration generation

### Core Features
- Proxmox API integration
- Infrastructure as Code implementation
- Service-specific configurations (Plex)
- Automated deployment pipelines

## Breaking Changes

### [2025.07.21]
- **Container startup behavior**: Containers now created in stopped state by default for configuration
- **Idmap configuration**: Automatic idmap setup may affect existing containers
- **SSH key handling**: SSL certificate installation now properly handles optional SSH keys

## Migration Guide

### Existing Containers
If you have existing containers that need idmap configuration:

1. **Stop the container**:
   ```bash
   pct stop {container_id}
   ```

2. **Configure idmap**:
   ```bash
   sed -i '/^lxc\.idmap/d' /etc/pve/lxc/{container_id}.conf
   echo "lxc.idmap = u 0 {container_id}00000 65536" >> /etc/pve/lxc/{container_id}.conf
   echo "lxc.idmap = g 0 {container_id}00000 65536" >> /etc/pve/lxc/{container_id}.conf
   ```

3. **Fix filesystem ownership**:
   ```bash
   chown -R {container_id}00000:{container_id}00000 /var/lib/lxc/{container_id}/rootfs/
   ```

4. **Start the container**:
   ```bash
   pct start {container_id}
   ```

### SSL Certificate Installation
No migration needed - the improvements are backward compatible and fix existing issues.

## Known Issues

### Resolved
- ❌ SSH parameter expansion errors in SSL certificate installation
- ❌ Container permission issues after idmap changes
- ❌ Service startup failures due to permission problems

### Active
- ⚠️ Large container filesystem ownership changes can take time
- ⚠️ Network connectivity issues may affect template downloads

## Contributors

- Infrastructure automation and container management improvements
- SSH and SSL certificate handling enhancements
- Service configuration and automation
- Documentation updates and maintenance

## Technical Debt

### Addressed
- SSH parameter handling inconsistencies
- Container permission management complexity
- Documentation gaps and outdated information

### Remaining
- Template management could be more flexible
- Service configuration could be more modular
- Error recovery mechanisms could be enhanced

---

For detailed information about specific changes, see the individual README files and commit history.
