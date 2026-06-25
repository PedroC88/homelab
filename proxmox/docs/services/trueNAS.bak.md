### 🔄 TrueNAS Deployment Strategy

TrueNAS requires manual installation and configuration as they don't provide an unattended installer. Follow this two-phase deployment approach:

**Phase 1: TrueNAS Setup**
1. Configure `configure-proxmox.yml` with:
   ```yaml
   # ...: yes                               # Deploy everything before TrueNAS
   deployTrueNasVM: yes                     # Deploy TrueNAS VM
   deployProxmoxBackupServerContainer: no   # Skip all other services
   # ...: no
   ```
2. Run `./configure-proxmox.sh` to create the TrueNAS VM
3. **Manually install TrueNAS** using the Proxmox web interface
4. **Configure storage pools, datasets, shares and permissions** for your services using the TrueNAS web interface

**Pase 2: Setup other VMs (optional)**<br>
Regular VMs, such as Ubuntu or Debian, do not have unattended installers. If you'll be using any of these, be sure to also install it after (or together with) TrueNAS, before deploying dependent services.

**Phase 3: Services Deployment**
1. Update `configure-proxmox.yml` to enable desired services:
   ```yaml
   # ...: no                                # Skyp everything before TrueNAS
   deployTrueNasVM: no                      # Already deployed
   deployProxmoxBackupServerContainer: yes  # Now enable services
   # ...: yes
   ```
2. Run `./configure-proxmox.sh` again to deploy remaining services