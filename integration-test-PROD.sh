#!/usr/bin/env bash
# Read-only production verification after rollout.
# This script must never create, update, or delete production data.
set -euo pipefail

APPLICATION_URL="${APPLICATION_URL:?APPLICATION_URL must be injected by Jenkins}"
APPLICATION_URI="${APPLICATION_URI:-/increment/99}"
EXPECTED_RESPONSE="${EXPECTED_RESPONSE:-100}"
HEALTH_PATH="${HEALTH_PATH:-/actuator/health/readiness}"
MAX_ATTEMPTS="${MAX_ATTEMPTS:-30}"
SLEEP_SECONDS="${SLEEP_SECONDS:-5}"

case "${APPLICATION_URL}" in
  https://*) ;;
  *)
    echo "Production APPLICATION_URL must use HTTPS: ${APPLICATION_URL}" >&2
    exit 1
    ;;
esac

echo "Waiting for PROD health endpoint: ${APPLICATION_URL}${HEALTH_PATH}"
for attempt in $(seq 1 "${MAX_ATTEMPTS}"); do
  if curl -fsS --max-time 5 \
      "${APPLICATION_URL}${HEALTH_PATH}" >/dev/null; then
    echo "Production health endpoint is ready after attempt ${attempt}."
    break
  fi
  if [[ "${attempt}" -eq "${MAX_ATTEMPTS}" ]]; then
    echo "Production health endpoint did not become ready in time." >&2
    exit 1
  fi
  sleep "${SLEEP_SECONDS}"
done

echo "Calling PROD read-only endpoint: ${APPLICATION_URL}${APPLICATION_URI}"
RESPONSE="$(curl -fsS --max-time 10 \
  "${APPLICATION_URL}${APPLICATION_URI}")"

echo "Response received: ${RESPONSE}"
if [[ "${RESPONSE}" != *"${EXPECTED_RESPONSE}"* ]]; then
  echo "Expected production response to contain: ${EXPECTED_RESPONSE}" >&2
  exit 1
fi

echo "PROD integration test passed."
