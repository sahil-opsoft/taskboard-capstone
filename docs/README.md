# Taskboard capstone: runbook

The Taskboard REST API goes from a commit to a monitored deployment on AWS. Everything is
built from this repository: Terraform creates the AWS resources, Ansible configures the
host, Jenkins builds, checks and deploys every change, and Prometheus and Grafana watch it.

## Architecture

```mermaid
flowchart LR
  dev[Developer] -->|pull request + review| gh[GitHub<br/>main protected]
  gh -->|webhook| jenkins

  subgraph aws[AWS ap-southeast-2]
    subgraph vpc[VPC 10.20.0.0/16, public subnet]
      subgraph host[EC2 m7i-flex.large, Ubuntu 24.04, Elastic IP]
        jenkins[Jenkins<br/>JCasC] -->|analysis| sonar[SonarQube + PostgreSQL<br/>Docker]
        sonar -->|quality gate webhook| jenkins
        jenkins -->|docker build + Trivy| img[(image)]
        subgraph k3s[k3s]
          traefik[Traefik ingress :80] --> svc[Service] --> pods[taskboard pods x2]
          prom[Prometheus] -->|scrape| pods
          prom --> ne[node-exporter]
          prom --> ksm[kube-state-metrics]
          graf[Grafana] --> prom
        end
        jenkins -->|kubectl apply, rollout| k3s
      end
    end
    ecr[(ECR taskboard<br/>immutable, scan on push)]
    s3state[(S3 Terraform state<br/>outside Terraform)]
    s3art[(S3 artifacts bucket)]
  end

  img -->|push, instance role| ecr
  ecr -->|pull, refreshed secret| pods
  user[User] -->|http :80| traefik
```

| Component | Where | Why it is there |
|---|---|---|
| GitHub | SaaS | Source of truth. `main` accepts changes only through a reviewed pull request |
| Terraform | laptop | Creates the VPC, security group, IAM role, EC2, ECR and S3. State is remote in S3 |
| Ansible | laptop | Configures the host: hardening, Docker, JDK, Jenkins, SonarQube, k3s, monitoring, cron |
| Jenkins | EC2 host | Runs the pipeline on every push and pull request; deploys only from `main` |
| SonarQube | EC2 host (Docker) | Quality gate: coverage and ratings. A failed gate stops the pipeline |
| Trivy | EC2 host | Image and configuration scan. A fixable CRITICAL CVE stops the pipeline |
| ECR | AWS | Private image registry. Tags are the commit SHA and cannot be overwritten |
| k3s | EC2 host | Single-node Kubernetes with Traefik ingress |
| Prometheus + Grafana | k3s | Metrics, dashboard and alert rules, all as code |

## Pipeline

`Checkout` → `Maven build and test` → `Code quality` (SonarQube analysis + quality gate, one
build at a time) → `Docker build` → `Trivy scan` → `Push to ECR` → `Deploy to k3s` (main
only) → `Smoke test` (main only). Any failing stage stops the pipeline, so nothing that
failed a check is ever pushed or deployed.

## Secrets: where each one lives

| Secret | Created by | Stored in | In git? |
|---|---|---|---|
| AWS access (laptop) | `aws login` | temporary session, about 12 h | no |
| AWS access (host) | IAM instance role | metadata service, rotated by AWS | no |
| GitHub token | you, once | `GITHUB_PAT` environment variable when running Ansible; Jenkins credential | no |
| SonarQube admin password | Ansible | `/opt/sonarqube/.admin-password` (mode 600) | no |
| SonarQube token for Jenkins | Ansible, through the SonarQube API | host file, then Jenkins credential `sonarqube-token` | no |
| Jenkins admin password | Ansible | `/var/lib/jenkins/capstone-secrets/admin-password` | no |
| App secret | Ansible | Jenkins credential, then Kubernetes Secret `taskboard-secret` | no |
| Grafana admin password | Ansible | `/opt/monitoring/.grafana-admin-password`, Kubernetes Secret | no |
| SonarQube DB password | Ansible | `/opt/sonarqube/.env` (mode 600) | no |

## Setup from scratch

Prerequisites on the laptop (WSL): AWS CLI v2, Terraform 1.10 or newer, Ansible, an SSH
key at `~/.ssh/capstone`, and once: the S3 state bucket (see `terraform/backend.hcl`) and
`terraform/terraform.tfvars` with your IP (see `terraform.tfvars.example`).

```bash
aws login --remote --profile capstone
read -rsp "GitHub token: " GITHUB_PAT; echo; export GITHUB_PAT
scripts/rebuild.sh
```

`rebuild.sh` runs Terraform, generates the Ansible inventory from the Terraform output,
runs Ansible twice (the second run must report `changed=0`), and Ansible points the GitHub
webhook at the new IP. Jenkins then indexes the repository and builds `main`, which deploys
the app. Takes about 25 minutes. Logins:

