FROM python:3.11-alpine AS builder

RUN apk update && apk upgrade --no-cache libcrypto3 libssl3 openssl
RUN apk add --no-cache alpine-sdk linux-headers
RUN pip install poetry==2.1.1
RUN pip install --upgrade pip

WORKDIR /app

# Install split into two steps (the dependencies and the sources)
# in order to leverage the Docker caching
COPY pyproject.toml poetry.lock poetry.toml README.md ./
RUN poetry install --no-interaction --no-ansi --no-cache --no-root \
  --no-directory --only main

COPY aidial_bing_grounding aidial_bing_grounding
RUN poetry install --no-interaction --no-ansi --no-cache --only main

FROM python:3.11-alpine AS server

RUN apk update && apk upgrade --no-cache libcrypto3 libssl3 openssl zlib

# CVE-2023-52425
RUN apk upgrade --no-cache libexpat
# CVE-2026-107364, CVE-2026-112315..112323, CVE-2026-118380, CVE-2026-119079,
# CVE-2026-40355, CVE-2026-40356, CVE-2026-71199, CVE-2026-71200
RUN apk upgrade --no-cache krb5-libs
# CVE-2026-124747
RUN apk upgrade --no-cache busybox busybox-binsh ssl_client
# CVE-2026-119586
RUN apk upgrade --no-cache sqlite-libs
# CVE-2026-23949
RUN pip install setuptools==80.10.2
# CVE-2026-24049
RUN pip install wheel==0.46.2

WORKDIR /app

# Copy the sources and virtual env. No poetry.
RUN adduser -u 1001 --disabled-password --gecos "" appuser
COPY --chown=appuser --from=builder /app .

COPY ./scripts/docker_entrypoint.sh /docker_entrypoint.sh
RUN chmod +x /docker_entrypoint.sh

EXPOSE 5000

ENV PYDANTIC_V2=True

USER appuser
ENTRYPOINT ["/docker_entrypoint.sh"]

HEALTHCHECK --interval=10s --timeout=5s --start-period=30s --retries=6 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:5000/health || exit 1

CMD ["uvicorn", "aidial_bing_grounding.app:app", "--host", "0.0.0.0", "--port", "5000"]
