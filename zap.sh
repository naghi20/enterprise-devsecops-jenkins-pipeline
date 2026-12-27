#!/usr/bin/env bash
# OWASP ZAP baseline DAST against the DEV application only.
# APPLICATION_URL is injected by Jenkins and must be the DEV HTTPS address.
set -euo pipefail

APPLICATION_URL="${APPLICATION_URL:?APPLICATION_URL must be injected by Jenkins}"
REPORT_DIR="${REPORT_DIR:-reports}"
# Pin the ZAP image by tested version and digest before the first real run.
ZAP_IMAGE="${ZAP_IMAGE:-ghcr.io/zaproxy/zaproxy:REPLACE_ME_PINNED_VERSION@sha256:REPLACE_ME_ZAP_DIGEST}"
ZAP_ALLOW_WARNINGS="${ZAP_ALLOW_WARNINGS:-false}"

case "${APPLICATION_URL}" in
  https://*) ;;
  *)
    echo "ZAP target must use HTTPS: ${APPLICATION_URL}" >&2
    exit 1
    ;;
esac

mkdir -p "${REPORT_DIR}"

echo "Running ZAP baseline scan against DEV target: ${APPLICATION_URL}"

# ZAP baseline exit codes: 0 pass, 1 fail findings, 2 warning findings,
# 3 other error. The reports are written before the exit code is judged.
set +e
docker run --rm \
  -v "${PWD}/${REPORT_DIR}:/zap/wrk:rw" \
  "${ZAP_IMAGE}" \
  zap-baseline.py \
    -t "${APPLICATION_URL}" \
    -r zap-report.html \
    -J zap-report.json \
    -I
ZAP_EXIT_CODE=$?
set -e

if [[ ! -f "${REPORT_DIR}/zap-report.json" ]]; then
  echo "ZAP JSON report was not created. The DAST gate cannot be trusted." >&2
  exit 1
fi

case "${ZAP_EXIT_CODE}" in
  0)
    echo "ZAP scan passed with no fail or warning findings."
    ;;
  1)
    echo "ZAP found failure-level findings. Fix them and rerun against DEV." >&2
    exit 1
    ;;
  2)
    if [[ "${ZAP_ALLOW_WARNINGS}" == "true" ]]; then
      echo "ZAP warnings accepted by reviewed exception. See the HTML report."
    else
      echo "ZAP found warning findings. Fix them or record a reviewed exception." >&2
      exit 1
    fi
    ;;
  *)
    echo "ZAP scan ended with error code ${ZAP_EXIT_CODE}. See the reports." >&2
    exit 1
    ;;
esac

echo "ZAP evidence: ${REPORT_DIR}/zap-report.html and ${REPORT_DIR}/zap-report.json"
