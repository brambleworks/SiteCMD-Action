#!/usr/bin/env bash
set -euo pipefail
checker=$(cd "$(dirname "$0")" && pwd)/check-guide-triggers.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/sitecmd-guide-triggers.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/tree/scripts/deep" "$work/tree/.github"
cd "$work/tree"
git init -q
export GIT_AUTHOR_NAME='Guide Test' GIT_AUTHOR_EMAIL='guide-test@example.com'
export GIT_COMMITTER_NAME=$GIT_AUTHOR_NAME GIT_COMMITTER_EMAIL=$GIT_AUTHOR_EMAIL

# Build a history in a temporary object database without updating any refs.
snapshot() {
  local message=$1 tree
  shift
  git add -A
  tree=$(git write-tree)
  git commit-tree "$tree" "$@" -m "$message"
}

cat >AGENTS.md <<'EOF'
# Guide

## Guide triggers

- `scripts/*.sh`
EOF
cat >.github/AGENTS.md <<'EOF'
# Workflows

## Guide triggers

- `checks.yml`
- `/scripts/*.sh`
EOF
touch scripts/run.sh scripts/deep/run.sh .github/checks.yml README.md
base=$(snapshot 'Old change [guide-unchanged: old approval]')
echo 'README' >>README.md
unrelated=$(snapshot 'Update README' -p "$base")
echo 'deep' >>scripts/deep/run.sh
deep=$(snapshot 'Change a deeper script' -p "$unrelated")
echo 'script' >>scripts/run.sh
echo 'workflow' >>.github/checks.yml
triggered=$(snapshot 'Change a script and a workflow' -p "$deep")
escape=$(snapshot $'Explain the changes\n\n[guide-unchanged: Behavior is unchanged]' -p "$triggered")
after_escape=$(snapshot 'Change something else' -p "$escape")
rm scripts/run.sh
deleted=$(snapshot 'Remove the script' -p "$triggered")
echo 'script' >scripts/run.sh
printf '\nGuide update.\n' >>AGENTS.md
printf '\nGuide update.\n' >>.github/AGENTS.md
updated=$(snapshot 'Update both guides' -p "$triggered")

failures=0
run_case() {
  local name=$1 expected=$2 event=$3 from=$4 to=$5 body=$6 status=0 output item
  shift 6
  output=$(GITHUB_EVENT_NAME=$event GUIDE_BASE_SHA=$from GUIDE_HEAD_SHA=$to \
    GUIDE_PR_BODY=$body bash "$checker" 2>&1) || status=$?
  for item in "$@"; do
    if [[ "$output" != *"$item"* ]]; then
      printf 'FAIL: %s (missing diagnostic %s)\n%s\n' "$name" "$item" "$output" >&2
      failures=$((failures + 1))
      return
    fi
  done
  if [ "$status" -eq "$expected" ]; then
    printf 'ok: %s\n' "$name"
  else
    printf 'FAIL: %s (expected exit %s, got %s)\n%s\n' "$name" "$expected" "$status" "$output" >&2
    failures=$((failures + 1))
  fi
}

run_case 'an unchanged triggered guide fails on a pull request' 1 pull_request "$base" "$triggered" '' \
  $'\nAGENTS.md was left unchanged' '.github/AGENTS.md was left unchanged' 'scripts/run.sh' '.github/checks.yml'
run_case 'updating the triggered guides passes' 0 pull_request "$base" "$updated" ''
run_case 'unrelated changes and deeper paths do not trigger a guide' 0 pull_request "$base" "$deep" ''
run_case 'a deletion triggers the guide' 1 pull_request "$triggered" "$deleted" '' 'scripts/run.sh'
run_case 'a reason in the pull request body passes' 0 pull_request "$base" "$triggered" \
  $'Tested locally.\n\n[guide-unchanged: These changes do not affect the guide]'
run_case 'an empty reason fails' 1 pull_request "$base" "$triggered" '[guide-unchanged:   ]'
run_case 'pull requests do not use commit messages' 1 pull_request "$base" "$escape" ''
run_case 'a reason in a merge-group commit message passes' 0 merge_group "$base" "$after_escape" ''
run_case 'merge groups do not use a PR body or commits outside the range' 1 merge_group "$base" "$triggered" \
  '[guide-unchanged: A body does not count in the queue]' 'scripts/run.sh'
run_case 'manual runs skip the event check' 0 workflow_dispatch '' '' ''
run_case 'a required event without commit metadata fails' 1 pull_request '' "$triggered" '' 'base and head commits'
[ "$failures" -eq 0 ]
