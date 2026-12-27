# Enterprise DevSecOps Jenkins Pipeline

## Overview

This repository contains a production-oriented DevSecOps delivery system for a Java Spring Boot service. The pipeline builds the service once, applies quality and security gates in a defined order, publishes a signed container image with a software bill of materials and provenance evidence, deploys the same image digest to a development environment, verifies the running service, and promotes that exact digest to production only after controlled approval and current cluster compliance evidence.

The design separates duties clearly. Developers own application code and tests. DevSecOps owns pipeline gates, policy, evidence, and release controls. Platform engineering owns Jenkins agents, Kubernetes clusters, ingress, registry, and compliance evidence. Security owns thresholds, exceptions, signing trust, and audit requirements. No secret value is stored in this repository; Jenkins and the enterprise secret manager hold credentials, and the code references credential identifiers only.

## Delivery flow

| Order | Stage | Purpose in a full sentence | Evidence produced |
|---|---|---|---|
| 1 | Checkout and Verify Source | Jenkins checks out the reviewed commit and derives the image tag from the full Git commit so every artifact can be traced to exact source code. | Commit, branch, and image reference in the build log. |
| 2 | Build Artifact - Maven | Maven compiles the application and packages the executable JAR without skipping tests for a promotable artifact. | Fingerprinted `target/numeric-app.jar`. |
| 3 | Unit Tests - JUnit and JaCoCo | JUnit proves expected behaviour and JaCoCo measures which lines the tests executed, with a minimum line-coverage gate in `pom.xml`. | Surefire XML and JaCoCo report. |
| 4 | Mutation Tests - PIT | PIT deliberately changes business logic and requires the unit tests to detect at least the configured percentage of those faults. | PIT XML and HTML mutation reports. |
| 5 | SonarQube - SAST | SonarQube analyses source code for bugs, vulnerabilities, security hotspots, duplication, and maintainability risk, and Jenkins waits for the quality gate result. | SonarQube project analysis and quality-gate status. |
| 6 | Vulnerability Scan - Docker | OWASP Dependency-Check scans libraries, Trivy scans the pinned base image, and OPA Conftest checks Dockerfile policy in parallel, and every branch must pass. | Dependency-Check, Trivy, and policy results. |
| 7 | Docker Build and Push | Jenkins builds the final image without privilege escalation, scans the final image with Trivy, creates an SPDX SBOM with Syft, pushes to the private registry, captures the digest, signs the digest with Cosign, attaches SBOM and provenance attestations, and verifies the signature. | Image digest, SBOM, provenance, signature, and attestations. |
| 8 | Vulnerability Scan - Kubernetes | OPA Conftest checks the Kubernetes manifest against enterprise policy, Kubesec scores the Deployment locally, and Trivy checks Kubernetes misconfiguration in parallel. | Conftest result, Kubesec JSON, and Trivy Kubernetes JSON. |
| 9 | K8S Deployment - DEV | Helm deploys the signed digest to the dedicated development namespace and Jenkins then verifies rollout status as a separate sequential step. | Helm release history and rollout result. |
| 10 | Integration Tests - DEV | The integration script waits for the HTTPS readiness endpoint and verifies the business endpoint returns the expected result, and failure triggers rollback. | Integration-test log. |
| 11 | OWASP ZAP - DAST | ZAP baseline scanning tests the running development application from the outside within the approved scope and writes HTML and JSON evidence. | ZAP HTML and JSON reports. |
| 12 | Promote to PROD? | Production promotion is restricted to the protected `main` branch, requires the release parameter and a change ticket, and requires an authorised approver to confirm evidence review. | Approver identity and change-ticket record. |
| 13 | K8S CIS Benchmark | The pipeline verifies fresh master, etcd, and kubelet CIS evidence produced by the scheduled compliance process instead of running privileged node checks from an application build agent. | CIS evidence JSON files. |
| 14 | K8S Deployment - PROD | Helm deploys the same signed digest that passed development to the dedicated production namespace, without rebuilding the image. | Production Helm release and rollout result. |
| 15 | Integration Tests - PROD | A read-only production verification checks readiness and the business endpoint, and failure triggers rollback. | Production verification log. |
| 16 | Post-build evidence and Slack | Jenkins publishes test and scan reports, archives the evidence pack with fingerprints, sends the final Slack notification, and cleans the workspace. | Archived evidence pack and notification. |

## Repository structure

