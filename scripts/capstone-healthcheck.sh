#!/usr/bin/env bash
# capstone-healthcheck: one-line health summary of the capstone host.
# Installed by Ansible (roles/housekeeping) and run by cron every 5 minutes.
# Housekeeping: when the disk is over 80% full it prunes Docker images older than 3 days.
# Exit code: 0 = all OK, 1 = at least one FAIL (useful if you call it by hand).

set -u
status=0
out=()

ok()   { out+=("OK:$1"); }
warn() { out+=("WARN:$1"); }
fail() { out+=("FAIL:$1"); status=1; }

# Disk usage of / (percent, number only)
disk=$(df --output=pcent / | tail -1 | tr -dc '0-9')
if   [ "$disk" -ge 90 ]; then fail "disk=${disk}%"
elif [ "$disk" -ge 80 ]; then warn "disk=${disk}%"
else ok "disk=${disk}%"; fi

if [ "$disk" -ge 80 ] && command -v docker >/dev/null; then
  docker image prune -af --filter "until=72h" >/dev/null 2>&1 && warn "pruned-old-images"
fi

# Available memory in MB
mem=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)
if [ "$mem" -lt 300 ]; then fail "mem_avail=${mem}MB"; else ok "mem_avail=${mem}MB"; fi

# Services
for svc in docker jenkins k3s; do
  if systemctl is-active --quiet "$svc"; then ok "$svc"; else fail "$svc"; fi
done

# SonarQube API
sonar=$(curl -s -m 5 http://localhost:9000/api/system/status | jq -r '.status' 2>/dev/null)
if [ "$sonar" = "UP" ]; then ok "sonarqube"; else fail "sonarqube=${sonar:-down}"; fi

# Kubernetes node
if k3s kubectl get nodes --no-headers 2>/dev/null | grep -q ' Ready '; then ok "k8s-node"; else fail "k8s-node"; fi

# Application through the Traefik ingress (WARN only: it is not deployed until the pipeline runs)
code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' http://localhost/api/info)
if [ "$code" = "200" ]; then ok "app"; else warn "app=http${code}"; fi

echo "$(date -Is) ${out[*]}"
exit "$status"
