#!/bin/sh
# Smoke test the deployment. Usage: sh smoke.sh [base-url]
set -e
BASE="${1:-http://172.16.0.132:18080}"   # API via nginx
STUDIO="${2:-http://172.16.0.132:13000}"
KEY=$(grep '^ANON_KEY=' .env | cut -d= -f2-)
fail=0

check() { # check <label> <expected-code> <curl-args...>
  label="$1"; want="$2"; shift 2
  got=$(curl -s -o /dev/null -w '%{http_code}' "$@")
  if [ "$got" = "$want" ]; then
    echo "ok   $label ($got)"
  else
    echo "FAIL $label: got $got, want $want"; fail=1
  fi
}

check "nginx serves API paths only"  404 "$BASE/"
check "studio (direct)"              200 "$STUDIO/"
check "rest"                         200 -H "apikey: $KEY" "$BASE/rest/v1/"
check "auth health"                  200 -H "apikey: $KEY" "$BASE/auth/v1/health"
check "storage (needs auth)"         400 -H "apikey: $KEY" "$BASE/storage/v1/bucket"
check "functions"                    200 -H "Authorization: Bearer $KEY" "$BASE/functions/v1/hello"

exit $fail
