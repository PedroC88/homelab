# Updates Deployment Overview

Not every container updates the same way. Some are plain LXC containers that only need `apt` upgraded, others run Docker Compose stacks, and future containers may update some other way entirely (a git pull, a systemd service restart, a custom script, etc). The update template does not assume how a container updates, each service's update script declares which update steps it needs by turning on the matching flag(s) and supplying whatever parameters that step requires.

## 🎯 Purpose

The Ansible configuration serves as the control layer that:

- **Keeps host and containers current** by running the appropriate update commands for each one
- **Adapts to each container's needs** since every update step is optional and only runs when explicitly enabled
- **Skips containers that are stopped** so an offline container never blocks the run

## 📁 Directory Structure

```
proxmox
├── configure-proxmox.yml             # Config file to enable or disable updates
└── ansible/
    └── playbooks/                    # Automation playbooks
        └── proxmox/                  # Proxmox server configuration
            ├── update-services.yml   # Main script to update the host and all containers
            └── updates/              # Individual services' update scripts
                ├── template-containers.yml # Shared template for all individual containers' updates
                └── template-vms.yml        # Shared template for all individual VMs' updates
```

## 🚀 Running Updates

### Initial Setup

1. In `configure-proxmox.yml` set _updateContainers_ to _yes_. This can be permanently set to _yes_ but causes a lot of skipped output if updates are not being run. This is an overall control flag to determine if the `update-services.yml` playbook is executed at all, but that playbook has its own control variables to determine which updates actually run
2. In `update-services.yml`, enable `update_proxmox_host` (to update the Proxmox host's own packages) and any other service update you wish to run
3. Run `./configure-proxmox.sh` from the `proxmox` folder. It will execute `update-services.yml`, which will:
   - Update the Proxmox host's own packages, if `update_proxmox_host` is set to `yes`
   - Loop over every script under `updates/` (except the templates) and run it
4. Each service script under `updates/` only runs when its own flag is enabled and, if the container is currently stopped, that container is skipped automatically with a notice

An overlay extension may supply `ansible/variables/update-services-extension.yml`
for its flags, `ansible/playbooks/proxmox/update-services-extension-preflight.yml`
for checks before any updates, and task files in
`ansible/playbooks/proxmox/updates-extension/`. The preflight runs first; the
extension tasks run in filename order after the base updates. Each is optional.
Extension tasks can include the shared template using
`{{ playbook_dir }}/updates/template-containers.yml`.

### Available Update Steps

`template-containers.yml` currently supports these update steps. Each one is independent, enable only the ones a container actually needs:

| Flag | What it does | Extra variables needed |
|------|---------------|-------------------------|
| `run_apt_update` | Runs `apt update && apt upgrade && apt autoremove` inside the container | none |
| `docker_compose_location` | Runs `docker compose pull && docker compose up -d` (and prunes old images) inside the container | folder containing the container's `docker-compose.yml` |

A generic service update script must look like this:
```yml
- name: Running container update template for <container_id> - <service_name>
  ansible.builtin.include_tasks: template-containers.yml
  when: <update_myExampleService>
  vars:
    container_id: "<container_id>"
    container_name: "<service_name>" # Optional, used to make log output more readable
    run_apt_update: true             # Enable if the service should get plain apt updates
    docker_compose_location: "<path_to_docker_compose_folder>" # Set if the service runs a Docker Compose stack
```

You can enable as many of the available update steps as the container needs, or none at all if it doesn't require automated updates.

### Adding a New Update Step

If a container updates in a way that isn't covered yet (e.g. a git pull, a plain `docker` restart without Compose, a systemd service restart), add a new task to `template-containers.yml` following the existing pattern:

1. Pick a new flag name (e.g. `update_git_repo`) and any parameters it needs (e.g. `git_repo_location`)
2. Add a task guarded by that flag, following the same `when` conditions as the existing tasks (container must be running, flag must be enabled)
3. Document the new flag and its parameters in the table above so future services know it's available

### Important Considerations

- It's fine, and expected, for a container to only enable one update step, or none. Not every container runs Docker, and not every container needs automated updates.
- Some containers may need a brand-new update step that doesn't exist yet, follow [Adding a New Update Step](#adding-a-new-update-step) above rather than bending an existing step to do something it wasn't designed for.
- Always run updates from the service's own script under `updates/`. Don't add a service's update logic to another service's script.
