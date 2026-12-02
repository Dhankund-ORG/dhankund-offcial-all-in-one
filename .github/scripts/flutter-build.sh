#!/usr/bin/env bash
# Run a Flutter build, retrying only when the failure looks like a transient
# network problem.
#
# GitHub runners share Maven Central and the Flutter/Gradle hosts with the rest
# of the world. When several jobs start together, the first Gradle run can fail
# with HTTP 429 ("Too Many Requests") or a dropped connection and take the whole
# build with it, even though a retry succeeds. Real code failures must still
# fail fast, so the output is inspected before retrying.
#
# Usage: flutter-build.sh flutter build apk --release ...
set -uo pipefail

attempts="${FLUTTER_BUILD_ATTEMPTS:-3}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

transient_pattern='Could not GET|Could not resolve|Could not download|Could not HEAD|429|Too Many Requests|Connection (reset|refused|timed out)|Read timed out|Temporary failure in name resolution|network is unreachable|unexpected end of stream|Remote host terminated the handshake'

attempt=1
while :; do
  echo "::group::flutter build (attempt $attempt/$attempts)"
  "$@" 2>&1 | tee "$log"
  status="${PIPESTATUS[0]}"
  echo "::endgroup::"

  if [ "$status" -eq 0 ]; then
    exit 0
  fi

  if [ "$attempt" -ge "$attempts" ]; then
    echo "Build failed after $attempt attempt(s); giving up." >&2
    exit "$status"
  fi

  if ! grep -qiE "$transient_pattern" "$log"; then
    echo "Build failed for a non-network reason; not retrying." >&2
    exit "$status"
  fi

  delay=$((attempt * 30))
  echo "Transient network failure detected; retrying in ${delay}s." >&2
  sleep "$delay"
  attempt=$((attempt + 1))
done
