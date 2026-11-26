#!/usr/bin/env bash
set -euo pipefail
checker=$(cd "$(dirname "$0")" && pwd)/check-guide-coverage.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/sitecmd-guide-coverage.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/tree"
cd "$work/tree"

failures=0
run_case() {
  local name=$1 expected=$2 diagnostic=${3:-} status=0 output
  output=$(bash "$checker" 2>&1) || status=$?
  if [ "$status" -eq "$expected" ] && [[ "$output" == *"$diagnostic"* ]]; then
    printf 'ok: %s\n' "$name"
  else
    printf 'FAIL: %s (expected exit %s, got %s)\n%s\n' "$name" "$expected" "$status" "$output" >&2
    failures=$((failures + 1))
  fi
}

run_case 'the root guide is required' 1 'AGENTS.md is missing'
touch AGENTS.md
run_case 'the root guide needs a Claude import' 1 'CLAUDE.md is missing'
printf 'Read AGENTS.md first.\n' >CLAUDE.md
run_case 'a Claude guide with prose fails' 1 'CLAUDE.md must contain exactly'
printf '@AGENTS.md' >CLAUDE.md
run_case 'the import needs its final newline' 1 'CLAUDE.md must contain exactly'
printf '@AGENTS.md\n\n' >CLAUDE.md
run_case 'an extra blank line fails' 1 'CLAUDE.md must contain exactly'
printf '@AGENTS.md\n' >CLAUDE.md
run_case 'the root guide and exact import pass' 0

mkdir .github
touch .github/AGENTS.md
printf 'Read AGENTS.md first.\n' >.github/CLAUDE.md
run_case 'a guide in a dot folder must be in the coverage list' 1 '.github/AGENTS.md is not in the coverage list'
run_case 'a Claude guide in a dot folder is checked' 1 '.github/CLAUDE.md must contain exactly'
[ "$failures" -eq 0 ]
