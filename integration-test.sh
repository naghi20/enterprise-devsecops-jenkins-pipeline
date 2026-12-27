#!/usr/bin/env bash
# Integration test for the running DEV application.
# APPLICATION_URL is injected by Jenkins. It must be an HTTPS address.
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
    echo "APPLICATION_URL must use HTTPS: ${APPLICATION_URL}" >&2
    exit 1
    ;;
esac

# Optional short-lived test token injected from a Jenkins credential ID.
# The value is never printed and never committed to Git.
AUTH_HEADER=()
if [[ -n "${TEST_AUTH_TOKEN:-}" ]]; then
  AUTH_HEADER=(-H "Authorization: Bearer ${TEST_AUTH_TOKEN}")
fi

echo "Waiting for DEV health endpoint: ${APPLICATION_URL}${HEALTH_PATH}"
for attempt in $(seq 1 "${MAX_ATTEMPTS}"); do
  if curl -fsS --max-time 5 "${AUTH_HEADER[@]}" \
      "${APPLICATION_URL}${HEALTH_PATH}" >/dev/null; then
    echo "Health endpoint is ready after attempt ${attempt}."
    break
  fi
  if [[ "${attempt}" -eq "${MAX_ATTEMPTS}" ]]; then
    echo "Health endpoint did not become ready in time." >&2
    exit 1
  fi
  sleep "${SLEEP_SECONDS}"
done

echo "Calling DEV business endpoint: ${APPLICATION_URL}${APPLICATION_URI}"
RESPONSE="$(curl -fsS --max-time 10 "${AUTH_HEADER[@]}" \
  "${APPLICATION_URL}${APPLICATION_URI}")"

echo "Response received: ${RESPONSE}"
if [[ "${RESPONSE}" != *"${EXPECTED_RESPONSE}"* ]]; then
  echo "Expected response to contain: ${EXPECTED_RESPONSE}" >&2
  exit 1
fi

echo "DEV integration test passed."
