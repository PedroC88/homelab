# Firefly Integrator

The container hosts two services: **Email Finder** (below) and the [Firefly III integrator portal](https://github.com/PedroC88/firefly_iii_integrator), a Dockerized web app (installed with its `install.sh`, see `firefly_integrator_portal_install_url`) served over HTTP on port `11900` (`{{container_id}}00`).

## Email Finder

## 🎯 Overview

Email Finder is a containerized pipeline that reads card-notification emails (expenses and payments) from Gmail and Outlook and sends them to an AI agent (container `.118`) to extract the transaction data, and then post them in FireFly III (container `.117`). It uses [Himalaya](https://github.com/pimalaya/himalaya) to read mail and [Ortie](https://github.com/pimalaya/ortie) for OAuth tokens.

## 🚀 Deployment

### Service

- Set `enabled: yes` for `firefly_integrator` in the `deployments` list of `configure-proxmox.yml`
   ``` yml
   - { name: firefly_integrator, type: lxc, enabled: yes }
   ```

- `ansible/variables/containers/firefly_integrator-variables.yml`
- `ansible/playbooks/containers/firefly_integrator-setup.yml`

### Firewall
- Enable deploy_firefly_integrator_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_firefly_integrator_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/119_firefly_integrator.yml` (inbound 11900 from control devices)

## ⚙️ Configuration

Accounts are defined in `himalaya_email_accounts` (`firefly_integrator-variables.yml`). Each entry is one **card**: provider, email, expenses/payments filters, mailbox, AI model and agent port.

- Outlook searches must be ASCII only.
- Several cards can share the same email account (e.g. two Gmail cards on one address).

### ⚠️ Caveat: one email account per provider

Himalaya and Ortie are configured **per provider**, and the playbook uses only the first account found for each provider. Two *different* emails on the same provider (e.g. two Gmail addresses) are **not supported**.

## 🔐 Manual setup

The playbook pauses so you can authorize the accounts. The default container
user is `firefly_integrator`; use `container_default_user` if customized.

1. `su - firefly_integrator` (the dash is required to load the environment).
2. Run `ortie configure` for each account.
3. Edit `~/.config/ortie/config.toml`: remove `default` from any account that has it. For Gmail, add after `auto-refresh = true`:
   ```toml
   extras.access_type = "offline"
   extras.prompt = "consent"
   ```
4. Run `ortie auth get --account <gmail|outlook>` and follow the instructions.
5. Press enter in the playbook to continue.

For each configured AI model, the playbook prompts privately for a missing API
key and saves it under `firefly_integrator_ai_keys` in the ignored
`ansible/variables/secrets.yml`. It also prompts for `firefly_integrator_token`,
a Firefly III personal access token, and saves it separately from the token
used by Firefly setup. Set these values in advance to avoid credential prompts.
When adding an AI key, Ansible rewrites the local secrets YAML and preserves its
values, but not comments or formatting. Ortie account authorization remains a manual step.

## ⏱️ Scheduling

`email-finder-process.sh` runs as a lingering systemd **user** service of `firefly_integrator` by default, so it starts at boot without a login. It restarts itself 1 hour after each run ends (`Restart=always`, `RestartSec=1h`).

### 1-hour trigger vs 1-day lookback

The script runs every hour, but by default it searches emails from **1 day ago** (yesterday, inclusive). These are different things:

- The **1 minutes** is how quickly new emails get picked up.
- The **1 day** is a safety buffer: if an email fails to process (AI agent down, late-arriving mail, token issue), it is retried on every following run until it falls out of the window.

Re-processing the same emails is expected. To process from a specific date, run the script manually:

```bash
~/.config/email_finder/email-finder-process.sh [--debug|-d] [YYYY-MM-DD]
```

### Operations

Run as `firefly_integrator` (`su - firefly_integrator`), or the configured container user:

```bash
systemctl --user status email-finder-process.service
journalctl --user -u email-finder-process.service -n 50
```
