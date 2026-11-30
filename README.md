# SiteCMD Auto-fix Action

Runs SiteCMD fixes inside your own GitHub Actions. SiteCMD finds an issue on
your site and sends a fix job to your repository. You review the result like
any other change: a pull request when the fix is a template change, or an issue
for your coding agent when the finding is in your own code.

## How it works

```mermaid
flowchart LR
    S[SiteCMD] -->|repository_dispatch| F[Fix job<br/>this action]
    F -->|workflow artifact| P[Publish job<br/>publish.yml]
    P --> R[Pull request<br/>or issue]
```

1. SiteCMD sends a `repository_dispatch` event of type `sitecmd-fix` to your
   repository. The action does nothing on any other event.
2. The fix job runs this action. It installs the pinned SiteCMD CLI, claims the
   job, applies the fix, proves the build, and uploads the result as a
   workflow artifact. It runs with no permission to write to your repository.
3. The publish job runs this repository's reusable workflow on a fresh runner.
   It checks out your base commit without credentials and applies the artifact
   the fix job produced.
4. You review the pull request or issue it opens. A fix whose build did not
   pass publishes nothing, and the fix job reports the failure instead.

## Setup

You don't write the workflow file by hand. When you connect a repository,
SiteCMD opens a pull request that adds `.github/workflows/sitecmd.yml`, and it
opens another pull request when a newer version of the workflow is available.
Each one is an ordinary pull request: read the diff, merge it when you're happy
with it, and close it when you're not.

The workflow it adds looks like this, with every action pinned to a full commit
SHA:

```yaml
name: SiteCMD
on:
  repository_dispatch:
    types: [sitecmd-fix]
permissions:
  contents: read
jobs:
  autofix:
    if: github.event.action == 'sitecmd-fix'
    permissions:
      contents: read
      id-token: write
    runs-on: ubuntu-latest
    outputs:
      publish: ${{ steps.sitecmd.outputs.publish }}
    steps:
      - uses: actions/checkout@<commit sha> # v7
        with:
          ref: ${{ github.event.client_payload.base_sha }}
          persist-credentials: false
      - id: sitecmd
        uses: brambleworks/SiteCMD-Action@<release sha> # <version>
        with:
          connect-origin: https://connect.sitecmd.com
          connection-export: ${{ secrets.SITECMD_CONNECTION_EXPORT }}
          passphrase: ${{ secrets.SITECMD_CONNECTION_PASSPHRASE }}
  publish:
    needs: autofix
    if: github.event.action == 'sitecmd-fix' && needs.autofix.outputs.publish == 'true'
    permissions:
      contents: read
      id-token: write
    uses: brambleworks/SiteCMD-Action/.github/workflows/publish.yml@<release sha> # <version>
    with:
      job-id: ${{ github.event.client_payload.job_id }}
      base-sha: ${{ github.event.client_payload.base_sha }}
      connect-origin: https://connect.sitecmd.com
```

## Inputs

Three inputs carry your connection to SiteCMD. The rest are wiring the
workflow sets for you.

| Input               | Required      | Description                                                                                    |
| ------------------- | ------------- | ---------------------------------------------------------------------------------------------- |
| `connect-origin`    | Yes           | The SiteCMD Connect origin this job reports to. It is also the OIDC audience the CLI requests. |
| `connection-export` | For `autofix` | Your encrypted connection export. Keep it in a repository secret.                              |
| `passphrase`        | For `autofix` | The passphrase the export was encrypted with. Keep it in a repository secret.                  |
| `mode`              | No            | `autofix` (the default) runs the fix job. `submit-commit` is accepted and does nothing yet.    |
| `artifact-dir`      | No            | Where the fix job writes its artifact. Defaults to a runner temporary directory.               |
| `ci-token`          | No            | Your site's CI token. Reserved for a later release; leave it unset.                            |

## Outputs

| Output         | Description                                                                                                                      |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `publish`      | `true` when the artifact carries something for the publish job; `false` otherwise, including when the action had nothing to run. |
| `job_id`       | The fix job the action ran.                                                                                                      |
| `artifact_dir` | The directory the artifact was written to.                                                                                       |

## Security

- **The two jobs are separated.** The fix job holds the connection secrets and
  never holds a token that can write to your repository. The publish job runs
  on a fresh runner from this repository's reusable workflow and holds the
  write token for one operation.
- **The artifact is data, never code.** What passes between the jobs is data
  the publish job checks and applies, never a script it runs.
- **The publish job can't be called from your own workflow.** SiteCMD binds the
  publish job's authority to `publish.yml` at a released commit, which is why
  there is no publish mode in this action.
- **The CLI is verified before it runs.** The action installs an exact CLI
  version and checks its SHA-256 against the digest pinned in this
  repository, then requires the binary to report that version.

To report a vulnerability, follow the
[security disclosure process](https://sitecmd.com/docs/security-disclosure).
Please don't open a public issue.

## Requirements

The action runs on GitHub-hosted Linux x86_64 runners, and
`scripts/install-cli.sh` refuses to run anywhere else. The CLI passes
credentials through git's configuration environment, so it needs git 2.31 or
newer. GitHub-hosted runners meet both.

## Versions

A release is a `vX.Y.Z` tag on a commit. Reference the action and the publish
workflow by that commit's full SHA, as the workflow SiteCMD opens does.

## License

Apache-2.0. See [LICENSE](LICENSE).
