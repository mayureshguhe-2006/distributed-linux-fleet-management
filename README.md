# Distributed Linux Fleet Management

A Dockerised system to onboard, manage and monitor Linux nodes on AWS.
Built for SETU 2026 (problem statement SWFW_5S_12).

## What it does
- **Rundeck** is the fleet manager: node list, SSH onboarding job, commands from the UI, user permissions (ACL) and an audit trail.
- **Prometheus + node-exporter + cAdvisor** collect metrics. **Grafana** shows dashboards.
- **Loki + Alloy** collect container logs from every node.
- **Alertmanager** sends Gmail alerts for node down, high CPU, low memory and low disk.
- **Blackbox exporter** checks that google.com is reachable.

## Folders
- `manager/` Prometheus, Alertmanager, Grafana and Compose files for the manager node
- `rundeck/` Rundeck Compose file, ACL policy, node list and the `onboard-node.sh` job script
- `blackbox/` Blackbox exporter

## Setup (short)
1. Copy `rundeck/.env.example` to `rundeck/.env` and fill in the values.
2. Create `realm.properties` with your own Rundeck users (not included for security).
3. Add your Gmail app password to `manager/alertmanager/smtp_password` (not included).
4. Run `docker compose up -d` in `rundeck/`, `manager/` and `blackbox/`.
5. In Rundeck, store the SSH private key in Key Storage and create the job from `onboard-node.sh`.

## Problems I solved
Port conflicts, YAML errors, container name clashes, memory limits on a small server, SSH key errors, Docker bind-mount behaviour.

[Full project report (PDF)](docs/MAYURESH_GUHE_SWFW_5S_12.pdf) .
