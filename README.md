# SiteCMD-Action

The GitHub Action that runs a SiteCMD fix job in your own repository. SiteCMD
finds an issue on your site and sends a fix job to your repository, where two
jobs do the work: this action applies the fix and proves the build, and a
separate publish job opens the pull request or issue you review like any other.

## The fix job and the publish job

A fix job is two jobs in your workflow, and only the first one is this action.

The fix job is the composite action with `mode: autofix`. It runs on the
`repository_dispatch` event SiteCMD sends and does nothing on any other event.
It installs the pinned SiteCMD CLI, claims the job, applies the fix, proves the
build, and uploads the result as a workflow artifact. It runs with no
permission to write to your repository.

The publish job is this repository's reusable workflow, not a mode of the
action. Your workflow references it as
`brambleworks/SiteCMD-Action/.github/workflows/publish.yml@<release sha>` and
passes `job-id`, `base-sha` and `connect-origin`. It runs on a fresh runner,
checks out your base commit without credentials, and applies the artifact the
fix job produced: a pull request when the fix is a template change, or an issue
for your coding agent when the finding is in your own code. A fix whose build
did not pass publishes nothing, and the fix job reports the failure instead.

SiteCMD Connect binds the publish job's authority to that workflow file at a
released commit, which is why there is no publish mode to call from your own
workflow.

## The inputs you set

Three inputs carry your connection to SiteCMD. Everything else is wiring that
the workflow file sets for you.

| Input | What it is |
| --- | --- |
| `connect-origin` | The SiteCMD Connect origin this job reports to. |
| `connection-export` | Your encrypted connection export. Keep it in a repository secret. |
| `passphrase` | The passphrase that export was encrypted with. Keep it in a repository secret. |

The action also accepts `ci-token`, your site's CI token. It is read by a later
release and can be left unset today.

## The workflow file

You do not write the workflow file by hand. SiteCMD Connect opens a pull request
that adds it when you connect a repository, and opens another pull request when
a newer version of the workflow is available. Each one is an ordinary pull
request: read the diff, merge it when you are happy with it, close it when you
are not.

## How the two jobs are separated

The fix job holds the connection secrets and never holds a token that can write
to your repository. The publish job runs on a fresh runner from this
repository's reusable workflow and holds the write token for one operation. The
artifact that passes between them is data that the publish job checks and
applies, never a script it runs.

## Runner requirements

The action supports GitHub-hosted Linux x86_64 runners, and
`scripts/install-cli.sh` refuses to run anywhere else. The CLI passes
credentials through git's configuration environment, so it needs git 2.31 or
newer on the runner. GitHub-hosted runners satisfy both.

## Cutting a release

The CLI version and its SHA-256 are pinned in two places, the composite action
and the reusable publish workflow. A called workflow cannot use a composite
action from its own repository without checking that repository out into the
caller's workspace, so `publish.yml` carries its own copy of the install step
instead of calling `scripts/install-cli.sh`. To cut a release, bump
`SITECMD_CLI_VERSION` and `SITECMD_CLI_SHA256` in both files, run
`bash scripts/check-pins.sh` to confirm they agree and that every third-party
action is still pinned to a commit SHA, then tag the commit.

Until the first CLI release exists, `SITECMD_CLI_SHA256` is the all-zero
placeholder, and `scripts/check-pins.sh` refuses it unless
`SITECMD_ALLOW_PLACEHOLDER_DIGEST=1` is set. The release that replaces the
placeholder also removes that variable from `.github/workflows/check.yml`.

## License

Apache-2.0. See `LICENSE`.
