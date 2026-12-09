#!/usr/bin/env bash
# Tests scripts/deploy-asg.sh with stubbed `aws` and `curl`, so no AWS account is needed.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
mkdir -p "${TMP}/bin"

cat > "${TMP}/bin/aws" <<'STUB'
#!/usr/bin/env bash
case "$2" in
  start-instance-refresh)     echo "refresh-123" ;;
  describe-instance-refreshes) echo "${STUB_REFRESH_STATUS:-Successful}" ;;
  *) echo "unexpected aws call: $*" >&2; exit 2 ;;
esac
STUB
cat > "${TMP}/bin/curl" <<'STUB'
#!/usr/bin/env bash
url="${*: -1}"
case "${url}" in
  */health) echo '{"status":"ok"}' ;;
  *)        echo "{\"service\":\"cloudforge\",\"version\":\"${STUB_VERSION:-}\"}" ;;
esac
STUB
chmod +x "${TMP}/bin/aws" "${TMP}/bin/curl"
export PATH="${TMP}/bin:${PATH}" POLL_INTERVAL=1 VERIFY_TIMEOUT=3 REFRESH_TIMEOUT=3

failures=0
expect() { # name, expected exit (0 or nonzero), then env assignments run the script
  local name="$1" want="$2"; shift 2
  if env "$@" "${ROOT}/scripts/deploy-asg.sh" my-asg http://example.test abc123 > "${TMP}/out.log" 2>&1; then rc=0; else rc=1; fi
  if [[ "${rc}" == "${want}" ]]; then echo "PASS: ${name}"; else echo "FAIL: ${name}"; cat "${TMP}/out.log"; failures=$((failures + 1)); fi
}

expect "successful refresh and matching version succeeds"   0 STUB_REFRESH_STATUS=Successful STUB_VERSION=abc123
expect "failed refresh fails the deploy"                    1 STUB_REFRESH_STATUS=Failed      STUB_VERSION=abc123
expect "rolled-back refresh fails the deploy"               1 STUB_REFRESH_STATUS=RollbackSuccessful STUB_VERSION=abc123
expect "refresh that never finishes times out"              1 STUB_REFRESH_STATUS=InProgress  STUB_VERSION=abc123
expect "old version still serving fails verification"       1 STUB_REFRESH_STATUS=Successful  STUB_VERSION=oldsha

[[ ${failures} -eq 0 ]] && echo "ALL TESTS PASSED" || { echo "${failures} failed"; exit 1; }
