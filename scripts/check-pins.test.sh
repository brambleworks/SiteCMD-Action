#!/usr/bin/env bash
# Exercises scripts/check-pins.sh against copies of this tree with one thing
# wrong at a time. Every case asserts the exit status the check workflow relies
# on: 0 when the pins are sound, 1 when they are not. Each copy gets its digest
# rewritten first, so the cases keep their meaning after a release replaces the
# placeholder.
set -euo pipefail
cd "$(dirname "$0")/.."
tree_root=$(pwd)

work=$(mktemp -d "${TMPDIR:-/tmp}/sitecmd-check-pins.XXXXXX")
trap 'rm -rf "$work"' EXIT

placeholder_digest=0000000000000000000000000000000000000000000000000000000000000000
release_digest=1111111111111111111111111111111111111111111111111111111111111111
cases=0
failures=0

set_digest() {
  local digest=$1 file
  shift
  for file in "$@"; do
    sed -E -i.bak "s|^([[:space:]]*SITECMD_CLI_SHA256:).*|\1 $digest|" "$file"
    rm -f "$file.bak"
  done
}

unpin_checkout() {
  sed -E -i.bak 's|(uses:[[:space:]]*actions/checkout@)[0-9a-f]{40}.*|\1main|' "$1"
  rm -f "$1.bak"
}

mutate_nothing() { :; }

mutate_version() {
  sed -E -i.bak 's|^([[:space:]]*SITECMD_CLI_VERSION:).*|\1 0.0.0-test|' .github/workflows/publish.yml
  rm -f .github/workflows/publish.yml.bak
}

mutate_unpinned() { unpin_checkout .github/workflows/ci.yml; }

mutate_unpinned_yaml() {
  cp .github/workflows/ci.yml .github/workflows/extra.yaml
  unpin_checkout .github/workflows/extra.yaml
}

mutate_missing_key() {
  grep -v 'SITECMD_CLI_SHA256:' .github/workflows/publish.yml > publish.trimmed
  mv publish.trimmed .github/workflows/publish.yml
}

mutate_major_comment() {
  sed -E -i.bak 's|(actions/checkout@[0-9a-f]{40}) # v[0-9.]+|\1 # v7|' .github/workflows/ci.yml
  rm -f .github/workflows/ci.yml.bak
}

mutate_no_comment() {
  sed -E -i.bak 's|(actions/checkout@[0-9a-f]{40}) # v[0-9.]+|\1|' .github/workflows/ci.yml
  rm -f .github/workflows/ci.yml.bak
}

mutate_branch_comment() {
  sed -E -i.bak 's|(actions/upload-artifact@[0-9a-f]{40}) # v[0-9.]+|\1 # main|' action.yml
  rm -f action.yml.bak
}

mutate_no_publish() { rm -f .github/workflows/publish.yml; }

mutate_placeholder() { set_digest "$placeholder_digest" action.yml .github/workflows/publish.yml; }

run_case() {
  local name=$1 expected=$2 override=$3 mutate=$4
  local dir="$work/case" out="$work/out.txt" status=0
  cases=$((cases + 1))
  rm -rf "$dir"
  mkdir -p "$dir/.github/workflows" "$dir/scripts"
  cp "$tree_root/action.yml" "$dir/action.yml"
  cp -R "$tree_root/.github/workflows/." "$dir/.github/workflows/"
  cp "$tree_root/scripts/check-pins.sh" "$dir/scripts/check-pins.sh"
  (
    cd "$dir"
    set_digest "$release_digest" action.yml .github/workflows/publish.yml
    "$mutate"
  )
  if [ "$override" = with-override ]; then
    ( cd "$dir" && SITECMD_ALLOW_PLACEHOLDER_DIGEST=1 bash scripts/check-pins.sh ) >"$out" 2>&1 || status=$?
  else
    ( cd "$dir" && env -u SITECMD_ALLOW_PLACEHOLDER_DIGEST bash scripts/check-pins.sh ) >"$out" 2>&1 || status=$?
  fi
  if [ "$status" = "$expected" ]; then
    printf 'ok   %s (exit %s)\n' "$name" "$status"
  else
    printf 'FAIL %s (exit %s, wanted %s)\n' "$name" "$status" "$expected"
    sed 's/^/     /' "$out"
    failures=$((failures + 1))
  fi
}

run_case "sound pins"                                0 with-override mutate_nothing
run_case "a mismatched version"                      1 with-override mutate_version
run_case "an unpinned uses"                          1 with-override mutate_unpinned
run_case "an unpinned uses in a .yaml workflow"      1 with-override mutate_unpinned_yaml
run_case "a missing key"                             1 with-override mutate_missing_key
run_case "a major-only tag comment"                 1 with-override mutate_major_comment
run_case "a pin with no tag comment"                1 with-override mutate_no_comment
run_case "a branch name as the tag comment"         1 with-override mutate_branch_comment
run_case "a missing publish.yml"                     0 with-override mutate_no_publish
run_case "the placeholder digest with the override"  0 with-override mutate_placeholder
run_case "the placeholder digest on its own"         1 no-override   mutate_placeholder

if [ "$failures" -ne 0 ]; then
  echo "$failures of $cases check-pins cases did not behave as documented" >&2
  exit 1
fi
echo "check-pins.sh behaves on all $cases cases"
