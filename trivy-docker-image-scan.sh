#!/usr/bin/env bash
# Scan the pinned base image named in the Dockerfile.
# Exit code 0 means the base image passed policy.
# Exit code 1 means Jenkins must stop the pipeline.
set -euo pipefail

DOCKERFILE="${DOCKERFILE:-Dockerfile}"
REPORT_DIR="${REPORT_DIR:-reports}"
REPORT_FILE="${REPORT_DIR}/trivy-base-image.json"

mkdir -p "${REPORT_DIR}"

if [[ ! -f "${DOCKERFILE}" ]]; then
  echo "Dockerfile not found: ${DOCKERFILE}" >&2
  exit 1
fi

# Read the first FROM image. Build arguments in FROM are not allowed here,
# because the scanned base image must be visible in the reviewed Dockerfile.
BASE_IMAGE="$(awk 'toupper($1) == "FROM" {print $2; exit}' "${DOCKERFILE}")"

if [[ -z "${BASE_IMAGE}" ]]; then
  echo "No FROM image found in ${DOCKERFILE}" >&2
  exit 1
fi

if [[ "${BASE_IMAGE}" == *":latest"* ]]; then
  echo "Base image must not use the latest tag: ${BASE_IMAGE}" >&2
  exit 1
fi

if [[ "${BASE_IMAGE}" != *"@sha256:"* ]]; then
  echo "Base image must be pinned by sha256 digest: ${BASE_IMAGE}" >&2
  exit 1
fi

echo "Scanning pinned base image: ${BASE_IMAGE}"

# HIGH and CRITICAL findings with an available fix fail the gate.
# Unfixed findings are still reported in the JSON evidence for risk review.
trivy image \
  --exit-code 1 \
  --severity HIGH,CRITICAL \
  --ignore-unfixed \
  --format json \
  --output "${REPORT_FILE}" \
  "${BASE_IMAGE}"

echo "Trivy base image scan passed. Evidence: ${REPORT_FILE}"
