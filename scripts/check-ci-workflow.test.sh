#!/usr/bin/env bash
# Exercises scripts/check-ci-workflow.sh against copies of this tree's
# workflows with one thing wrong at a time, and asserts the exit status:
# 0 for the real workflows, 1 for each broken rule.
set -euo pipefail
cd "$(dirname "$0")/.."
tree_root=$(pwd)

work=$(mktemp -d "${TMPDIR:-/tmp}/sitecmd-check-ci.XXXXXX")
trap 'rm -rf "$work"' EXIT
cases=0
failures=0
ci=.github/workflows/ci.yml

edit() {
  sed -E -i.bak "$1" "$2"
  rm -f "$2.bak"
}

# Inserts a line after the first line equal to the anchor. awk, not sed,
# because BSD sed doesn't turn \n in a replacement into a line break.
insert_after() {
  awk -v anchor="$1" -v line="$2" '{ print } !done && $0 == anchor { print line; done = 1 }' "$3" >"$3.new"
  mv "$3.new" "$3"
}

mutate_nothing() { :; }
mutate_no_merge_group() { edit '/^  merge_group:/d' "$ci"; }
mutate_push() { insert_after '  merge_group:' '  push:' "$ci"; }
mutate_paths() { insert_after '  pull_request:' '    paths: [scripts/**]' "$ci"; }
mutate_unneeded_job() {
  printf '  extra:\n    runs-on: ubuntu-latest\n    steps:\n      - run: "true"\n' >>"$ci"
}
mutate_no_always() { edit '/^    if: always\(\)/d' "$ci"; }
mutate_unpinned_alls_green() { edit 's|re-actors/alls-green@[0-9a-f]{40}|re-actors/alls-green@main|' "$ci"; }
mutate_unlisted_job() { edit 's|"job": "check"|"job": "gone"|' .github/ci-inventory.json; }
# Replaces the first runs-on line. awk, because BSD sed has no 0,/re/ range.
first_runner() {
  awk -v label="$1" '!done && /^    runs-on:/ { print "    runs-on: " label; done = 1; next } { print }' "$ci" >"$ci.new"
  mv "$ci.new" "$ci"
}
mutate_latest_runner() { first_runner ubuntu-latest; }
mutate_latest_runner_array() { first_runner "[self-hosted, macos-latest]"; }
mutate_second_pr_workflow() {
  printf 'name: Other\non:\n  pull_request:\njobs:\n  other:\n    runs-on: ubuntu-latest\n    steps:\n      - run: "true"\n' \
    >.github/workflows/other.yml
}

run_case() {
  local name=$1 expected=$2 mutate=$3
  local dir="$work/case" out="$work/out.txt" status=0
  cases=$((cases + 1))
  rm -rf "$dir"
  mkdir -p "$dir/.github/workflows" "$dir/scripts"
  cp -R "$tree_root/.github/workflows/." "$dir/.github/workflows/"
  cp "$tree_root/.github/ci-inventory.json" "$dir/.github/ci-inventory.json"
  cp "$tree_root/scripts/check-ci-workflow.sh" "$dir/scripts/check-ci-workflow.sh"
  ( cd "$dir" && "$mutate" )
  ( cd "$dir" && bash scripts/check-ci-workflow.sh ) >"$out" 2>&1 || status=$?
  if [ "$status" = "$expected" ]; then
    echo "ok: $name"
  else
    failures=$((failures + 1))
    echo "FAIL: $name: expected exit $expected, got $status" >&2
    sed 's/^/  /' "$out" >&2
  fi
}

run_case "the real workflows"                 0 mutate_nothing
run_case "no merge_group trigger"             1 mutate_no_merge_group
run_case "a push trigger"                     1 mutate_push
run_case "a paths filter"                     1 mutate_paths
run_case "a job CI doesn't need"              1 mutate_unneeded_job
run_case "CI without if: always()"            1 mutate_no_always
run_case "an unpinned alls-green"             1 mutate_unpinned_alls_green
run_case "a second pull request workflow"     1 mutate_second_pr_workflow
run_case "an inventory naming a missing job"  1 mutate_unlisted_job
run_case "a floating -latest runner"           1 mutate_latest_runner
run_case "a -latest label in a runner list"  1 mutate_latest_runner_array

echo "$cases cases, $failures failures"
[ "$failures" -eq 0 ]
