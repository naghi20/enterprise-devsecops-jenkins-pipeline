# Changelog

## 1.0.0 - 2026-12-27

### Added

- Added the enterprise Jenkins declarative pipeline with build, unit test, coverage, mutation, SAST, dependency, image, policy, Kubernetes, DAST, approval, CIS evidence, deployment, verification, evidence, and Slack stages in the defined order.
- Added the Spring Boot numeric service, actuator readiness configuration, unit tests, and HTTP integration tests so the repository builds as a complete application.
- Added the digest-pinned Dockerfile pattern, Docker context exclusions, OPA Conftest policies, reference Kubernetes manifest, and Helm chart with dedicated namespaces, security contexts, resources, probes, service account, network policy, and required image digest.
- Added Trivy, integration, ZAP, CIS evidence, and production verification scripts with fail-closed exit codes.
- Added the Slack shared-library source with credential-identifier-based webhook access.
- Added the enterprise README with repository structure, delivery flow, placeholder register, credential identifiers, required platform capabilities, operating rules, and change control.

### Changed

- Updated PIT to version `1.31.1` and the PIT JUnit 5 plugin to version `1.2.3` after the older PIT version failed during coverage generation on Java 21.
- Limited PIT mutation targets to the numeric business controller and fast unit tests, while Spring context behaviour remains proven by JUnit, JaCoCo, and integration tests.
- Changed the Helm maintainer email placeholder to valid email format so Helm lint can validate the chart before enterprise values are supplied.
- Changed the Jenkins Kubesec gate to select the Deployment score explicitly instead of assuming the Deployment is the first document in the report.
- Added explicit Trivy timeouts and version-check suppression to Jenkins Trivy commands so scanner behaviour is deterministic in enterprise execution.
- Removed the ineffective JAR exception from `.gitignore` so build artifacts cannot be committed accidentally.

### Security

- Removed privileged Docker build, environment printing, public YAML scanning, movable production tags, default-namespace deployment, and unapproved production promotion from the delivery design.
- Required private-registry digest promotion, final-image scanning, SBOM generation, Cosign signing and verification, provenance attestation, fresh CIS evidence, controlled approval, and archived evidence for production release.
