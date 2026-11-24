#!/bin/bash
# Fleet onboarding: installs Docker (if missing) and the monitoring agents on this node.
set -e
NODE_NAME="@option.node_name@"
MANAGER_IP="172.31.43.183"
BASE="${BASE:-/opt/monitoring/fleet-node}"

echo "== Onboarding $NODE_NAME (manager $MANAGER_IP) =="

# 1. Docker
if ! command -v docker >/dev/null 2>&1; then
  echo "Installing Docker..."
  curl -fsSL https://get.docker.com | sudo sh
fi

# 2. Stop leftover native agents that would hold the same ports
for svc in node_exporter prometheus-node-exporter alloy; do
  sudo systemctl stop "$svc" 2>/dev/null || true
  sudo systemctl disable "$svc" 2>/dev/null || true
done

# 3. Files
sudo mkdir -p "$BASE/alloy"

sudo tee "$BASE/docker-compose.yml" >/dev/null <<'EOF'
services:
  node-exporter:
    image: prom/node-exporter:latest
    container_name: node-exporter
    restart: unless-stopped
    command:
      - '--path.rootfs=/host'
    network_mode: host
    pid: host
    volumes:
      - '/:/host:ro,rslave'

  cadvisor:
    image: gcr.io/cadvisor/cadvisor:latest
    container_name: cadvisor
    restart: unless-stopped
    privileged: true
    ports:
      - "8080:8080"
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker:/var/lib/docker:ro

  alloy:
    image: grafana/alloy:latest
    container_name: alloy
    restart: unless-stopped
    command:
      - run
      - --disable-reporting
      - /etc/alloy/config.alloy
    volumes:
      - ./alloy/config.alloy:/etc/alloy/config.alloy:ro
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - /var/lib/docker/containers:/var/lib/docker/containers:ro
EOF

sudo tee "$BASE/alloy/config.alloy" >/dev/null <<'EOF'
discovery.docker "containers" {
  host = "unix:///var/run/docker.sock"
}

discovery.relabel "docker_logs" {
  targets = discovery.docker.containers.targets

  rule {
    source_labels = ["__meta_docker_container_name"]
    regex         = "/(.*)"
    target_label  = "container"
    replacement   = "$1"
  }
  rule {
    source_labels = ["__meta_docker_container_id"]
    target_label  = "container_id"
  }
  rule {
    source_labels = ["__meta_docker_container_image"]
    target_label  = "image"
  }
  rule {
    source_labels = ["__meta_docker_container_label_com_docker_compose_project"]
    target_label  = "compose_project"
  }
  rule {
    source_labels = ["__meta_docker_container_label_com_docker_compose_service"]
    target_label  = "compose_service"
  }
  rule {
    source_labels = ["__meta_docker_container_id"]
    target_label  = "__path__"
    replacement   = "/var/lib/docker/containers/$1/$1-json.log"
  }
}

loki.source.file "docker_logs" {
  targets       = discovery.relabel.docker_logs.output
  tail_from_end = true
  forward_to    = [loki.process.docker.receiver]
}

loki.process "docker" {
  stage.json {
    expressions = {
      output    = "log",
      stream    = "stream",
      timestamp = "time",
    }
  }
  stage.timestamp {
    source = "timestamp"
    format = "RFC3339Nano"
  }
  stage.output {
    source = "output"
  }
  stage.static_labels {
    values = {
      job         = "docker",
      server      = "__NODE_NAME__",
      environment = "POC",
    }
  }
  forward_to = [loki.write.central.receiver]
}

loki.write "central" {
  endpoint {
    url = "http://__MANAGER_IP__:3100/loki/api/v1/push"
  }
}
EOF

sudo sed -i "s/__NODE_NAME__/$NODE_NAME/; s/__MANAGER_IP__/$MANAGER_IP/" "$BASE/alloy/config.alloy"

# 4. Start (remove same-named containers from an older setup first)
sudo docker rm -f node-exporter cadvisor alloy >/dev/null 2>&1 || true
cd "$BASE"
sudo docker compose up -d

# 5. Verify
sleep 10
sudo docker ps --format '{{.Names}}\t{{.Status}}'
curl -s -m 5 localhost:9100/metrics | head -1
echo "== Done: $NODE_NAME onboarded =="
