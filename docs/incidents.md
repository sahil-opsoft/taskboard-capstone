# Incident and failure-drill notes

Each note: symptom, root cause, fix, prevention. The three mentor drills are added at the
end in the same format.

## 1. Pipeline blocked by the quality gate (Reliability C)

- **Symptom:** build #2 stopped at `Quality gate`; SonarQube showed Reliability C, 1 issue.
- **Root cause:** rule `java:S8786` (regex with super-linear backtracking, ReDoS) on a
  regular expression in `TaskControllerTest.java`, line 58: test code only.
- **Fix:** the test regex never ships in the image and changing Java code is out of
  scope, so the rule is ignored for test files only, in `pom.xml`
  (`sonar.issue.ignore.multicriteria`), with a comment. The gate stays strict for all
  other code.
- **Prevention:** decisions about findings live in git, reviewed in a pull request, not
  only as a click in SonarQube.

## 2. Image blocked by Trivy (CRITICAL CVEs)

- **Symptom:** Trivy gate exit code 1; 5 CRITICAL CVEs in Tomcat 10.1.55, 2 in spring-webmvc 6.2.19.
- **Root cause:** outdated libraries in the starter. Spring Boot 3.5.16 still ships Tomcat 10.1.55.
- **Fix:** `tomcat.version` pinned to 10.1.62 (fixes all 5). The 2 Spring CVEs have no
  fix in 6.2.x (only in Spring 7 / Boot 4) and affect XsltView and Server-Sent Events,
  which the app does not use: documented in `.trivyignore` with an expiry date.
- **Prevention:** the pipeline scans every image; exceptions expire and fail the build again.

## 3. First deploy: pods stuck in CreateContainerConfigError

- **Symptom:** after the first merge to main, both pods `CreateContainerConfigError`; the
  app URL answered "no available server".
- **Root cause:** `kubectl get events`: "container has runAsNonRoot and image has
  non-numeric user (app), cannot verify user is non-root".
- **Fix:** the Dockerfile creates the user with uid/gid 10001 and uses `USER 10001:10001`;
  the Deployment sets `runAsUser`/`runAsGroup` 10001. Pull request, merge, redeploy.
- **Prevention:** numeric users in images; test the image with the same security settings
  as production.

## 4. Rollback showed the wrong version

- **Symptom (found in review before it hurt):** `rollout undo` restores the pod template
  but not ConfigMaps, so `/api/info` would keep the new version after a rollback.
- **Fix:** one ConfigMap per release (`taskboard-config-<sha>`), referenced from the pod
  template. Proven: rollback to 6da258d with 0 failed requests.
- **Prevention:** anything that must roll back together belongs to the pod template or a
  versioned object it references.

## 5. SonarQube analysis FAILED after Jenkins was reconfigured

- **Symptom:** `main` and `feat/monitoring` builds red at the gate; SonarQube background
  task: "Date of analysis cannot be older than the date of the last known analysis".
- **Root cause:** both branches were analysed at the same moment; SonarQube Community
  keeps one history per project.
- **Fix:** a `lock('sonarqube-taskboard')` around the SonarQube stages (Lockable Resources plugin).
- **Prevention:** shared, single-history resources get a lock in the pipeline.

## 6. Jenkins admin password exposed

- **Symptom:** the generated password was pasted into a chat.
- **Fix:** deleted the secret file, re-ran Ansible to generate a new one, restarted
  Jenkins. Proven: old password HTTP 401, new password HTTP 200.
- **Bug found while testing the rotation:** the role did not restart Jenkins when the
  password changed (JCasC reads secrets only at start-up); fixed with `notify`.
- **Prevention:** read secrets only into silent variables, `no_log` on secret tasks.

## 7. Trivy config scan blocked main (kube-state-metrics could read all secrets)

- **Symptom:** the first `main` build with the monitoring stack failed in `Trivy scan`;
  push and deploy were skipped and production kept running the previous version.
- **Root cause:** `KSV-0041 (CRITICAL)`: the kube-state-metrics ClusterRole allowed
  `list`/`watch` on `secrets` cluster-wide, which returns secret values (close to
  cluster-admin if the pod were compromised). Not needed: no secret metrics are used.
- **Fix:** removed `secrets` from the role; checked locally with the same `trivy config`
  command (exit 0) before the pull request; Ansible applied the role change.
- **Prevention:** least privilege for every service account; run `trivy config` locally
  before pushing manifests.

## 8. After the rebuild: Trivy failed in parallel builds

- **Symptom:** the fresh Jenkins built 7 branches at once; most failed in `Trivy scan`
  with "unable to initialize fs cache: cache may be in use by another process: timeout".
  One branch passed. Nothing was pushed or deployed.
- **Root cause:** Trivy locks its single DB cache folder while scanning. Parallel builds
  on one host queued for it and timed out (same class of problem as incident 5).
- **Fix:** `lock('trivy-cache')` on the Trivy stage; deleted merged branches on GitHub so a
  rebuild only builds `main`.
- **Prevention:** every shared, single-user resource on the build host (SonarQube project
  history, Trivy cache) gets a pipeline lock; delete branches after merging.

## Mentor drills

### Drill 1

- **Symptom:**
- **Root cause:**
- **Fix (pull request):**
- **Prevention:**

### Drill 2

- **Symptom:**
- **Root cause:**
- **Fix (pull request):**
- **Prevention:**

### Drill 3

- **Symptom:**
- **Root cause:**
- **Fix (pull request):**
- **Prevention:**
