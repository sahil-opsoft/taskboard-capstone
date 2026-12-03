#!/usr/bin/env bash
# verify.sh: one status check of every part of the environment, OK or FAIL per line.
# Runs from the laptop; the host checks run over SSH. Passwords are read on the host
# and never printed. Exit code 0 only when everything is OK.
#
# Usage: scripts/verify.sh            (IP taken from the Terraform output)
#        scripts/verify.sh 1.2.3.4
set -uo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
ip="${1:-$(terraform -chdir="$repo_root/terraform" output -raw public_ip 2>/dev/null)}"
[ -n "$ip" ] || { echo "No IP: pass it as an argument or run from a Terraform-initialised repo"; exit 2; }

fails=0
check() {   # check "<description>" <command...>
  local desc="$1"; shift
  if out="$("$@" 2>&1)"; then printf '  OK    %-38s %s\n' "$desc" "$out"
  else printf '  FAIL  %-38s %s\n' "$desc" "$out"; fails=$((fails + 1)); fi
}

echo "Capstone status check for $ip  ($(date '+%F %T'))"

echo "AWS"
check "EC2 instance running" bash -c "aws ec2 describe-instances --filters Name=tag:Name,Values=capstone-host Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text | grep -q i- && echo running"
check "ECR repository has images" bash -c "n=\$(aws ecr describe-images --repository-name taskboard --query 'length(imageDetails)' --output text) && [ \"\$n\" -gt 0 ] && echo \"\$n images\""

echo "From the laptop (security group + ingress)"
check "App /api/info (port 80)" bash -c "curl -sf -m 10 http://$ip/api/info | grep -o '\"version\":\"[^\"]*\"'"
check "Jenkins login page (8080)" bash -c "curl -s -o /dev/null -m 10 -w '%{http_code}' http://$ip:8080/login | grep -q 200 && echo 'HTTP 200'"
check "SonarQube status (9000)" bash -c "curl -s -m 10 http://$ip:9000/api/system/status | grep -o '\"status\":\"[A-Z]*\"' | grep UP"
check "Prometheus ready (9090)" bash -c "curl -sf -m 10 http://$ip:9090/-/ready"
check "Grafana health (3000)" bash -c "curl -s -m 10 http://$ip:3000/api/health | grep -o '\"database\": *\"ok\"'"

echo "On the host"
ssh_host() { ssh -i ~/.ssh/capstone -o BatchMode=yes -o ConnectTimeout=10 "devops@$ip" "$1"; }
check "SSH as devops (key only)" ssh_host 'echo ok'
# The server lists the login methods it accepts in its refusal; it must offer only "publickey".
check "SSH offers keys only (no password)" bash -c "ssh -o BatchMode=yes -o PreferredAuthentications=none -o ConnectTimeout=10 ubuntu@$ip true 2>&1 | grep -o 'Permission denied (publickey)'"
check "systemd: docker jenkins k3s" ssh_host 'systemctl is-active docker jenkins k3s | sort -u | tr "\n" " " | grep -qx "active " && echo all active'
check "vm.max_map_count for SonarQube" ssh_host 'v=$(sysctl -n vm.max_map_count); [ "$v" -ge 524288 ] && echo $v'
check "Kubernetes node Ready" ssh_host 'kubectl get nodes --no-headers | awk "{print \$1, \$2}" | grep -w Ready'
check "App pods ready (2/2)" ssh_host 'r=$(kubectl -n taskboard get deploy taskboard -o jsonpath="{.status.readyReplicas}"); [ "$r" = 2 ] && echo "$r/2 ready"'
check "Monitoring pods running" ssh_host 'n=$(kubectl -n monitoring get pods --no-headers | grep -vc Running); [ "$n" = 0 ] && echo "$(kubectl -n monitoring get pods --no-headers | wc -l) running"'
check "Prometheus targets all up" ssh_host 'd=$(curl -s localhost:9090/api/v1/targets | jq "[.data.activeTargets[] | select(.health != \"up\")] | length"); u=$(curl -s localhost:9090/api/v1/targets | jq ".data.activeTargets | length"); [ "$d" = 0 ] && echo "$u/$u up"'
check "No alerts firing" ssh_host 'f=$(curl -s localhost:9090/api/v1/alerts | jq "[.data.alerts[] | select(.state==\"firing\")] | length"); [ "$f" = 0 ] && echo "0 firing"'
check "Jenkins JCasC: job + 3 credentials" ssh_host 'JP=$(sudo cat /var/lib/jenkins/capstone-secrets/admin-password); j=$(curl -sg -u "admin:$JP" "http://localhost:8080/api/json?tree=jobs[name]" | jq -r ".jobs[].name"); c=$(curl -sg -u "admin:$JP" "http://localhost:8080/manage/credentials/store/system/domain/_/api/json?tree=credentials[id]" | jq ".credentials | length"); [ "$j" = taskboard ] && [ "$c" = 3 ] && echo "job $j, $c credentials"'
check "Jenkins main: last build" ssh_host 'JP=$(sudo cat /var/lib/jenkins/capstone-secrets/admin-password); r=$(curl -sg -u "admin:$JP" "http://localhost:8080/job/taskboard/job/main/lastCompletedBuild/api/json?tree=number,result" | jq -r "\"#\\(.number) \\(.result)\""); echo "$r" | grep -q SUCCESS && echo "$r"'
check "SonarQube gate default + webhook" ssh_host 'SP=$(sudo cat /opt/sonarqube/.admin-password); g=$(curl -s -u "admin:$SP" "http://localhost:9000/api/qualitygates/show?name=capstone-gate" | jq -r .isDefault); w=$(curl -s -u "admin:$SP" http://localhost:9000/api/webhooks/list | jq ".webhooks | length"); [ "$g" = true ] && [ "$w" -ge 1 ] && echo "capstone-gate default, $w webhook"'
check "Health-check cron (last line)" ssh_host 'l=$(sudo tail -1 /var/log/capstone-health.log); echo "$l" | grep -q FAIL && { echo "$l"; exit 1; }; echo "${l:0:60}..."'

echo
if [ "$fails" -eq 0 ]; then echo "RESULT: all checks OK"; else echo "RESULT: $fails check(s) FAILED"; fi
exit "$fails"
