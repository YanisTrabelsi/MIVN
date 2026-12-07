#!/usr/bin/env bash
set -euo pipefail

REPO="YanisTrabelsi/MIVN"
BRANCH="main"
TARGET="${HOME}/.config/nvim"
TMP_DIR="$(mktemp -d)"
BACKUP=""

cleanup() {
	local exit_code=$?
	if [ "${exit_code}" -ne 0 ] && [ -n "${BACKUP}" ] && [ -e "${BACKUP}" ]; then
		echo "==> Installation failed; restoring ${BACKUP}"
		rm -rf "${TARGET}"
		mv "${BACKUP}" "${TARGET}"
	fi
	rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

# With git, MIVN is cloned so it can update itself later (:MivnUpdate).
# Without git, a snapshot is downloaded instead (no automatic updates).
if command -v git >/dev/null 2>&1; then
	echo "==> Cloning MIVN (${BRANCH})..."
	git clone --quiet --branch "${BRANCH}" "https://github.com/${REPO}.git" "${TMP_DIR}/MIVN-${BRANCH}"
else
	echo "==> git not found: downloading a snapshot of MIVN (${BRANCH}, no automatic updates)..."
	curl -fsSL "https://github.com/${REPO}/archive/refs/heads/${BRANCH}.tar.gz" -o "${TMP_DIR}/mivn.tar.gz"
	tar -xzf "${TMP_DIR}/mivn.tar.gz" -C "${TMP_DIR}"
fi

if [ -e "${TARGET}" ] || [ -L "${TARGET}" ]; then
	BACKUP="${TARGET}.bak.$(date +%Y%m%d%H%M%S)"
	if [ -e "${BACKUP}" ]; then
		BACKUP="${BACKUP}.$$"
	fi
	echo "==> Existing config found, backing it up to ${BACKUP}"
	mv "${TARGET}" "${BACKUP}"
fi

mkdir -p "$(dirname "${TARGET}")"
mv "${TMP_DIR}/MIVN-${BRANCH}" "${TARGET}"

echo "==> MIVN installed to ${TARGET}"
echo "==> Launch 'nvim' to let lazy.nvim install the plugins."
