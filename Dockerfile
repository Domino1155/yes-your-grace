# syntax=docker/dockerfile:1
#
# Yes, Your Grace! - browser game + co-op server image for Fly.io.
#
# Build context: the project root (the folder with server/, shared/, client/).
#   docker build -t yes-your-grace .
#
# One app serves both:
#   - the browser game (client/build/web) at /
#   - the authoritative Node.js 24 co-op server: WebSocket /ws (protocol v2)
#     and GET /healthz
# The web client connects to /ws on its own origin, so players need only the
# page link (https://<app>.fly.dev/).
#
# Stage 1 compiles server/src and shared/protocol (TypeScript) into server/dist.
# Stage 2 ships the browser build, server/dist, the production dependencies
# (ws, zod, pg) and the game data that the server reads at startup.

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

# The browser game, served by the same server (POC_STATIC_DIR in fly.toml).
COPY client/build/web ./client/build/web
# Compiled JavaScript and the JSON game data used at startup.
# fly.toml sets DATA_DIR=/app/shared/data.
COPY --from=build /app/server/dist ./server/dist
COPY --from=build /app/shared/data ./shared/data

# /data is where the Fly volume is mounted (DATABASE_PATH=/data/game.db, BACKUP_DIR=/data/backups).
RUN mkdir -p /data

WORKDIR /app/server
EXPOSE 8080
CMD ["node", "dist/server/src/index.js"]
