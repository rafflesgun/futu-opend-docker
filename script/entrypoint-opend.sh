#!/bin/sh
set -eu

# The daemon fails closed on an empty upstream setting ("invalid proxy URL"),
# so a blank compose passthrough must become "unset" before exec.
[ -n "${FUTU_UPSTREAM_PROXY:-}" ] || unset FUTU_UPSTREAM_PROXY
[ -n "${FUTU_UPSTREAM_CA_FILE:-}" ] || unset FUTU_UPSTREAM_CA_FILE

CONFIG_PATH=/etc/futu-opend/futu-opend.toml
KEYS_PATH=/etc/futu-opend/keys.json

. /usr/local/bin/rest-auth.sh

if [ ! -f "$CONFIG_PATH" ]; then
  echo "Missing futu-opend config: $CONFIG_PATH" >&2
  exit 1
fi

if [ ! -f "$KEYS_PATH" ]; then
  echo "Missing API key file: $KEYS_PATH" >&2
  exit 1
fi

prepare_rest_auth

set -- /usr/local/bin/futu-opend \
  --config "$CONFIG_PATH" \
  --rest-keys-file "$REST_KEYS_PATH" \
  --rest-tls-cert "$REST_TLS_CERT" \
  --rest-tls-key "$REST_TLS_KEY" \
  --grpc-keys-file "$KEYS_PATH" \
  --ws-keys-file "$KEYS_PATH"

if [ -n "${FUTU_OPEND_DEVICE_ID:-}" ]; then
  set -- "$@" --device-id "$FUTU_OPEND_DEVICE_ID"
fi

exec "$@"