| Path | Responsibility in a full sentence |
|---|---|
| `Jenkinsfile` | The declarative pipeline defines stage order, gates, credentials by identifier, deployment, approval, evidence publishing, notification, and cleanup. |
| `pom.xml` | Maven configuration pins the Spring Boot parent and plugin versions and defines JUnit, JaCoCo, PIT, and OWASP Dependency-Check gates. |
| `src/main/java/com/example/numeric/` | Application source code contains the Spring Boot entry point, the numeric controller, and the web security configuration. |
| `src/main/resources/application.yml` | Runtime configuration sets the service port and exposes only the health and info actuator endpoints needed for probes. |
| `src/test/java/com/example/numeric/` | Tests prove controller behaviour, the HTTP endpoint, and the readiness endpoint. |
| `Dockerfile` | The container definition uses a digest-pinned Java 21 runtime, copies the tested JAR, runs as numeric non-root user `10001`, and defines a health check and exec-form entrypoint. |
| `.dockerignore` | The Docker context excludes version-control data, secrets, evidence, caches, and Maven output except the tested JAR. |
| `opa-docker-security.rego` | Conftest policy requires an approved registry, digest pinning, no `latest`, COPY instead of ADD, a non-root user, and no secret-looking environment variables or privilege escalation. |
| `opa-k8s-security.rego` | Conftest policy checks every container and init container for approved digest-pinned images, non-root execution, read-only root filesystem, dropped capabilities, limits, probes, dedicated service account and namespace, and ClusterIP service exposure. |
| `k8s_deployment_service.yaml` | The reference Kubernetes Deployment and Service manifest is the object scanned by OPA, Kubesec, and Trivy before deployment. |
| `charts/numeric-app/` | The Helm chart is the deployment package for development and production, with environment values, security contexts, resources, probes, service account, network policy, and a required image digest. |
| `trivy-docker-image-scan.sh` | The script reads the pinned base image from the Dockerfile, rejects `latest` and unpinned images, scans with Trivy, writes JSON evidence, and exits non-zero on policy failure. |
| `integration-test.sh` | The development integration script requires HTTPS, waits for readiness, calls the business endpoint, and verifies the expected response. |
| `zap.sh` | The ZAP script requires an HTTPS development target, runs the pinned ZAP image, requires JSON evidence, and applies the configured warning policy. |
| `cis-evidence-check.sh` | The CIS script verifies that master, etcd, or kubelet evidence exists, is fresh, is valid JSON, optionally matches the expected cluster, and stays within the allowed failed-check count. |
| `integration-test-PROD.sh` | The production verification script performs read-only HTTPS checks after rollout and exits non-zero when the expected response is wrong. |
| `slack-shared-library/vars/` | The Slack shared-library source sends final build notifications and identifies failed stages; it is versioned separately and pinned by the Jenkinsfile. |
| `CODEOWNERS` | Ownership rules require the correct teams to review pipeline, policy, chart, and script changes. |
| `.gitignore` | Ignore rules keep build output, evidence, caches, and local secret files out of Git. |
| `CHANGELOG.md` | The changelog records repository changes so reviewers can trace what changed and why. |

## Placeholder register

Every placeholder below must be replaced or supplied through approved platform configuration before the first enterprise release. A placeholder is a deliberate configuration point, not a secret. Secret values must never replace a placeholder in Git; secrets are created in Jenkins credentials or the enterprise secret manager and referenced by credential identifier.

