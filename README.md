# api-ai-core

Serve `nvidia/Qwen4-35B-A3B-NVFP4` as the OpenAI-compatible model `ai-core`
with SGLang in Docker. Minimal launcher derived from
[ynotopec/qwen36-sglang](https://github.com/ynotopec/qwen36-sglang): the
default SGLang argument list is baked into `entrypoint.sh`, there is no
per-flag configuration layer.

## Requirements

- Docker + NVIDIA Container Toolkit
- NVIDIA GPU (target: GB10 / DGX Spark, unified memory) with enough
  VRAM/memory headroom for a 35B MoE + draft model
- Network access to the Hugging Face Hub for the first model download
  (cached in `$HF_HOME`, mounted at `/app/models`)

## Quick start

```bash
cp .env.example .env        # install.sh also creates it on first run
# edit .env: set API_KEY=***
./install.sh                # pulls BASE_IMAGE, builds api-ai-core:latest
./run.sh                    # listens on 0.0.0.0:8080
docker logs -f api-ai-core  # boot takes several minutes (weights + compile)
```

Test:

```bash
curl -s http://127.0.0.1:8080/v1/chat/completions \
  -H "Authorization: Bearer $API_KEY" -H "Content-Type: application/json" \
  -d '{"model": "ai-core", "messages": [{"role": "user", "content": "hi"}]}'
```

## Configuration

All variables are optional except `API_KEY` (see `.env.example`):

| Variable | Default | Purpose |
|---|---|---|
| `API_KEY` | — (required) | Bearer token for the API. Written to a 0600 file and bind-mounted; never passed in `docker run` argv. |
| `BASE_IMAGE` | `lmsysorg/sglang:latest-runtime` (Dockerfile) | Base SGLang image used by `install.sh`. `.env.example` ships `lmsysorg/sglang:qwen4` (multi-arch amd64/arm64). |
| `SERVED_MODEL_NAME` | `ai-core` | Served model name used by the built-in entrypoint defaults. When `SGLANG_ARGS` is set (as `.env.example` does), its `--served-model-name` wins. |
| `HOST_IP` / `PUBLISH_PORT` | `0.0.0.0` / `8080` | Host bind address / port. |
| `GPU_DEVICE` | `all` | `--gpus` value, or a `nvidia.com/gpu=N` device spec. |
| `SHM_SIZE` | `16g` | Container shared memory. |
| `RESTART_POLICY` | `unless-stopped` | Docker restart policy (`no` → `--rm`). |
| `HF_HOME` | `~/.cache/huggingface` | Host model cache directory. |
| `HF_TOKEN` | — | Optional; avoids Hub rate limits. Export before `run.sh`. |
| `TORCHINDUCTOR_COMPILE_THREADS` | `2` (image `ENV`) | Parallel torch-inductor compile threads; bounds first-boot compile CPU usage. |

## Default serving configuration

`entrypoint.sh` launches SGLang with (`.env.example` mirrors the same list
explicitly in `SGLANG_ARGS`; keep the two in sync):

```
--model-path nvidia/Qwen4-35B-A3B-NVFP4
--served-model-name ai-core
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
```

### Overriding

Set `SGLANG_ARGS` (in `.env` or environment) to replace the whole argument
list. `--host`, `--port` are always appended by the entrypoint; do not pass
them yourself.

```bash
SGLANG_ARGS="--model-path other/model --served-model-name x --tp 1" ./run.sh
```

## Known caveats

- **`--reasoning-parser auto` / `--tool-call-parser auto`**: auto-detection
  resolves only from the checkpoint's HF chat template. Some NVFP4 builds
  (e.g. the RadixArk `Qwen4-35B-A3B` checkpoint used here) ship no chat
  template, in which case SGLang logs *"could not detect … Disabling"* and
  both parsers stay off: no `reasoning_content` split and no `tool_calls`
  parsing. If that warning appears at boot, re-run with explicit parsers in
  `SGLANG_ARGS` (e.g. `--reasoning-parser qwen4 --tool-call-parser qwen4`).
- **`--kv-cache-dtype fp8_e4m3` + `--speculative-draft-kv-cache-dtype fp8_e4m3`**
  pin the KV recipe to fp8. An fp4 KV recipe (`fp4_e4m3_block16`) auto-selects
  only when the draft dtype is unset/`auto`, and crashes the DFLASH scheduler
  with block verification on current builds — keep fp8 unless upstream says
  otherwise.
- **`--ple-offload-embedding`** on GB10 unified memory: the default `pinned`
  backend frees little GPU-visible memory. The DGX-Spark-intended variant is
  `--ple-offload-backend file --ple-offload-dir <dir>` (add a host mount for
  `<dir>` via a custom `SGLANG_ARGS` run).
- Flag validity moves fast with SGLang releases; when in doubt check the
  installed `sglang/srt/arg_groups/fields/` inside the image, not the web
  docs.

## License

MIT — see [LICENSE](LICENSE).
