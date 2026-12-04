# Taskboard: capstone starter application

> **Capstone deliverables:** runbook and architecture diagram in [docs/README.md](docs/README.md), incident and drill notes in [docs/incidents.md](docs/incidents.md), destroy and rebuild evidence in [docs/evidence/](docs/evidence/), demo script in [docs/demo.md](docs/demo.md).

A small in-memory Task Board REST API (Java 17, Spring Boot 3.5, Maven). It is the
application you will take from source code to a monitored deployment in the DevOps capstone.

**You do not need to write or change any Java code.** The app is finished. Your job is
everything around it: build, quality and security gates, container, infrastructure,
deployment and monitoring.

## Requirements

- JDK 17 or 21
- Maven 3.9 or newer

## Build, test, run

```bash
mvn clean package            # compiles, runs the tests, writes target/taskboard-1.0.0.jar
java -jar target/taskboard-1.0.0.jar
```

The app listens on port **8080**. The test run also produces a JaCoCo coverage report at
`target/site/jacoco/jacoco.xml`, which SonarQube reads (see `pom.xml`).

## Endpoints

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/tasks` | List all tasks |
| POST | `/api/tasks` | Create a task. Body: `{"title":"Write Jenkinsfile"}` |
| GET | `/api/tasks/{id}` | Get one task (404 if missing) |
| PUT | `/api/tasks/{id}/status` | Body: `{"status":"TODO"}`, `IN_PROGRESS` or `DONE` |
| DELETE | `/api/tasks/{id}` | Delete a task |
| GET | `/api/info` | App version, environment and hostname of the instance that answered |
| GET | `/actuator/health/liveness` | Liveness probe |
| GET | `/actuator/health/readiness` | Readiness probe |
| GET | `/actuator/prometheus` | Metrics in Prometheus format |

Try it:

```bash
curl -s -X POST localhost:8080/api/tasks -H 'Content-Type: application/json' -d '{"title":"First task"}'
curl -s localhost:8080/api/tasks
curl -s localhost:8080/api/info
curl -s localhost:8080/actuator/prometheus | grep taskboard
```

`/api/info` is useful during a rolling update or rollback: call it in a loop and watch the
`version` and `hostname` values change as pods are replaced.

## Configuration (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `APP_VERSION` | `1.0.0` | Version string returned by `/api/info` |
| `APP_ENVIRONMENT` | `local` | Environment name returned by `/api/info` |
| `APP_CHAOS_ENABLED` | `false` | Leave unset. Used only by the mentor during failure drills |

These are designed to be supplied from a Kubernetes ConfigMap.

## Metrics

Besides the standard JVM and HTTP metrics, the app exposes:

- `taskboard_tasks_created_total`: counter of tasks created since start
- `taskboard_tasks_open`: gauge of tasks that are not `DONE`

Every metric carries the label `application="taskboard"`.

## What is deliberately not included

No Dockerfile, Jenkinsfile, Kubernetes manifests, Terraform, Ansible, Prometheus or Grafana
configuration. Creating those is the capstone.

## Notes

- Data is stored in memory and is lost whenever the app restarts. This is intentional.
- The app shuts down gracefully (20 s), so rolling updates do not drop requests.