| Placeholder | Meaning in a full sentence | Who provides it | Example format | Where to replace it |
|---|---|---|---|---|
| `slack@REPLACE_ME_PINNED_VERSION` | This value pins the Slack shared library to one reviewed tag or commit so notification behaviour cannot change silently. | DevSecOps team after publishing the shared library. | `slack@v1.0.0` or `slack@<full-commit-sha>` | `Jenkinsfile` line 3, in the `@Library` annotation. |
| `REPLACE_ME_EPHEMERAL_AGENT_LABEL` | This Jenkins agent label selects a short-lived build agent with the required tools, and builds must not run on the Jenkins controller. | Platform engineering team. | `linux-devsecops-ephemeral` | `Jenkinsfile`, in `agent { label '...' }`. |
| `registry.example.com` | This is the private container registry host used for the application image and the approved base-image mirror. | Platform engineering team. | `registry.company.internal` | `Jenkinsfile` environment, `Dockerfile`, both Rego policies, `k8s_deployment_service.yaml`, and `charts/numeric-app/values.yaml`; every occurrence must match. |
| `registry.example.com/numeric-app` | This is the full application image repository inside the private registry. | Platform engineering and application team. | `registry.company.internal/payments/numeric-app` | `Jenkinsfile` `IMAGE_REPOSITORY`, `k8s_deployment_service.yaml`, and Helm `image.repository`. |
| `https://dev.example.com` | This is the public HTTPS address of the development application used by integration tests and ZAP. | Platform engineering team. | `https://numeric-app.dev.company.com` | `Jenkinsfile` `DEV_APPLICATION_URL`. |
| `https://app.example.com` | This is the public HTTPS address of the production application used by read-only production verification. | Platform engineering and product team. | `https://numeric-app.company.com` | `Jenkinsfile` `PROD_APPLICATION_URL`. |
| `https://sonar.example.com` | This is the HTTPS address of the enterprise SonarQube server. | DevSecOps or platform engineering team. | `https://sonarqube.company.internal` | `Jenkinsfile` `SONAR_HOST_URL`; the Jenkins SonarQube server configuration must use the same address. |
| `REPLACE_ME_HELM_CHART_PATH` | This value tells Jenkins where the Helm chart lives in the repository. | Application or DevSecOps team. | `charts/numeric-app` | `Jenkinsfile` `HELM_CHART_PATH`. |
| `REPLACE_ME_VALUES_DEV_FILE` | This value tells Jenkins which Helm values file describes the development environment. | Application or DevSecOps team. | `charts/numeric-app/values-dev.yaml` | `Jenkinsfile` `DEV_VALUES_FILE`. |
| `REPLACE_ME_VALUES_PROD_FILE` | This value tells Jenkins which Helm values file describes the production environment. | Application or DevSecOps team. | `charts/numeric-app/values-prod.yaml` | `Jenkinsfile` `PROD_VALUES_FILE`. |
| `REPLACE_ME_SONARQUBE_SERVER_NAME` | This is the exact name of the SonarQube server configured in Jenkins global tool or system configuration. | Jenkins administrator. | `Enterprise SonarQube` | `Jenkinsfile`, in `withSonarQubeEnv('...')`. |
| `sonar-maven-plugin:REPLACE_ME_PINNED_VERSION` | This pins the Sonar Maven scanner plugin version so analysis behaviour is reviewed and repeatable. | DevSecOps team. | `sonar-maven-plugin:4.0.0.4121` after compatibility testing | `Jenkinsfile`, in the SonarQube Maven command. |
| `REPLACE_ME_PROD_APPROVER_GROUP` | This Jenkins group or user list controls who may approve production promotion, and it must enforce separation of duties. | Release management and security team. | `prod-approvers` | `Jenkinsfile`, in the production `input` step `submitter` value. |
| `REPLACE_ME_BASE_IMAGE_DIGEST` | This digest identifies the exact approved Java 21 runtime image in the private registry mirror. | Platform engineering team after scanning and approving the base image. | A 64-character hexadecimal SHA-256 digest after `sha256:` | `Dockerfile`, in the `FROM` line. |
| `https://git.example.com/numeric-app` | This label records the source repository address for image traceability. | Application team. | `https://github.com/<owner>/<repository>` | `Dockerfile`, in the `org.opencontainers.image.source` label. |
| `REPLACE_ME_IMAGE_DIGEST` | This digest identifies the exact signed application image that policy scanners evaluate in the reference manifest. | Jenkins during a release, or DevSecOps for a reviewed reference manifest. | A 64-character hexadecimal SHA-256 digest after `sha256:` | `k8s_deployment_service.yaml`, in the container `image` value; Helm deployment receives the real digest from Jenkins at release time. |
| `REPLACE_ME_TEAM_NAME` | This is the owning team name recorded in Helm chart metadata. | Application team. | `Numeric Platform Team` | `charts/numeric-app/Chart.yaml`, under `maintainers`. |
| `replace-me-team@example.com` | This is the owning team contact address recorded in Helm chart metadata, written in valid email format so Helm lint can pass. | Application team. | `numeric-platform@company.com` | `charts/numeric-app/Chart.yaml`, under `maintainers`. |
| `REPLACE_ME_INGRESS_NAMESPACE` | This namespace name identifies the approved ingress or gateway namespace allowed to reach the application through NetworkPolicy. | Platform engineering team. | `ingress-nginx` | `charts/numeric-app/values.yaml`, under `networkPolicy.ingressNamespaceLabel`. |
| `REPLACE_ME_DEV_INGRESS_NAMESPACE` | This namespace name identifies the approved development ingress or gateway namespace. | Platform engineering team. | `ingress-nginx-dev` | `charts/numeric-app/values-dev.yaml`. |
| `REPLACE_ME_PROD_INGRESS_NAMESPACE` | This namespace name identifies the approved production ingress or gateway namespace. | Platform engineering team. | `ingress-nginx-prod` | `charts/numeric-app/values-prod.yaml`. |
| `ghcr.io/zaproxy/zaproxy:REPLACE_ME_PINNED_VERSION@sha256:REPLACE_ME_ZAP_DIGEST` | This value pins the exact ZAP scanner image version and digest used for DAST. | DevSecOps team after testing the scanner image. | `ghcr.io/zaproxy/zaproxy:2.16.0@sha256:<64-hex-digest>` | `zap.sh` default `ZAP_IMAGE`, or the Jenkins environment variable `ZAP_IMAGE`. |
| `@REPLACE_ME_ORG/devsecops-team` and the other team handles | These GitHub team handles define who must review security-sensitive files. | Repository administrator and team leads. | `@company/devsecops-team` | Every line of `CODEOWNERS`; branch protection must require code-owner review. |
| `REPLACE_ME_TEAM_OWNER` | This value names the team responsible for responding to pipeline notifications. | Application team. | `Numeric Platform Team` | `slack-shared-library/vars/sendNotification.groovy`, or Jenkins environment variable `TEAM_OWNER`. |
| `REPLACE_ME_RUNBOOK_URL` | This address points responders to the approved incident and rollback runbook. | Application and operations teams. | `https://runbooks.company.internal/numeric-app` | `slack-shared-library/vars/sendNotification.groovy`, or Jenkins environment variable `RUNBOOK_URL`. |
| `com.example` and `com.example.numeric` | These Java package names identify the sample application code and the PIT mutation target. | Application team. | `com.company.numeric` | `pom.xml` group and PIT configuration, and the `src/main/java` and `src/test/java` package paths if the package is renamed. |
| `numeric-app-dev` and `numeric-app-prod` | These dedicated Kubernetes namespaces isolate development and production workloads, quotas, RBAC, and network policy. | Platform engineering team. | `payments-dev` and `payments-prod` | `Jenkinsfile` namespace values, `k8s_deployment_service.yaml`, and Helm release namespace selection. |
| `databasePort: 5432` | This Helm value allows egress to the database port only when the application truly needs a database. | Application and platform engineering teams. | `5432` for PostgreSQL, or remove the rule when no database exists | `charts/numeric-app/values.yaml`, under `networkPolicy`. |