- Jenkins `http://<ip>:8080`, user `admin`, password: `sudo cat /var/lib/jenkins/capstone-secrets/admin-password` on the host
- SonarQube `http://<ip>:9000`, user `admin`, password: `sudo cat /opt/sonarqube/.admin-password`
- Grafana `http://<ip>:3000`, user `admin`, password: `sudo cat /opt/monitoring/.grafana-admin-password`

Read passwords only into your own terminal or password manager. Never paste them into chat,
tickets or screenshots.

## Everyday work

1. `git switch -c fix/something` from an up-to-date `main`, change, commit, push.
2. Jenkins builds the branch (no deploy). Open a pull request; Jenkins builds it too.
3. After an approved review, merge. Jenkins builds `main` and deploys with a rolling update.

## Rolling update and rollback

A deploy replaces pods one at a time (`maxSurge: 1`, `maxUnavailable: 0`). New pods get
traffic only when their readiness probe passes; old pods wait 10 s (`preStop`) so Traefik
stops sending them traffic first. Each release has its own ConfigMap
(`taskboard-config-<sha>`), so a rollback restores the matching configuration too.

Watch the version during a deploy (on the host, no internet latency):

```bash
while true; do curl -s -m 5 http://localhost/api/info || echo "REQUEST FAILED"; echo; sleep 1; done
```

Roll back (emergency button):

```bash
kubectl -n taskboard rollout history deployment/taskboard
kubectl -n taskboard rollout undo deployment/taskboard            # to the previous revision
kubectl -n taskboard rollout undo deployment/taskboard --to-revision=<n>
kubectl -n taskboard rollout status deployment/taskboard
```

Then make it permanent through git: revert the bad commit in a pull request and let the
pipeline deploy it, so git and the cluster agree again. The pipeline also rolls back on
its own when a new rollout does not become healthy within 240 s.

## Monitoring and alerts

Grafana dashboard **Capstone / Taskboard overview** (from `monitoring/grafana/dashboards/taskboard.json`):
pods up, open tasks and tasks created (custom metrics), restarts, request rate, response
time, pod and host CPU and memory. Alert rules (`monitoring/prometheus/alert-rules.yml`):

| Alert | Fires when | Meaning |
|---|---|---|
| TaskboardDown | no app pod can be scraped for 1 min | users get nothing (most urgent) |
| TaskboardHighErrorRate | over 5% of requests are 5xx for 1 min | users get errors |
| TaskboardSlowResponses | average response over 1 s for 2 min | users wait |
| TaskboardPodRestarting | more than 1 restart in 10 min | crash loop, liveness failures |
| TaskboardReplicasMissing | fewer than 2 pods available for 2 min | reduced capacity |

Test: `kubectl -n taskboard scale deployment/taskboard --replicas=0`, watch
`http://<ip>:9090/alerts`, then scale back to 2.

## Troubleshooting

| Symptom | Where to look | Usual cause and fix |
|---|---|---|
| A pipeline stage is red | Jenkins build, **Stages**, the red stage's log (not only the last line) | read the first error |
| `Quality gate` fails | SonarQube project page, failed conditions | coverage or a rating; fix the code or document the decision |
| `Quality gate` waits until timeout | SonarQube, Administration, Webhooks, last delivery | the webhook to Jenkins failed |
| SonarQube task `FAILED`, "date of analysis cannot be older" | SonarQube background tasks | two builds analysed at once; the pipeline's lock prevents it |
| `Trivy scan` fails | the stage log lists CVE, package, fixed version | upgrade; if no fix and not reachable, add a dated entry to `.trivyignore` |
| Trivy "context deadline exceeded" | stage log | a timeout, not a CVE; scan with `--scanners vuln --timeout 15m` |
| Pods `CreateContainerConfigError` | `kubectl -n taskboard get events --sort-by=.lastTimestamp` | config error, for example a non-numeric image user with `runAsNonRoot` |
| Pods `ImagePullBackOff` | `kubectl describe pod` | wrong tag, or the ECR pull secret expired (the pipeline refreshes it) |
| Pods `CrashLoopBackOff` | `kubectl logs <pod> --previous` | the app crashed; read its last log lines |
| Rollout stuck, old pods still serving | `kubectl rollout status`, `describe pod` | readiness probe failing; `rollout undo` |
| `no available server` from the app URL | Traefik has no ready pod | see the pod rows above |
| `Your session has expired` (laptop) | | `aws login --remote --profile capstone` |
| SSH "host key changed" after a rebuild | | `ssh-keygen -R <ip>` (rebuild.sh does it) |
| `terraform` waits on a state lock | | only if no run is active: `terraform force-unlock <id>` |
| A secret was exposed | | delete its file on the host and re-run Ansible; it is regenerated and Jenkins restarts |
| Health log | `/var/log/capstone-health.log` on the host | written every 5 min by cron |

## Teardown

```bash
scripts/teardown.sh
```

Destroys everything Terraform created (ECR and S3 are emptied automatically), then shows
0 state entries, no instances, and no resources tagged `Project=capstone` other than the
state bucket. The state bucket is outside Terraform on purpose. A budget alert at 10 USD
covers the account.
