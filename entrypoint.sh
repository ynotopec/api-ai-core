#!/usr/bin/env bash
# Launch SGLang serving the ai-core model.
# The default argument list below is the configuration; override it entirely
# by setting SGLANG_ARGS (space-separated SGLang CLI options, see README).
set -euo pipefail

SERVED_MODEL_NAME="${SERVED_MODEL_NAME:-ai-core}"

DEFAULT_SGLANG_ARGS="
  --model-path nvidia/Qwen4-35B-A3B-NVFP4
  --served-model-name ${SERVED_MODEL_NAME}
  --trust-remote-code
  --tp 1
  --mem-fraction-static 0.65
  --qsa-indexer-dtype fp8_e4m3
  --linear-attn-prefill-backend flashinfer
  --linear-attn-decode-backend flashinfer
  --mamba-ssm-dtype bfloat16
  --speculative-algorithm DFLASH
  --speculative-draft-model-path RadixArk/Qwen4-35B-A3B-Dflash2
  --speculative-draft-kv-cache-dtype fp8_e4m3
  --speculative-dflash-block-size 8
  --speculative-use-block-verification
  --reasoning-parser auto
  --tool-call-parser auto
  --kv-cache-dtype fp8_e4m3
  --sleep-on-idle
  --enable-cache-report
  --ple-offload-embedding
"

HTTP_PORT="${HTTP_PORT:-8080}"

# Word splitting of SGLANG_ARGS / DEFAULT_SGLANG_ARGS is intentional.
# shellcheck disable=SC2086,SC2206
ARGS=(sglang serve ${SGLANG_ARGS:-$DEFAULT_SGLANG_ARGS} --host 0.0.0.0 --port "${HTTP_PORT}")

# The bearer token travels as a read-only file mount (API_KEY_FILE), never in
# argv; sglang reads it from a 0600 auth config written to tmpfs. json.dump
# handles escaping for any token content.
if [[ -n "${API_KEY_FILE:-}" && -s "${API_KEY_FILE}" ]]; then
  AC_AUTH_DIR="$(mktemp -d /dev/shm/api-ai-core.XXXXXXXX)"
  umask 077
  API_KEY_FILE="${API_KEY_FILE}" AC_AUTH_DIR="${AC_AUTH_DIR}" python3 - <<'PY'
import json, os
token = open(os.environ["API_KEY_FILE"]).readline().rstrip("\n")
with open(os.path.join(os.environ["AC_AUTH_DIR"], "auth.yaml"), "w") as fh:
    json.dump({"api-key": token}, fh)
    fh.write("\n")
PY
  ARGS+=(--config "${AC_AUTH_DIR}/auth.yaml")
fi

echo "Launching: ${ARGS[*]}"
exec "${ARGS[@]}"
