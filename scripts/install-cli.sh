#!/usr/bin/env bash
# Downloads the pinned SiteCMD CLI release for Linux x86_64 and verifies its
# SHA-256 against the value pinned beside the version. The release archive's
# own .sha256 sidecar is not consulted: the pin in this repository is the
# statement of what this action runs.
set -euo pipefail
: "${SITECMD_CLI_VERSION:?set SITECMD_CLI_VERSION}"
: "${SITECMD_CLI_SHA256:?set SITECMD_CLI_SHA256}"
install_dir="${SITECMD_INSTALL_DIR:-${RUNNER_TEMP:-/tmp}/sitecmd-bin}"
if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "x86_64" ]]; then
  echo "sitecmd-action runs on Linux x86_64 runners only" >&2
  exit 2
fi
archive="sitecmd-cli_${SITECMD_CLI_VERSION}_linux-x86_64.tar.gz"
url="https://releases.sitecmd.com/v${SITECMD_CLI_VERSION}/${archive}"
work=$(mktemp -d "${RUNNER_TEMP:-/tmp}/sitecmd-install.XXXXXX")
trap 'rm -rf "$work"' EXIT
curl --fail --silent --show-error --location --retry 3 --proto '=https' --tlsv1.2 --output "$work/$archive" "$url"
echo "${SITECMD_CLI_SHA256}  $work/$archive" | sha256sum --check --status || { echo "checksum mismatch for $archive" >&2; exit 1; }
mkdir -p "$work/unpacked" "$install_dir"
tar -C "$work/unpacked" -xzf "$work/$archive"
test -x "$work/unpacked/sitecmd"
reported=$("$work/unpacked/sitecmd" --version)
[ "$reported" = "sitecmd ${SITECMD_CLI_VERSION}" ] || { echo "downloaded CLI reported '$reported'" >&2; exit 1; }
install -m 0755 "$work/unpacked/sitecmd" "$install_dir/sitecmd"
echo "installed sitecmd ${SITECMD_CLI_VERSION} to $install_dir"
