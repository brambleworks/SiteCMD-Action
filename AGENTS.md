# SiteCMD-Action

The GitHub Action and reusable workflow that run a SiteCMD fix job inside a customer's own GitHub Actions. It is a small repository of YAML and shell with no package manifest, so this one guide covers all of it and there are no area guides.

## What it does

SiteCMD sends a `repository_dispatch` event to a customer's repository. The customer's workflow then runs two jobs:

- The fix job is the composite action in `/action.yml` with `mode: autofix`. It installs the pinned SiteCMD CLI, runs `sitecmd autofix run-job` for the dispatched job, and uploads the result as a workflow artifact named `sitecmd-job-<job id>`. It never holds a token that can write to the repository.
- The publish job is the reusable workflow `/.github/workflows/publish.yml`, not a mode of the action. It checks out the customer's base commit without credentials, downloads the artifact, and runs `sitecmd autofix publish-job`, which opens a pull request or an issue. It holds `id-token: write` for that one operation.

The artifact between the two jobs is data the publish job checks and applies, never a script it runs.

## Layout

- `/action.yml`: the composite action, its inputs, outputs and steps.
- `/.github/workflows/publish.yml`: the reusable publish workflow (`workflow_call`).
- `/.github/workflows/ci.yml`: the only workflow that checks pull requests.
- `/.github/ci-inventory.json`: which `/.github/workflows/ci.yml` job runs each check.
- `/.github/dependabot.yml`: weekly grouped updates for pinned actions.
- `/.github/actionlint.yaml`: declares the ubuntu-26.04 runner label for actionlint.
- `/scripts/install-cli.sh`: downloads, verifies and installs the CLI for the action.
- `/scripts/check-pins.sh` and `/scripts/check-pins.test.sh`: the pin check and its self-test.
- `/scripts/check-ci-workflow.sh` and `/scripts/check-ci-workflow.test.sh`: the CI shape rules and their self-test.
- `/README.md`: customer-facing documentation: how a fix job runs, the workflow SiteCMD opens, inputs, outputs, the security model, runner requirements and versions. Keep it consistent with this guide, and keep its workflow example identical to the one Connect generates apart from the placeholders.

## Inputs and outputs

Inputs (`/action.yml`):

- `connect-origin` (required): the SiteCMD Connect origin the job reports to, also the OIDC audience the CLI requests.
- `mode`: `autofix` (default) is the only mode that runs. `submit-commit` is accepted and does nothing. Any other value fails with exit 2.
- `connection-export` and `passphrase`: the encrypted connection export and its passphrase, for the fix job only. Both belong in repository secrets.
- `ci-token`: accepted and unused.
- `artifact-dir`: where the artifact is written. Defaults to a directory under `RUNNER_TEMP`.

Outputs: `publish` (`true` only when the artifact carries something to publish), `job_id`, and `artifact_dir`.

The reusable workflow takes `job-id`, `base-sha` and `connect-origin`.

## How the action runs

1. Validate the mode.
2. Read the dispatch. On any event other than `repository_dispatch` the action does nothing, so the CLI is never downloaded. `client_payload.job_id` must match `^job_[0-9a-f]{16}$`.
3. Install the CLI with `scripts/install-cli.sh`.
4. Run `sitecmd autofix run-job`, passing the connection export by environment variable name, not on the command line. The CLI writes its outputs to a file that the step appends to `GITHUB_OUTPUT`; without that file `publish` is `false`. The artifact directory is created with mode 700.
5. When `publish` is `true`, upload the artifact with a one-day retention and `if-no-files-found: error`.

## CLI pin and verification

The CLI version and SHA-256 live in two places, as `SITECMD_CLI_VERSION` and `SITECMD_CLI_SHA256` in the install step of `/action.yml` and of `/.github/workflows/publish.yml`. The two copies exist because a called workflow cannot use a composite action from its own repository without checking that repository out, so the publish workflow carries an inline copy of the install step (minus the runner guard).

