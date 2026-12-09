#!/usr/bin/env bash
# Usage: deploy-asg.sh <asg-name> <app-url> <expected-version>
#
# Rolls the Auto Scaling Group onto the newest image and PROVES the rollout worked:
#   1. starts a rolling instance refresh (new instances launch first, old ones leave after
#      the load balancer reports the new ones healthy, so there is no downtime)
#   2. waits for the refresh to finish and fails on Failed/Cancelled/Rollback states
#   3. polls the public URL until "/" reports the expected version (the commit SHA baked
#      into the image), so a green pipeline means the new code is really serving traffic
set -euo pipefail

ASG_NAME="${1:?usage: $0 <asg-name> <app-url> <expected-version>}"
APP_URL="${2:?usage: $0 <asg-name> <app-url> <expected-version>}"
EXPECTED_VERSION="${3:?usage: $0 <asg-name> <app-url> <expected-version>}"

REFRESH_TIMEOUT="${REFRESH_TIMEOUT:-1200}"
VERIFY_TIMEOUT="${VERIFY_TIMEOUT:-300}"
POLL_INTERVAL="${POLL_INTERVAL:-15}"
INSTANCE_WARMUP="${INSTANCE_WARMUP:-120}"

log() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

log "Starting rolling instance refresh on ${ASG_NAME}"
REFRESH_ID="$(aws autoscaling start-instance-refresh \
  --auto-scaling-group-name "${ASG_NAME}" \
  --preferences "{\"MinHealthyPercentage\":100,\"MaxHealthyPercentage\":200,\"InstanceWarmup\":${INSTANCE_WARMUP}}" \
  --query InstanceRefreshId --output text)"
log "Instance refresh id: ${REFRESH_ID}"

deadline=$((SECONDS + REFRESH_TIMEOUT))
refresh_ok=0
while ((SECONDS < deadline)); do
  status="$(aws autoscaling describe-instance-refreshes \
    --auto-scaling-group-name "${ASG_NAME}" \
    --instance-refresh-ids "${REFRESH_ID}" \
    --query 'InstanceRefreshes[0].Status' --output text)"
  log "Refresh status: ${status}"
  case "${status}" in
    Successful)
      refresh_ok=1
      break
      ;;
    Failed | Cancelled | Cancelling | RollbackInProgress | RollbackSuccessful | RollbackFailed)
      die "Instance refresh ended with status ${status}"
      ;;
    *)
      sleep "${POLL_INTERVAL}"
      ;;
  esac
done
((refresh_ok == 1)) || die "Timed out after ${REFRESH_TIMEOUT}s waiting for the instance refresh"

log "Verifying ${APP_URL} serves version ${EXPECTED_VERSION}"
deadline=$((SECONDS + VERIFY_TIMEOUT))
while ((SECONDS < deadline)); do
  body="$(curl -fsS --max-time 5 "${APP_URL}/" 2>/dev/null || true)"
  version="$(printf '%s' "${body}" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')"
  if [[ "${version}" == "${EXPECTED_VERSION}" ]]; then
    curl -fsS --max-time 5 "${APP_URL}/health" > /dev/null || die "Version matches but /health failed"
    log "Deploy verified: ${APP_URL} is serving ${EXPECTED_VERSION} and is healthy"
    exit 0
  fi
  log "Currently serving '${version:-nothing}', waiting"
  sleep "${POLL_INTERVAL}"
done
die "Timed out after ${VERIFY_TIMEOUT}s: ${APP_URL} never reported version ${EXPECTED_VERSION}"
