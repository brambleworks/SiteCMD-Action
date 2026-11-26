#!/usr/bin/env bash
# Run from the repository root.
set -euo pipefail

guide_dirs=(.)
for dir in "${guide_dirs[@]}"; do
  guide=$dir/AGENTS.md
  if [ ! -f "$guide" ]; then
    printf '%s is missing\n' "${guide#./}" >&2
    exit 1
  fi
done

find . -name .git -prune -o \( -name AGENTS.md -o -name CLAUDE.md \) -print0 |
  (
    status=0
    while IFS= read -r -d '' path; do
      dir=$(dirname "$path")
      case "$path" in
        */AGENTS.md)
          listed=false
          for expected in "${guide_dirs[@]}"; do
            if [ "$dir" = "$expected" ]; then listed=true; break; fi
          done
          if ! $listed; then
            printf '%s is not in the coverage list\n' "${path#./}" >&2
            status=1
          fi
          claude=$dir/CLAUDE.md
          if [ ! -f "$claude" ]; then
            printf '%s is missing\n' "${claude#./}" >&2
            status=1
          fi
          ;;
        */CLAUDE.md)
          if [ ! -f "$path" ] || ! cmp -s "$path" <(printf '@AGENTS.md\n'); then
            printf '%s must contain exactly @AGENTS.md followed by a newline\n' "${path#./}" >&2
            status=1
          fi
          if [ ! -f "$dir/AGENTS.md" ]; then
            printf '%s has no AGENTS.md to import\n' "${path#./}" >&2
            status=1
          fi
          ;;
      esac
    done
    exit "$status"
  )
echo 'Agent guide coverage is complete.'
