#!/usr/bin/env bash
# Links the Vulpi framework modules into ~/.vmodules so this example can
# import the real `vulpi.*` modules. Idempotent and reversible:
# `rm ~/.vmodules/vulpi` undoes it.
#
# Usage: ./setup.sh [path-to-vulpi-repo]
# Default: the sibling clone at ../../vulpi-apps/vulpi relative to the
# workspace layout, or $VULPI_REPO when set.
set -euo pipefail

repo="${1:-${VULPI_REPO:-${HOME}/.ai-workspace/repos/github.com/vulpi-apps/vulpi}}"

if [ ! -d "${repo}/vulpi/ipc" ]; then
  echo "setup: no vulpi modules found under ${repo}/vulpi" >&2
  echo "setup: pass the vulpi repo path or set VULPI_REPO" >&2
  exit 1
fi

mkdir -p "${HOME}/.vmodules"
link="${HOME}/.vmodules/vulpi"
if [ -L "${link}" ] || [ -e "${link}" ]; then
  current="$(readlink "${link}" || true)"
  if [ "${current}" = "${repo}/vulpi" ]; then
    echo "setup: ${link} already points at ${repo}/vulpi"
    exit 0
  fi
  echo "setup: ${link} already exists; remove it first if you want to repoint it" >&2
  exit 1
fi

ln -s "${repo}/vulpi" "${link}"
echo "setup: linked ${link} -> ${repo}/vulpi"
