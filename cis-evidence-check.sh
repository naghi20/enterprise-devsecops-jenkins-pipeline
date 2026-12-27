#!/usr/bin/env bash
# Check fresh CIS evidence produced by the scheduled compliance job.
# Usage: cis-evidence-check.sh <master|etcd|kubelet> <output-report-path>
set -euo pipefail

COMPONENT="${1:?Component is required: master, etcd, or kubelet}"
OUTPUT_REPORT="${2:?Output report path is required}"
CIS_EVIDENCE_DIR="${CIS_EVIDENCE_DIR:-cis-evidence}"
CIS_MAX_AGE_HOURS="${CIS_MAX_AGE_HOURS:-24}"
CIS_ALLOWED_FAILS="${CIS_ALLOWED_FAILS:-0}"
CIS_REQUIRE_METADATA="${CIS_REQUIRE_METADATA:-false}"
CIS_CLUSTER_NAME="${CIS_CLUSTER_NAME:-}"

case "${COMPONENT}" in
  master|etcd|kubelet) ;;
  *)
    echo "Unknown CIS component: ${COMPONENT}" >&2
    exit 1
    ;;
esac

EVIDENCE_FILE="${CIS_EVIDENCE_DIR}/cis-${COMPONENT}.json"
METADATA_FILE="${CIS_EVIDENCE_DIR}/cis-${COMPONENT}.metadata.json"

if [[ ! -f "${EVIDENCE_FILE}" ]]; then
  echo "CIS evidence not found: ${EVIDENCE_FILE}" >&2
  echo "The scheduled kube-bench compliance job must publish it first." >&2
  exit 1
fi

# Freshness check: stale evidence cannot prove today's cluster configuration.
NOW_EPOCH="$(date +%s)"
FILE_EPOCH="$(stat -c %Y "${EVIDENCE_FILE}")"
AGE_HOURS=$(( (NOW_EPOCH - FILE_EPOCH) / 3600 ))
if [[ "${AGE_HOURS}" -gt "${CIS_MAX_AGE_HOURS}" ]]; then
  echo "CIS ${COMPONENT} evidence is ${AGE_HOURS} hours old." >&2
  echo "Maximum allowed age is ${CIS_MAX_AGE_HOURS} hours." >&2
  exit 1
fi

# The evidence must be valid JSON before any number inside it is trusted.
if ! jq empty "${EVIDENCE_FILE}" >/dev/null 2>&1; then
  echo "CIS ${COMPONENT} evidence is not valid JSON." >&2
  exit 1
fi

# Optional metadata proves which cluster produced the evidence and when.
if [[ "${CIS_REQUIRE_METADATA}" == "true" ]]; then
  if [[ ! -f "${METADATA_FILE}" ]]; then
    echo "CIS metadata not found: ${METADATA_FILE}" >&2
    exit 1
  fi
  EVIDENCE_CLUSTER="$(jq -r '.cluster_name // empty' "${METADATA_FILE}")"
  if [[ -z "${EVIDENCE_CLUSTER}" ]]; then
    echo "CIS metadata has no cluster_name." >&2
    exit 1
  fi
  if [[ -n "${CIS_CLUSTER_NAME}" && "${EVIDENCE_CLUSTER}" != "${CIS_CLUSTER_NAME}" ]]; then
    echo "CIS evidence belongs to cluster ${EVIDENCE_CLUSTER}, not ${CIS_CLUSTER_NAME}." >&2
    exit 1
  fi
fi

# kube-bench JSON contains total_fail values. Sum every total_fail in the
# document. Missing totals mean an unknown format, which must fail closed.
TOTAL_FAIL="$(jq '[.. | objects | .total_fail? // empty] | if length == 0 then empty else add end' "${EVIDENCE_FILE}")"
if [[ -z "${TOTAL_FAIL}" ]]; then
  echo "CIS ${COMPONENT} evidence has no total_fail value. Format is unknown." >&2
  exit 1
fi

echo "CIS ${COMPONENT} evidence age: ${AGE_HOURS} hours"
echo "CIS ${COMPONENT} total failed checks: ${TOTAL_FAIL}"
echo "Allowed failed checks: ${CIS_ALLOWED_FAILS}"

if [[ "${TOTAL_FAIL}" -gt "${CIS_ALLOWED_FAILS}" ]]; then
  echo "CIS ${COMPONENT} gate failed. Platform team must remediate and rerun kube-bench." >&2
  exit 1
fi

mkdir -p "$(dirname "${OUTPUT_REPORT}")"
cp "${EVIDENCE_FILE}" "${OUTPUT_REPORT}"
echo "CIS ${COMPONENT} evidence accepted and copied to ${OUTPUT_REPORT}"
