#!/usr/bin/env bash
# The CLI version and checksum are pinned in two files (the composite action
# and the reusable publish workflow, which carries its own copy of the install
# step because a called workflow cannot use its own repository's composite
# action). They must agree, and every third-party action must be pinned to a
# commit with a comment naming its exact vX.Y.Z release tag.
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")/.."

pin() {
  grep -E "^[[:space:]]*$1:" "$2" | head -n1 | awk '{print $2}' || true
}

version_action=$(pin SITECMD_CLI_VERSION action.yml)
sha_action=$(pin SITECMD_CLI_SHA256 action.yml)
if [ -f .github/workflows/publish.yml ]; then
  version_publish=$(pin SITECMD_CLI_VERSION .github/workflows/publish.yml)
  sha_publish=$(pin SITECMD_CLI_SHA256 .github/workflows/publish.yml)
  if [ -z "$version_action" ] || [ "$version_action" != "$version_publish" ]; then
    echo "SITECMD_CLI_VERSION is missing or differs between action.yml and publish.yml" >&2
    exit 1
  fi
  if [ -z "$sha_action" ] || [ "$sha_action" != "$sha_publish" ]; then
    echo "SITECMD_CLI_SHA256 is missing or differs between action.yml and publish.yml" >&2
    exit 1
  fi
else
  [ -n "$version_action" ] || { echo "SITECMD_CLI_VERSION is missing from action.yml" >&2; exit 1; }
  [ -n "$sha_action" ] || { echo "SITECMD_CLI_SHA256 is missing from action.yml" >&2; exit 1; }
  echo "publish.yml not present yet; pins checked in action.yml only"
fi
[[ "$sha_action" =~ ^[0-9a-f]{64}$ ]] || { echo "SITECMD_CLI_SHA256 is not a sha256 hex digest" >&2; exit 1; }
if [[ "$sha_action" =~ ^0{64}$ ]]; then
  if [ "${SITECMD_ALLOW_PLACEHOLDER_DIGEST:-}" = "1" ]; then
    echo "SITECMD_CLI_SHA256 is the placeholder digest; set it to the release digest before tagging"
  else
    echo "SITECMD_CLI_SHA256 is the placeholder digest; set it to the digest of the CLI release, or set SITECMD_ALLOW_PLACEHOLDER_DIGEST=1 to check everything else before that release exists" >&2
    exit 1
  fi
fi
workflows=(.github/workflows/*.yml .github/workflows/*.yaml)
if grep -nE '^[[:space:]]*(- )?uses:[[:space:]]*[^./][^@]*@' action.yml ${workflows[@]+"${workflows[@]}"} | grep -vE '@[0-9a-f]{40}( #.*)?$'; then
  echo "every third-party action must be pinned to a 40-character commit SHA" >&2
  exit 1
fi
if grep -nE '^[[:space:]]*(- )?uses:[[:space:]]*[^./][^@]*@[0-9a-f]{40}' action.yml ${workflows[@]+"${workflows[@]}"} | grep -vE '@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "every commit pin needs a trailing # vX.Y.Z comment naming its exact release tag" >&2
  exit 1
fi
echo "pins agree: sitecmd $version_action"
