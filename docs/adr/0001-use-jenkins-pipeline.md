# ADR 0001: Use Jenkins Pipeline (Multibranch) Instead of a Freestyle Job

- Status: Accepted
- Date: 2026-12-15

## Context

Recruitly needs a CI/CD flow that runs on code changes and can:

- build and test the Spring Boot backend (Java 21, Maven)
- lint and build the React/TypeScript frontend (Node, Vite)
- run static analysis (SonarQube)
- deploy the Docker Compose stack to a Docker host

A Freestyle Jenkins job can do this through UI-configured build steps and post-build actions, but the job configuration lives inside Jenkins, not in the repository.

## Decision

Use a **Jenkins Pipeline** defined in a `Jenkinsfile` stored in the repository, and run it as a **Multibranch Pipeline** job.

The pipeline will define stages for checkout, backend verification, frontend verification, SonarQube analysis, and deployment. Deployment runs over SSH to the Docker host and uses `docker compose up -d --build` for this repository's two-service stack (`backend` + `frontend`).

## Why

- **Versioned with code:** CI/CD changes are reviewed in pull requests like any other code change.
- **Reproducible:** a new Jenkins instance can run the same pipeline from the repo, instead of relying on manually recreated UI settings.
- **Branch-aware:** Multibranch Pipeline discovers branches and pull requests and runs the same `Jenkinsfile` per branch.
- **Fits this repo's shape:** the project is already containerized with `docker-compose.yml`; the pipeline can deploy the compose stack directly instead of building/running a single container.
- **Clear failure points:** stage boundaries make it obvious whether the backend, frontend, analysis, or deploy step failed.
- **Self-hosted and open source:** running Jenkins on infrastructure we control provides hands-on experience with an open-source CI/CD server and its administration. The build and deployment run on our Jenkins setup rather than depending on GitHub Actions. GitHub still hosts the repository and provides the webhook/branch-source integration, so this reduces dependence on GitHub's CI service, not on GitHub as the source-control platform.
- **Learning value:** setting up and operating Jenkins, its plugins, credentials, agents, and integrations is an intentional part of this project. GitHub Actions might be the simpler default when the goal is only to add CI to a GitHub repository, but it would not teach these self-hosting and Jenkins operations.

## Consequences

- Jenkins must be configured with the required tools/credentials (Git access, SonarQube server/token, SSH credential for the Docker host, and agents with JDK/Node/Docker as needed).
- The Jenkinsfile becomes the source of truth; UI-only job edits should be avoided.
- Deploy commands must match the Docker-host layout (where the repo is checked out and where `docker compose` runs).
- Backend build requires JDK 21 on the build agent (the project targets Java 21).

## Alternatives considered

- **Freestyle job:** simpler to click together initially, but configuration drifts and is not reviewed in Git.
- **Single Pipeline (non-multibranch):** keeps a Jenkinsfile, but does not automatically discover branches/PRs.
- **GitHub Actions only:** would also version CI in-repo, but this decision follows the existing Jenkins/SonarQube/Docker-host setup.
