# AI

## 🎯 Overview

A containerized local LLM server. It builds [llama.cpp](https://github.com/ggerganov/llama.cpp) from source and serves an OpenAI-compatible API (`/v1/chat/completions`) protected by an API key. Currently used by [Firefly Integrator](firefly_integrator.md) to extract transactions from emails.

## 🚀 Deployment

### Service

- Set deployAiContainer in `configure-proxmox.yml`
   ``` yml
   deployAiContainer: yes
   ```

- `ansible/variables/containers/ai-variables.yml`
- `ansible/playbooks/containers/ai-setup.yml`

The playbook pins the container to the CPU cores with the highest max clock speed (`container_cores` of them), builds llama.cpp, and creates one systemd service per entry in `llama_models`.

### Firewall
- Enable deploy_ai_firewall in `playbooks/proxmox/deploy-firewall.yml`
  ```yml
  deploy_ai_firewall: true
  ```
- `ansible/playbooks/proxmox/firewalls/118_ai.yml`

## ⚙️ Configuration

Models are defined in `llama_models` (`ai-variables.yml`): Hugging Face model, threads, context size, parallel slots and bind host. The default is `Qwen/Qwen3-8B-GGUF:q4_k_m` with an 8K context, which fits in the 16 GB of RAM.

Each model gets:

- A system service `llama-server-<id>.service`, running as `container_default_user`.
- An API key generated once at `/etc/llama-server/<id>.api-key` (readable only by the service user). Clients send it as a bearer token.

Models listen on port `118` + `0` + the model's position in the list (first model: `11800`, second: `11801`, ...). If you change the port, update `ai_agent_port` in the Email Finder variables and the firewall rules too.

### ⚠️ Temporary settings

- The container currently runs as the `ollama` user and home (`/var/lib/ollama`) while testing in an older container. Switch back to `{{ container_name }}` when redeploying.

## Networking

```yml
- Source: "+ipset_control_devices"
  Protocol: "tcp"
  Port: "11800"

- Source: "+ipset_services_firefly_integrator"
  Protocol: "tcp"
  Port: "11800"
```

To let another service use the API, add its ipset to `118_ai.yml`.

## Operations

```bash
systemctl status llama-server-qwen3-8b-hf
journalctl -u llama-server-qwen3-8b-hf -n 50
cat /etc/llama-server/qwen3-8b-hf.api-key   # as root
```
