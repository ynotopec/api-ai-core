#!/usr/bin/env bash
# Build the api-ai-core image: ./install.sh
# Creates .env from .env.example on first run; BASE_IMAGE selects the base
# (default in the Dockerfile: lmsysorg/sglang:latest-runtime).
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${PROJECT_DIR}"

command -v docker >/dev/null 2>&1 || { echo "Missing dependency: docker" >&2; exit 1; }

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "Created .env from .env.example — set API_KEY before running."
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

BASE_IMAGE="${BASE_IMAGE:-lmsysorg/sglang:latest-runtime}"
IMAGE_NAME="${IMAGE_NAME:-api-ai-core:latest}"

echo "Pulling base image: ${BASE_IMAGE}"
docker pull "${BASE_IMAGE}"

echo "Building ${IMAGE_NAME} from BASE_IMAGE=${BASE_IMAGE} ..."
docker build --pull --build-arg BASE_IMAGE="${BASE_IMAGE}" -t "${IMAGE_NAME}" .

echo "Built ${IMAGE_NAME}. Launch with: ./run.sh"
