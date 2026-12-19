#!/usr/bin/env bash
# Launch the api-ai-core container: ./run.sh [IP] [PORT]
# Reads .env when present. Logs: docker logs -f api-ai-core
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${PROJECT_DIR}"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

CONTAINER_NAME="${CONTAINER_NAME:-api-ai-core}"
IMAGE_NAME="${IMAGE_NAME:-api-ai-core:latest}"
IP="${1:-${HOST_IP:-0.0.0.0}}"
HTTP_PORT="${HTTP_PORT:-8080}"
PORT="${2:-${PUBLISH_PORT:-${HTTP_PORT}}}"
GPU_DEVICE="${GPU_DEVICE:-all}"
SHM_SIZE="${SHM_SIZE:-16g}"
RESTART_POLICY="${RESTART_POLICY:-unless-stopped}"
HF_HOME="${HF_HOME:-${HOME}/.cache/huggingface}"

if [[ -z "${API_KEY:-}" || "${API_KEY}" == "change-me" ]]; then
  echo "ERROR: set API_KEY in .env (copy .env.example first)." >&2
  exit 1
fi

# The API key never travels in docker argv: write a 0600 file, bind-mount it.
state_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/api-ai-core"
if [[ "${state_dir}" != /* || "${state_dir}" == *,* || -L "${state_dir}" ]]; then
  echo "ERROR: state dir must be absolute, comma-free, not a symlink." >&2
  exit 1
fi
(
  umask 077
  mkdir -p -- "${state_dir}" && chmod 700 -- "${state_dir}"
  printf '%s\n' "${API_KEY}" > "${state_dir}/secrets"
) || { echo "ERROR: could not write credentials file." >&2; exit 1; }

docker rm -f "${CONTAINER_NAME}" >/dev/null 2>&1 || true

gpu_args=(--gpus "${GPU_DEVICE}")
if [[ "${GPU_DEVICE}" == nvidia.com/gpu=* ]]; then
  gpu_args=(--device "${GPU_DEVICE}")
fi

run_args=(-d --name "${CONTAINER_NAME}")
if [[ "${RESTART_POLICY}" != "no" ]]; then
  run_args+=(--restart "${RESTART_POLICY}")
else
  run_args+=(--rm)
fi

env_args=(-e HTTP_PORT="${HTTP_PORT}" -e API_KEY_FILE=/run/api-ai-core.secrets)
[[ -n "${SERVED_MODEL_NAME:-}" ]] && env_args+=( -e "SERVED_MODEL_NAME=${SERVED_MODEL_NAME}" )
[[ -n "${SGLANG_ARGS:-}" ]] && env_args+=( -e "SGLANG_ARGS=${SGLANG_ARGS}" )
[[ -n "${TORCHINDUCTOR_COMPILE_THREADS:-}" ]] && env_args+=( -e "TORCHINDUCTOR_COMPILE_THREADS=${TORCHINDUCTOR_COMPILE_THREADS}" )

echo "Starting container '${CONTAINER_NAME}' (restart policy: ${RESTART_POLICY})"

exec docker run "${run_args[@]}" \
  "${gpu_args[@]}" \
  --shm-size "${SHM_SIZE}" \
  -p "${IP}:${PORT}:${HTTP_PORT}" \
  "${env_args[@]}" \
  -e HF_HOME=/app/models \
  -e HF_HUB_CACHE=/app/models/hub \
  -e TRANSFORMERS_CACHE=/app/models/hub \
  -v "${HF_HOME}:/app/models" \
  --mount "type=bind,source=${state_dir}/secrets,target=/run/api-ai-core.secrets,readonly" \
  "${IMAGE_NAME}"
