ARG BASE_IMAGE=lmsysorg/sglang:latest-runtime
FROM ${BASE_IMAGE}

# TORCHINDUCTOR_COMPILE_THREADS=2 bounds parallel torch-inductor compiles
# (override at runtime: docker run -e TORCHINDUCTOR_COMPILE_THREADS=N).
ENV TORCHINDUCTOR_COMPILE_THREADS=2 \
    HF_HOME=/app/models \
    HF_HUB_CACHE=/app/models/hub \
    TRANSFORMERS_CACHE=/app/models/hub \
    XDG_CACHE_HOME=/app/models \
    FLASHINFER_DISABLE_VERSION_CHECK=1 \
    PYTHONUNBUFFERED=1

RUN mkdir -p /app/models
WORKDIR /app

COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=30s --start-period=900s --retries=5 \
  CMD curl -fsS http://127.0.0.1:8080/health || exit 1

CMD ["/app/entrypoint.sh"]
