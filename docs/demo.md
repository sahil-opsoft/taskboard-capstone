# Demo script (20 to 30 minutes)

## Before the demo

- Instance running, `curl http://<ip>/api/info` answers, Jenkins `main` green.
- Tabs open: GitHub repo (branch protection + a merged PR), Jenkins `taskboard`, SonarQube
  project, ECR repository, Grafana dashboard, Prometheus alerts.
- Terminal on the host ready with the version watcher.

## 1. Repository and pull request flow (3 min)

- Settings, Branches: `main` needs a pull request with 1 approval, no bypass.
- A merged PR (for example the numeric uid fix): review, approval, the Jenkins status.
- Say: nobody pushes to main directly, not even me; every change is reviewed and tested.

## 2. Live pipeline run (7 min)

- Make a small change on a branch (for example a comment in `k8s/deployment.yaml`), PR, merge.
- In Jenkins, walk through the stages as they turn green:
  - Maven: tests and JaCoCo coverage.
  - Code quality: SonarQube analysis, then the gate; a failed gate stops everything after it.
  - Docker build: multi-stage, non-root uid 10001.
  - Trivy: fails on fixable CRITICAL CVEs, before anything is pushed.
  - Push to ECR with the instance role, tag = commit SHA, immutable.
  - Deploy to k3s and smoke test, only on main.

## 3. Running app, rolling update and rollback (5 min)

- Version watcher during the deploy: the version switches, `REQUEST FAILED` never appears.
- `kubectl rollout undo`: the previous version comes back, still 0 failed requests.
- `rollout history`, then roll forward again.

## 4. Grafana and an alert (4 min)

- Dashboard: pods, custom metrics (open tasks, tasks created), request rate, CPU and memory.
- Scale to 0: TaskboardDown pending, then firing after 1 min; scale back, it recovers.
  (Start this early: alerts need their `for:` time.)

## 5. Destroy and rebuild evidence (2 min)

- Show the saved output of `scripts/teardown.sh` (0 resources) and `scripts/rebuild.sh`
  (duration, Ansible `changed=0` on the second run, the first green `main` build).

## Likely questions, short answers

1. **Without the quality gate or Trivy?** Bad or vulnerable code reaches production
   unnoticed; the gate and the scan stop it before an image exists or is pushed.
2. **Why scan before pushing?** Anything in the registry can be deployed. Scanning first
   means only checked images ever reach ECR.
3. **What is in Terraform state; what if it is lost?** The mapping from code to real
   resource IDs. Lost state: Terraform no longer knows what it created and would try to
   create everything again. That is why it is in S3 with versioning and locking.
4. **Idempotent Ansible, how proven?** Running it again changes nothing on a configured
   host: the second run reports `changed=0`. Modules describe a state; commands are guarded.
5. **Liveness vs readiness?** Readiness failing: the pod gets no traffic but keeps running.
   Liveness failing: Kubernetes restarts the container.
6. **How did you roll back, how did it stay available?** `kubectl rollout undo`: the old
   revision rolls out like a deploy, one pod at a time, new pods take traffic only when
   ready, old pods drain for 10 s. Then the permanent fix through git.
7. **Which alert shows first that users are affected?** TaskboardDown (nothing answers),
   then TaskboardHighErrorRate (errors). ReplicasMissing is capacity, not user impact yet.
