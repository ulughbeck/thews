# Thews with everything it needs to build and run apps. It needs no extra privileges and doesn't run as root.
# Build it from the project folder: docker build -f deploy/Dockerfile -t thews .
# It has the browser for pages and the libraries that this needs. Add --build-arg BROWSER=no to leave both out, and run it with
# THEWS_BROWSER=none then. Without deploy/seccomp.json, Docker refuses the browser's sandbox.
FROM debian:trixie-slim AS base
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates clang libcurl4t64 libssl3t64 tzdata \
  && rm -rf /var/lib/apt/lists/* && useradd --uid 10001 --create-home thews && install -d -o thews /thews /data -m 700

FROM base AS build
RUN apt-get update && apt-get install -y --no-install-recommends curl git libcurl4-openssl-dev libssl-dev rsync xz-utils
USER thews
WORKDIR /thews
COPY --chown=thews scripts/setup scripts/setup
COPY --chown=thews scripts/libs scripts/libs
RUN scripts/setup
COPY --chown=thews . .
ARG BROWSER=yes
RUN scripts/build && { [ "$BROWSER" = no ] || scripts/browser; } && rm -rf .tmp .tools/pkgs

FROM base
ARG BROWSER=yes
RUN [ "$BROWSER" = no ] || { apt-get update && apt-get install -y --no-install-recommends fonts-liberation libasound2t64 \
  libatk-bridge2.0-0t64 libatk1.0-0t64 libatspi2.0-0t64 libcairo2 libcups2t64 libdbus-1-3 libgbm1 libglib2.0-0t64 libnspr4 libnss3 \
  libpango-1.0-0 libx11-6 libxcb1 libxcomposite1 libxdamage1 libxext6 libxfixes3 libxkbcommon0 libxrandr2 && rm -rf /var/lib/apt/lists/*; }
COPY --from=build --chown=root:root /thews/bin /thews/bin
COPY --from=build --chown=root:root /thews/.tools /thews/.tools
COPY --from=build --chown=root:root /thews/sdk /thews/sdk
COPY --from=build --chown=root:root /thews/apps /thews/apps
RUN chmod 755 /thews
USER thews
WORKDIR /thews
ENV THEWS_DATA=/data THEWS_ROOT=/thews THEWS_URL=http://127.0.0.1:7433
VOLUME /data
EXPOSE 7433
CMD ["/thews/bin/thews", "serve", "--listen", "0.0.0.0"]