## Credential identifiers

Create these credentials in Jenkins or the enterprise secret manager. The repository contains identifiers only, and the values must be least-privilege, rotated, and auditable.

| Credential identifier | Purpose in a full sentence | Provided by |
|---|---|---|
| `sonar-token` | Jenkins injects this SonarQube token only during analysis so the scanner can authenticate without a committed secret. | SonarQube administrator and Jenkins administrator. |
| `registry-credentials` | Jenkins uses this username and password or token only for the private-registry push step. | Platform engineering team. |
| `cosign-private-key` | Jenkins provides the Cosign signing key as a protected file credential for image signing and attestation. | Security and platform engineering teams. |
| `cosign-public-key` | Jenkins provides the Cosign public key so the pipeline can verify the signature before deployment. | Security and platform engineering teams. |
| `kubeconfig-dev` | Jenkins uses this least-privilege kubeconfig file to deploy to the development namespace. | Platform engineering team. |
| `kubeconfig-prod` | Jenkins uses this separate least-privilege kubeconfig file to deploy to the production namespace after approval. | Platform engineering team. |
| `slack-webhook-url` | The Slack shared library reads the webhook address from this credential at notification time. | Operations team and Jenkins administrator. |

## Required Jenkins and agent capabilities

Jenkins must provide the Pipeline, Git, Credentials Binding, JUnit, JaCoCo, PIT mutation, SonarQube Scanner, OWASP Dependency-Check, Docker Pipeline or Docker Commons, Kubernetes CLI, HTML Publisher, Slack Notification, Timestamper, AnsiColor, and Workspace Cleanup capabilities used by the pipeline. The ephemeral agent must provide Git, Java 21, Maven, Docker client access to an approved builder, Trivy, Syft, Cosign, Conftest, Kubesec, Helm, kubectl, jq, curl, and Bash. Tool versions must be pinned in the agent image and reviewed through change control.

## Operating rules

