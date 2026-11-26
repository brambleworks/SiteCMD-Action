#!/usr/bin/env bash
# Run from the repository root with the pull request or merge group SHAs.
set -euo pipefail
# shellcheck source=scripts/agent-guides.sh
source "$(dirname "$0")/agent-guides.sh"

event=${GITHUB_EVENT_NAME:-}
case "$event" in
  pull_request|merge_group) ;;
  *) echo 'Guide triggers run on pull requests and merge groups.'; exit 0 ;;
esac

if ! base=$(git rev-parse -q --verify --end-of-options "${GUIDE_BASE_SHA:-}^{commit}") ||
   ! head=$(git rev-parse -q --verify --end-of-options "${GUIDE_HEAD_SHA:-}^{commit}"); then
  echo "$event needs the base and head commits for the guide trigger check." >&2
  exit 1
fi

if [ "$event" = pull_request ]; then
  base=$(git merge-base "$base" "$head")
  notes=${GUIDE_PR_BODY:-}
else
  notes=$(git log --format=%B "$base..$head")
fi
if grep -Eq '\[guide-unchanged:[[:blank:]]*[^][:space:]][^]]*\]' <<<"$notes"; then
  echo 'The guide-unchanged reason covers this change.'
  exit 0
fi

guide_files | (
  status=0
  while IFS= read -r -d '' guide; do
    guide=${guide#./}
    updated=$(git diff --no-renames --name-only "$base" "$head" -- ":(top,literal)$guide")
    [ -z "$updated" ] || continue
    if ! patterns=$(guide_triggers "$guide"); then
      printf '%s needs a ## Guide triggers section with at least one path or glob\n' "$guide" >&2
      status=1
      continue
    fi

    matches=()
    while IFS= read -r pattern; do
      case "$pattern" in
        /*) matches+=(":(top,glob)${pattern#/}") ;;
        *) matches+=(":(glob)$pattern") ;;
      esac
    done <<<"$patterns"
    files=$(cd "$(dirname "$guide")" &&
      git diff --no-relative --no-renames --name-only "$base" "$head" -- "${matches[@]}")
    if [ -n "$files" ]; then
      printf '\n%s was left unchanged when these files changed:\n%s\n' "$guide" "$files" >&2
      status=1
    fi
  done
  if [ "$status" -ne 0 ]; then
    echo 'Update the affected guides or add [guide-unchanged: <reason>] to the pull request body or a merge-group commit message.' >&2
    exit 1
  fi
)
echo 'Changed files satisfy the guide triggers.'
