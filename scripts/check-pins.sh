#!/usr/bin/env bash
# The CLI version and checksum are pinned in two files (the composite action
# and the reusable publish workflow, which cannot reference this repository's
# own not-yet-committed SHA). They must agree, and every third-party action
# must be pinned to a commit.
set -euo pipefail
cd "$(dirname "$0")/.."
version_action=$(grep -E '^\s*SITECMD_CLI_VERSION:' action.yml | head -n1 | awk '{print $2}' || true)
sha_action=$(grep -E '^\s*SITECMD_CLI_SHA256:' action.yml | head -n1 | awk '{print $2}' || true)
if [ -f .github/workflows/publish.yml ]; then
  version_publish=$(grep -E '^\s*SITECMD_CLI_VERSION:' .github/workflows/publish.yml | head -n1 | awk '{print $2}' || true)
  sha_publish=$(grep -E '^\s*SITECMD_CLI_SHA256:' .github/workflows/publish.yml | head -n1 | awk '{print $2}' || true)
  [ -n "$version_action" ] && [ "$version_action" = "$version_publish" ] || { echo "SITECMD_CLI_VERSION differs between action.yml and publish.yml" >&2; exit 1; }
  [ -n "$sha_action" ] && [ "$sha_action" = "$sha_publish" ] || { echo "SITECMD_CLI_SHA256 differs between action.yml and publish.yml" >&2; exit 1; }
else
  [ -n "$version_action" ] || { echo "SITECMD_CLI_VERSION is missing from action.yml" >&2; exit 1; }
  [ -n "$sha_action" ] || { echo "SITECMD_CLI_SHA256 is missing from action.yml" >&2; exit 1; }
  echo "publish.yml not present yet; pins checked in action.yml only"
fi
[[ "$sha_action" =~ ^[0-9a-f]{64}$ ]] || { echo "SITECMD_CLI_SHA256 is not a sha256 hex digest" >&2; exit 1; }
if grep -nE '^\s*(- )?uses:\s*[^./][^@]*@' action.yml .github/workflows/*.yml | grep -vE '@[0-9a-f]{40}( #.*)?$'; then
  echo "every third-party action must be pinned to a 40-character commit SHA" >&2
  exit 1
fi
echo "pins agree: sitecmd $version_action"