- Protect the `main` branch with required pull-request review, code-owner review, status checks, signed commits where the organisation requires them, and no direct production promotion from feature branches.
- Treat every gate failure as a stop condition. Fix the cause, record a formal exception with owner and expiry only for a verified false positive, and rerun the pipeline.
- Promote the same signed digest from development to production. Never rebuild for production and never deploy a movable tag.
- Keep production approval separate from the person who requested the release where organisational policy requires separation of duties.
- Archive the evidence pack for every release, including test reports, scan reports, SBOM, provenance, image digest, CIS evidence, ZAP reports, approval record, and rollback result.
- Monitor the released service with metrics, logs, traces, alerts, runtime security detection, and a tested rollback runbook after deployment.

## Change control

Update `CHANGELOG.md` in the same pull request as any pipeline, policy, chart, script, or application change. A change to a security gate requires DevSecOps review, and a change to production approval, signing, registry, or cluster access requires security and platform review.


## Data Flow

```mermaid
flowchart TD
    GIT["Git repository<br/>reviewed commit and immutable image tag"] --> JENKINS["Jenkins enterprise pipeline"]
    JENKINS --> MAVEN["Maven build<br/>executable JAR"]
    MAVEN --> TESTS["JUnit tests · JaCoCo coverage · PIT mutation testing"]
    TESTS --> SONAR["SonarQube SAST and quality gate"]
    SONAR --> SUPPLY["OWASP Dependency-Check · Trivy<br/>OPA Conftest Dockerfile policy"]
    SUPPLY --> IMAGE["Container image build and final Trivy scan"]
    IMAGE --> REGISTRY["Private container registry<br/>immutable image digest"]
    REGISTRY --> SBOM["Syft SPDX SBOM and provenance attestation"]
    SBOM --> COSIGN["Cosign image signing and signature verification"]
    COSIGN --> K8SPOLICY["OPA Conftest Kubernetes policy<br/>Kubesec scoring · Trivy misconfiguration scan"]
    K8SPOLICY --> HELMDEV["Helm deployment to DEV<br/>signed digest and rollout verification"]
    HELMDEV --> INTEGRATION["DEV integration tests<br/>HTTPS readiness and business endpoint"]
    INTEGRATION --> ZAP["OWASP ZAP DAST<br/>HTML and JSON evidence"]
    ZAP --> APPROVAL["Controlled production approval"]
    APPROVAL --> CIS["CIS Kubernetes benchmark evidence"]
    CIS --> HELMPROD["Helm deployment to PROD<br/>same signed image digest"]
    HELMPROD --> PRODTEST["PROD integration tests and monitoring"]
    PRODTEST --> SLACK["Slack notification<br/>stage results and release evidence"]
    JENKINS -.->|"Failure at any gate"| SLACK
```

1. **Source and orchestration:** A reviewed Git commit triggers Jenkins, which derives the image tag from the full commit SHA so every artifact, report, and deployment can be traced to exact source code.
2. **Build and test evidence:** Jenkins builds the service with Maven, then runs JUnit tests, JaCoCo line-coverage measurement, and PIT mutation testing to verify both behavior and test effectiveness before promotion.
3. **Code and supply-chain gates:** SonarQube performs SAST and enforces the quality gate. OWASP Dependency-Check scans libraries, Trivy scans the pinned base image, and OPA Conftest enforces Dockerfile policy in parallel; every branch must pass.
4. **Signed, traceable artifact:** Jenkins builds the final container image, rescans it with Trivy, pushes it to the private registry, captures the immutable digest, generates an SPDX SBOM with Syft, attaches SBOM and provenance attestations, and signs and verifies the digest with Cosign.
5. **Kubernetes policy assurance:** Before deployment, OPA Conftest checks the Kubernetes manifests against enterprise policy, Kubesec scores the Deployment, and Trivy checks Kubernetes misconfiguration in parallel.
6. **DEV deployment and verification:** Helm deploys the signed image digest to the DEV namespace, Jenkins verifies rollout status, and integration tests confirm HTTPS readiness and the expected business-endpoint response. Failure triggers rollback.
7. **Dynamic security testing:** OWASP ZAP baseline DAST tests the running DEV application from the outside within the approved scope and produces HTML and JSON evidence for security review.
8. **Controlled production promotion:** Production release requires explicit approval and current CIS Kubernetes benchmark evidence, ensuring the target cluster compliance posture is reviewed before promotion.
9. **PROD deployment and monitoring:** Helm promotes the same signed image digest to PROD, production integration tests verify the service, and monitoring confirms health and release stability.
10. **Notification and audit trail:** Slack notifications report stage outcomes, failures, and release status through the shared library, while Jenkins retains the build, scan, SBOM, signature, deployment, and compliance evidence for audit.
