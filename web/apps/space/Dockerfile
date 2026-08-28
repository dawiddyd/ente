# Build the Ente Space web app (web/apps/space) as a static export and serve
# it with nginx on port 3013.
#
# This mirrors the approach of the official web/Dockerfile but only builds the
# Space app. The API endpoint is injected at container start via ENTE_API_ORIGIN
# (default http://localhost:8080), using the same placeholder substitution used
# by the official image.
#
# Build from the repository root (context needs both web/ and rust/):
#   docker build -f web/apps/space/Dockerfile -t ente/space-web .

FROM node:24 AS builder

RUN apt-get update && apt-get install -y curl build-essential && rm -rf /var/lib/apt/lists/* && \
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable --target wasm32-unknown-unknown
ENV PATH="/root/.cargo/bin:${PATH}"

WORKDIR /build
COPY web/ ./web
COPY rust/ ./rust

WORKDIR /build/web

# Placeholder that gets replaced by $ENTE_API_ORIGIN at container start.
ENV NEXT_PUBLIC_ENTE_ENDPOINT=ENTE_API_ORIGIN_PLACEHOLDER

RUN npm ci
RUN npm run build:space

FROM nginx

WORKDIR /out
COPY --from=builder /build/web/apps/space/out /out/space

COPY <<'EOF' /etc/nginx/conf.d/default.conf
server {
    listen 3013;
    #listen [::]:3013;
    root /out/space;
    location / { try_files $uri $uri.html /index.html; }
}
EOF

EXPOSE 3013

ENV ENTE_API_ORIGIN=http://localhost:8080

COPY <<EOF /docker-entrypoint.d/90-replace-ente-env.sh
find /out -name '*.js' | \
    xargs sed -i'' "s#ENTE_API_ORIGIN_PLACEHOLDER#\$ENTE_API_ORIGIN#g"
EOF
RUN chmod +x /docker-entrypoint.d/90-replace-ente-env.sh

COPY <<'EOF' /docker-entrypoint.d/40-enable-ipv6.sh
#!/bin/sh
if [ -f /proc/net/if_inet6 ]; then
    sed -i 's/#listen \[::\]:/listen [::]:/g' /etc/nginx/conf.d/default.conf
fi
EOF
RUN chmod +x /docker-entrypoint.d/40-enable-ipv6.sh