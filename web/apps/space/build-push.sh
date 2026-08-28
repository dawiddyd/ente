#!/usr/bin/env bash
#
# Build the Ente Space web app image locally and push it to GitHub Container
# Registry (GHCR) as a PRIVATE image.
#
#   ghcr.io/<your-github-user>/ente-space-web:<tag>
#   ghcr.io/<your-github-user>/ente-space-web:latest
#
# Requirements (one-time, see README-selfhost.md):
#   - Docker running with buildx (multi-arch: linux/amd64 + linux/arm64)
#   - `gh` logged in, with a token that has the `write:packages` scope
#     (check:  gh auth status   — if missing, run:  gh auth refresh -s write:packages)
#
# Usage:
#   ./build-push.sh            # build + push, tag = short git SHA
#   ./build-push.sh v1         # build + push, tag = "v1"
#   ./build-push.sh --no-push  # build only, don't push (useful to test the build)
#
# Run this script from the REPOSITORY ROOT (ente/), not from web/apps/space/.

set -euo pipefail

# GitHub username that owns the GHCR package. Override with: OWNER=foo ./build-push.sh
OWNER="${OWNER:-$(gh api user --jq .login 2>/dev/null || echo CHANGE_ME)}"
IMAGE="ghcr.io/${OWNER}/ente-space-web"

# --- resolve repo root -------------------------------------------------------
# This script lives at web/apps/space/build-push.sh, so the repo root is 3
# levels up: web/apps/space -> web/apps -> web -> <repo root>
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
cd "${ROOT}"

if [ ! -f web/apps/space/Dockerfile ]; then
    echo "ERROR: web/apps/space/Dockerfile not found (wrong repo root? pwd=$(pwd))" >&2
    exit 1
fi

# --- arguments ---------------------------------------------------------------
PUSH=1
TAG=""
for arg in "$@"; do
    case "${arg}" in
        --no-push) PUSH=0 ;;
        -h|--help)
            sed -n '2,24p' "$0"; exit 0 ;;
        *) TAG="${arg}" ;;
    esac
done

if [ -z "${TAG}" ]; then
    TAG="$(git rev-parse --short HEAD 2>/dev/null || echo dev)"
fi

echo "==> Image:  ${IMAGE}"
echo "==> Tags:   :${TAG} , :latest"
echo "==> Push:   $([ "${PUSH}" = 1 ] && echo yes || echo no)"
echo

# --- GHCR authentication (only needed when pushing) --------------------------
if [ "${PUSH}" = 1 ]; then
    if ! gh auth status >/dev/null 2>&1; then
        echo "ERROR: not logged in to GitHub. Run: gh auth login" >&2
        exit 1
    fi
    # Ensure the token can push packages.
    if ! gh auth status 2>&1 | grep -q 'write:packages'; then
        echo "ERROR: your GitHub token is missing the 'write:packages' scope." >&2
        echo "       Run:  gh auth refresh -s write:packages" >&2
        exit 1
    fi
    echo "==> Logging Docker in to ghcr.io ..."
    GH_TOKEN="$(gh auth token)" \
        docker login ghcr.io --username "${OWNER}" --password-stdin <<<"${GH_TOKEN}"
fi

# --- build -------------------------------------------------------------------
echo "==> Creating/using buildx builder (multi-arch) ..."
docker buildx create --name ente-space-builder --use 2>/dev/null \
    || docker buildx use ente-space-builder

PLATFORMS="linux/amd64,linux/arm64"

if [ "${PUSH}" = 1 ]; then
    echo "==> Building + pushing (multi-arch: ${PLATFORMS}) ..."
    docker buildx build \
        --push \
        --platform "${PLATFORMS}" \
        --file web/apps/space/Dockerfile \
        --tag "${IMAGE}:${TAG}" \
        --tag "${IMAGE}:latest" \
        .
else
    echo "==> Building locally (multi-arch load not supported for >1 platform;" \
         "building native arch only) ..."
    docker buildx build \
        --load \
        --file web/apps/space/Dockerfile \
        --tag "${IMAGE}:${TAG}" \
        --tag "${IMAGE}:latest" \
        .
fi

echo
echo "==> Done."
if [ "${PUSH}" = 1 ]; then
    echo "    Pushed: ${IMAGE}:${TAG}  and  ${IMAGE}:latest"
    echo
    echo "    The image is created as PRIVATE by default under your account."
    echo "    Manage visibility at:"
    echo "      https://github.com/users/${OWNER}/packages/container/ente-space-web/settings"
    echo
    echo "    Next: pull it on your server (see docker-compose.space.yml + README)."
else
    echo "    Built locally: ${IMAGE}:${TAG}  (not pushed)"
fi