The install downloads the versioned Linux x86_64 archive (sitecmd-cli_&lt;version&gt;_linux-x86_64.tar.gz) from the release host over HTTPS only, verifies the SHA-256 against the pin (the archive's own sidecar is never consulted), unpacks it, requires `sitecmd --version` to print `sitecmd <version>`, and installs the binary. `scripts/install-cli.sh` refuses anything but Linux x86_64.

To bump the CLI: change both variables in both files together, run `bash scripts/check-pins.sh`, then tag the commit. The CLI needs git 2.31 or newer, which GitHub-hosted runners have.

## Invariants

- The two CLI pins agree and the digest is 64 hex characters, not the all-zero placeholder: `scripts/check-pins.sh`, tested by `scripts/check-pins.test.sh`. `SITECMD_ALLOW_PLACEHOLDER_DIGEST=1` skips only the placeholder rule.
- Every `uses:` in `action.yml` and the workflows is pinned to a 40-character commit SHA with a trailing `# vX.Y.Z` comment: `scripts/check-pins.sh`.
- `/.github/workflows/ci.yml` is the only workflow that runs on `pull_request` or `merge_group`; it has no `push` trigger and no path filters; the `CI` job uses the re-actors/alls-green action, runs `if: always()` and needs every other job; the workflow runs on an exact runner image, never `-latest`: `scripts/check-ci-workflow.sh`, tested by `scripts/check-ci-workflow.test.sh`.
- Every `/.github/workflows/ci.yml` job except `CI` has a row in `/.github/ci-inventory.json` and every row names a real job: `scripts/check-ci-workflow.sh`.
- `/.github/workflows/publish.yml` keeps `ubuntu-latest` on purpose, so customers follow GitHub's maintained image.
- The fix job gets no write token, and the publish job checks out with `persist-credentials: false`. No test enforces this; review it on every change to either file.
- Customer-facing text and comments stay free of private repository names, private hostnames and prices. No test enforces this; review it on every change.

## Testing

Run from the repository root. All of these run in CI as the `check` job.

```bash
bash scripts/check-pins.sh
bash scripts/check-pins.test.sh
bash scripts/check-ci-workflow.test.sh
shellcheck scripts/*.sh
```

They need bash and shellcheck only. There is no way to run the action end to end locally; it runs against a real dispatch in a customer repository.

## CI and delivery

`/.github/workflows/ci.yml` runs on pull requests, the merge queue and manual dispatch. The `check` job runs the repository's checks, their self-tests and shellcheck. The `CI` job aggregates the results and is the only required status check.

Changes land through a pull request to `main` with `CI` passing. A release is a tag on a commit, and customers reference `/.github/workflows/publish.yml` at a release commit SHA, so a tagged commit must keep the pins valid.

## Commit rules

- Subjects are plain-English imperative sentences of at most 10 words and 60 characters. No Conventional Commit prefixes, scopes, ticket numbers or colons.
- Commits are signed.
- No AI attribution of any kind: no co-author trailers, session links or generated-by lines.
- No em or en dashes anywhere; use American English.
- Never loosen a check or add a bypass to land a change.

## Boundaries

- Depends on the SiteCMD CLI release archive at the pinned version, whose SHA-256 is pinned here, and on the CLI's `autofix run-job` and `autofix publish-job` commands and `--outputs` file format. A CLI change to any of these needs a matching change here.
- Depends on SiteCMD Connect for the dispatch payload (`client_payload.job_id`) and the OIDC audience. Connect binds the publish job's authority to `/.github/workflows/publish.yml` at a released commit.
- Customers' workflow files, generated by SiteCMD Connect, call this action and `/.github/workflows/publish.yml`. Renaming an input, output or the workflow path breaks them.

## Guide triggers

A change to any of these must review this guide in the same change:

- `action.yml`
- `.github/workflows/*.yml`
- `.github/ci-inventory.json`
- `.github/dependabot.yml`
- `.github/actionlint.yaml`
- `scripts/*.sh`
- `README.md`
