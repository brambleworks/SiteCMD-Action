# sitecmd-action

The GitHub Action that runs a SiteCMD fix job in your own repository. SiteCMD
finds an issue on your site, sends a fix job to your repository, and this action
does the work there: it applies the fix, proves the build, and opens a pull
request you review like any other.

## Two modes

The action has one input that decides which half of the job it runs.

`mode: autofix` is the fix job. It installs the pinned SiteCMD CLI, claims the
job, applies the fix, proves the build, and uploads the result as a workflow
artifact. It runs with no permission to write to your repository.

`mode: publish` is the publish job. It reads the artifact the fix job produced
and opens the pull request or, when the fix could not be proved, an issue
describing what it found. It runs on a fresh runner and holds a write token for
that one operation.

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

The action supports GitHub-hosted Linux x86_64 runners. The installer refuses to
run anywhere else. The CLI passes credentials through git's configuration
environment, so it needs git 2.31 or newer on the runner. GitHub-hosted runners
satisfy both.

## Cutting a release

The CLI version and its SHA-256 are pinned in two places, the composite action
and the reusable publish workflow, because a reusable workflow cannot reference
a commit in the repository it lives in before that commit exists. To cut a
release, bump `SITECMD_CLI_VERSION` and `SITECMD_CLI_SHA256` in both files, run
`bash scripts/check-pins.sh` to confirm they agree and that every third-party
action is still pinned to a commit SHA, then tag the commit.

## License

Apache-2.0. See `LICENSE`.
