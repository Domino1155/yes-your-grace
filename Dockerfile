# syntax=docker/dockerfile:1
#
# Yes, Your Grace! - co-op server image for Fly.io.
#
# Build context: the project root (the folder with server/ and shared/).
#   docker build -t yes-your-grace-coop .
#
# The game client stays on GitHub Pages / Freebuff Sites. This image only runs
# the authoritative Node.js 24 co-op server: WebSocket /ws (protocol v2) and
# GET /healthz.
#
# Stage 1 compiles server/src and shared/protocol (TypeScript) into server/dist.
# Stage 2 ships only server/dist, the production dependencies (ws, zod) and the
# game data that the server reads at startup.

FROM node:24-slim AS build
WORKDIR /app

# Install the exact lockfile dependencies first so Docker can cache this layer.
COPY server/package.json server/package-lock.json ./server/
RUN cd server && npm ci

# Build server/dist/server/src/index.js and server/dist/shared/protocol/*.js.
COPY server ./server
COPY shared ./shared
RUN cd server && npm run build

FROM node:24-slim AS runtime
ENV NODE_ENV=production
WORKDIR /app

# Production dependencies only.
COPY server/package.json server/package-lock.json ./server/
RUN cd server && npm ci --omit=dev && npm cache clean --force

# Compiled JavaScript and the JSON game data used at startup.
# fly.toml sets DATA_DIR=/app/shared/data.
COPY --from=build /app/server/dist ./server/dist
COPY --from=build /app/shared/data ./shared/data

# /data is where the Fly volume is mounted (PROFILE_STORE=/data/profiles.json).
# /app/static is an empty folder for POC_STATIC_DIR: this image does not serve
# the browser game, so static requests get a clear 503 instead of a path error.
RUN mkdir -p /data /app/static

WORKDIR /app/server
EXPOSE 8080
CMD ["node", "dist/server/src/index.js"]
