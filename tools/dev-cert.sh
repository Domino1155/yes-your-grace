#!/usr/bin/env bash
# Creates a short-lived self-signed certificate for LOCAL HTTPS/WSS testing only.
# Browsers reject this certificate unless they are explicitly configured to trust it.
# Production must use a certificate from a public CA (for example through Caddy).
set -euo pipefail

OUT_DIR="${1:-server/.certs}"
mkdir -p "$OUT_DIR"

openssl req -x509 -newkey rsa:2048 -nodes -days 30 \
  -keyout "$OUT_DIR/localhost.key" \
  -out "$OUT_DIR/localhost.crt" \
  -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" >/dev/null 2>&1

chmod 600 "$OUT_DIR/localhost.key"
printf 'Created local development certificate:\n  %s\n  %s\n' "$OUT_DIR/localhost.crt" "$OUT_DIR/localhost.key"
