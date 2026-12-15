#!/usr/bin/env bash
# CorpayssDesk: notarize a DMG with `xcrun notarytool` and staple the ticket.
#
# Usage: corpayss-macos-notarize.sh <dmg> <key.p8> <key-id> <issuer-id>
#
# Submits once, logs the submission id, then waits in 30-minute slices. A timeout does
# NOT resubmit: the same id is checked with `notarytool info` and waited on again
# (first submissions can take long). "Invalid"/"Rejected" prints `notarytool log` and fails.

set -euo pipefail

dmg=$1
key_path=$2
key_id=$3
issuer_id=$4

max_waits=${NOTARY_MAX_WAITS:-4}   # 4 x 30 min
wait_timeout=${NOTARY_WAIT_TIMEOUT:-30m}

notary() {
  xcrun notarytool "$@" --key "$key_path" --key-id "$key_id" --issuer "$issuer_id"
}

echo "Submitting $dmg for notarization"
submit_json=$(notary submit "$dmg" --output-format json)
submission_id=$(printf '%s' "$submit_json" | jq -r '.id // empty')
if [[ -z "$submission_id" ]]; then
  echo "::error::notarytool submit returned no submission id"
  printf '%s\n' "$submit_json"
  exit 1
fi
echo "Notarization submission id: $submission_id"
echo "NOTARY_SUBMISSION_ID=$submission_id" >> "${GITHUB_ENV:-/dev/null}"

status=""
for ((i = 1; i <= max_waits; i++)); do
  echo "Waiting for $submission_id (attempt $i of $max_waits, timeout $wait_timeout)"
  if notary wait "$submission_id" --timeout "$wait_timeout" --output-format json > "$RUNNER_TEMP/notary-wait.json"; then
    :
  fi
  status=$(notary info "$submission_id" --output-format json | jq -r '.status // empty')
  echo "Status of $submission_id: ${status:-unknown}"
  case "$status" in
    Accepted) break ;;
    "In Progress"|"") continue ;;
    *) break ;;
  esac
done

if [[ "$status" != "Accepted" ]]; then
  echo "::error::Notarization of $dmg ended with status '${status:-unknown}' (submission $submission_id)"
  echo "::group::notarytool log $submission_id"
  notary log "$submission_id" || true
  echo "::endgroup::"
  exit 1
fi

echo "Stapling $dmg"
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
