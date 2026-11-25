#!/usr/bin/env bash
# Checks that .github/workflows/ci.yml is the one workflow that gates pull
# requests: it runs on pull_request and merge_group without a paths filter or
# a push trigger, its jobs run on an exact runner image, its CI job uses alls-green and needs every other job, so CI,
# the only required status check, can't pass while a job failed or never ran,
# and .github/ci-inventory.json agrees with its jobs. Exits 1 with one line per
# broken rule.
set -euo pipefail
ci=.github/workflows/ci.yml
problems=()

if [ ! -f "$ci" ]; then
  echo "$ci is missing" >&2
  exit 1
fi

# The `on:` block: every line after `on:` until the next top-level key.
triggers=$(awk '/^on:/{on=1; next} on && /^[^[:space:]]/{exit} on' "$ci")
for event in pull_request merge_group; do
  if ! grep -qE "^[[:space:]]+$event:" <<<"$triggers"; then
    problems+=("$ci doesn't run on $event")
  fi
done
if grep -qE "^[[:space:]]+push:" <<<"$triggers"; then
  problems+=("$ci runs on push; checks run on pull_request and merge_group only")
fi
if grep -qE "^[[:space:]]+(paths|paths-ignore):" <<<"$triggers"; then
  problems+=("$ci filters its triggers by path, which leaves a required check pending forever")
fi

# Job ids are the two-space keys under `jobs:`.
jobs=$(awk '/^jobs:/{in_jobs=1; next} in_jobs && /^[^[:space:]]/{exit} in_jobs && /^  [A-Za-z0-9_-]+:[[:space:]]*$/{sub(/^  /, ""); sub(/:.*/, ""); print}' "$ci")
ci_job=$(awk '/^  CI:[[:space:]]*$/{found=1; next} found && /^  [^[:space:]]/{exit} found' "$ci")
if [ -z "$ci_job" ]; then
  problems+=("$ci has no CI job")
else
  grep -qE "^[[:space:]]+if: always\(\)" <<<"$ci_job" || problems+=("the CI job doesn't run with if: always()")
  grep -qE "uses: re-actors/alls-green@[0-9a-f]{40}" <<<"$ci_job" || problems+=("the CI job doesn't use a pinned re-actors/alls-green")
  needs=$(grep -E "^[[:space:]]+needs:" <<<"$ci_job" | sed -E 's/.*needs:[[:space:]]*\[?//; s/\].*//; s/,/ /g')
  while IFS= read -r job; do
    [ "$job" = CI ] && continue
    [[ " $needs " == *" $job "* ]] || problems+=("the CI job doesn't need $job")
  done <<<"$jobs"
fi

# .github/ci-inventory.json names the job that runs each check. Every row's
# job must exist, and every job but CI must run at least one listed check.
inventory=.github/ci-inventory.json
if [ ! -f "$inventory" ]; then
  problems+=("$inventory is missing")
else
  listed=$(grep -oE '"job":[[:space:]]*"[^"]+"' "$inventory" | sed -E 's/.*"([^"]+)"$/\1/' | sort -u)
  while IFS= read -r job; do
    [ -n "$job" ] || continue
    grep -qxF "$job" <<<"$jobs" || problems+=("$inventory names job $job, which $ci doesn't have")
  done <<<"$listed"
  while IFS= read -r job; do
    [ "$job" = CI ] && continue
    grep -qxF "$job" <<<"$listed" || problems+=("$ci job $job has no row in $inventory")
  done <<<"$jobs"
fi

# CI runs on an exact runner image, never a moving -latest label, so a check
# doesn't change under us. publish.yml is the reusable workflow customers call,
# so it keeps ubuntu-latest and follows GitHub's maintained image for them.
if grep -nE '^[[:space:]]+runs-on:.*-latest' "$ci" >/dev/null; then
  problems+=("$ci uses a -latest runner label; pin an exact image such as ubuntu-26.04")
fi

for workflow in .github/workflows/*.yml .github/workflows/*.yaml; do
  [ -f "$workflow" ] || continue
  [ "$workflow" = "$ci" ] && continue
  other=$(awk '/^on:/{on=1; next} on && /^[^[:space:]]/{exit} on' "$workflow")
  if grep -qE "^[[:space:]]+(pull_request|pull_request_target|merge_group):" <<<"$other"; then
    problems+=("$workflow runs on pull requests; only $ci may")
  fi
done

if [ "${#problems[@]}" -gt 0 ]; then
  printf '%s\n' "${problems[@]}" >&2
  exit 1
fi
echo "ci.yml is the only pull request workflow, and CI needs every job."
