# Ente Space (self-hosted web app)

Build the **Ente Space** web frontend as a Docker image, push it to GitHub
Container Registry (GHCR), then run it on a server with an existing Ente
museum (API) instance. The app listens on port **3013**.

> The official prebuilt `ghcr.io/ente/web` image does **not** include the Space
> app, so we build it ourselves from this repo and host it on our own GHCR.

## Files

| File                       | Purpose                                                         |
| -------------------------- | -------------------------------------------------------------- |
| `Dockerfile`               | Builds `web/apps/space` into a static export served by nginx   |
| `build-push.sh`             | Multi-arch build + push to `ghcr.io/<owner>/ente-space-web`     |
| `docker-compose.space.yml` | Server-side compose: pulls the prebuilt image from GHCR, 3013 |

## Prerequisites

- A running museum (API) reachable at e.g. `https://api.example.org`
- Docker + Docker Compose on both your **dev machine** (to build) and your
  **server** (to run)
- A GitHub account with a token that has `write:packages` (to push) and
  `read:packages` (to pull on the server)

## 1. Build & push the image (dev machine)

From the repository root:

```sh
# One-time: ensure your GitHub token can push packages
gh auth refresh -s write:packages
gh auth token | docker login ghcr.io -u <your-github-user> --password-stdin

# Build linux/amd64 + linux/arm64 and push as :latest + :<git-sha>
./web/apps/space/build-push.sh

# (optional smoke test without pushing — native arch only)
./web/apps/space/build-push.sh --no-push
```

The image is published as `ghcr.io/<your-github-user>/ente-space-web` and is
**private** by default. To change visibility, go to the package settings page
on GitHub.

## 2. Deploy on the server

Authenticate to GHCR (token needs `read:packages`):

```sh
echo "<PAT-with-read:packages>" | docker login ghcr.io -u <your-github-user> --password-stdin
```

Edit `docker-compose.space.yml` to set your GHCR image and museum API origin,
then:

```sh
docker compose -f docker-compose.space.yml pull
docker compose -f docker-compose.space.yml up -d
```

The app is now live on **port 3013**. Put a reverse proxy (Caddy, nginx, or
Traefik) in front for TLS, e.g. serving `https://space.example.org → :3013`.

> ⚠️ **To update the image later, always `down` first:**
> ```sh
> docker compose -f docker-compose.space.yml down && \
> docker compose -f docker-compose.space.yml pull && \
> docker compose -f docker-compose.space.yml up -d
> ```
> A bare `up -d` will **reuse the old container** (image digest unchanged) and
> the startup `ENTE_API_ORIGIN` substitution won't re-run, leaving the old API
> URL baked in.

## 3. Point your museum at Space (required)

Your existing museum's `museum.yaml` needs to know where Space lives. Add (or
update) the `apps.space` origin and the `space.assets` block:

```yaml
apps:
  space: https://space.example.org   # where this Space web app is reachable

space:
  assets:
    primaryBucket: b2-eu-cen          # an S3 bucket configured under s3:
  # webPush:                          # optional, for push notifications
  #   publicKey:
  #   privateKey:
  #   subscriber:
```

Generate VAPID keys (only if you enable `webPush`), run inside `server/`:

```sh
go run tools/gen-vapid-keys/main.go
```

Restart museum after editing.

## 4. Browser gotchas (if login fails with a CORS error)

If the page loads but login fails with a CORS error pointing at the **wrong**
host, the browser is likely holding stale data:

1. **Clear site data** — DevTools → Application → Storage → "Clear site data",
   or open the app in a **private window**.
2. **Unregister the service worker** — DevTools → Application → Service Workers
   → Unregister, then close ALL tabs and reopen. (The web-push service worker
   can serve a stale cached JS file that survives normal cache clears.)
3. **Purge Cloudflare** (if `space.example.org` is behind Cloudflare) —
   dashboard → Caching → Configuration → Purge Everything.

Verify the container itself is correct:

```sh
docker exec ente-space-web sh -c \
  'grep -o "https://[a-z.]*example.org" /out/space/_next/static/chunks/pages/_app-*.js | sort -u'
```

That should print your museum URL, not a stale one.

## TL;DR

```sh
# dev machine: build + push
./web/apps/space/build-push.sh

# server: pull + run (set ENTE_API_ORIGIN to YOUR museum)
docker compose -f docker-compose.space.yml down && \
docker compose -f docker-compose.space.yml pull && \
docker compose -f docker-compose.space.yml up -d

# museum.yaml: add apps.space + space.assets.primaryBucket, restart museum
# browser: clear site data + unregister service worker if login fails
```

Open `https://space.example.org`, sign up, done.