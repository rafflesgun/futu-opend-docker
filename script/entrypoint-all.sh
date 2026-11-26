#!/bin/sh
set -eu

# The daemon fails closed on an empty upstream setting ("invalid proxy URL"),
# so a blank compose passthrough must become "unset" before exec.
[ -n "${FUTU_UPSTREAM_PROXY:-}" ] || unset FUTU_UPSTREAM_PROXY
[ -n "${FUTU_UPSTREAM_CA_FILE:-}" ] || unset FUTU_UPSTREAM_CA_FILE

OPEND_CONFIG_PATH=/etc/futu-opend/futu-opend.toml
MCP_CONFIG_PATH=/etc/futu-opend/futu-mcp.toml
KEYS_PATH=/etc/futu-opend/keys.json
AUDIT_LOG_PATH=/root/.futu-opend-rs/Log/
OPEND_REST_PORT=${OPEND_REST_PORT:-22222}
OPEND_HEALTH_URL=${OPEND_HEALTH_URL:-https://127.0.0.1:${OPEND_REST_PORT}/health}
OPEND_HEALTH_RETRIES=${OPEND_HEALTH_RETRIES:-60}
OPEND_HEALTH_DELAY=${OPEND_HEALTH_DELAY:-5}

. /usr/local/bin/rest-auth.sh

opend_health_ok() {
  if curl -fsSk "$OPEND_HEALTH_URL" >/dev/null 2>&1; then
    return 0
  fi

  # Newer builds may gate the readiness endpoint behind the API key.
  if [ -n "${FUTU_MCP_API_KEY:-}" ]; then
    curl -fsSk -H "Authorization: Bearer $FUTU_MCP_API_KEY" \
      "$OPEND_HEALTH_URL" >/dev/null 2>&1
  else
    return 1
  fi
}

validate_opend_inputs() {
  if [ ! -f "$OPEND_CONFIG_PATH" ]; then
    echo "Missing futu-opend config: $OPEND_CONFIG_PATH" >&2
    exit 1
  fi

  if [ ! -f "$KEYS_PATH" ]; then
    echo "Missing API key file: $KEYS_PATH" >&2
    exit 1
  fi
}

validate_mcp_inputs() {
  if [ ! -f "$MCP_CONFIG_PATH" ]; then
    echo "Missing futu-mcp config: $MCP_CONFIG_PATH" >&2
    exit 1
  fi

  if [ ! -f "$KEYS_PATH" ]; then
    echo "Missing API key file: $KEYS_PATH" >&2
    exit 1
  fi
}

terminate_children() {
  trap - INT TERM

  if [ -n "${MCP_PID:-}" ]; then
    kill "$MCP_PID" 2>/dev/null || true
  fi

  if [ -n "${OPEND_PID:-}" ]; then
    kill "$OPEND_PID" 2>/dev/null || true
  fi
}

run_opend() {
  validate_opend_inputs
  prepare_rest_auth
  set -- /usr/local/bin/futu-opend \
    --config "$OPEND_CONFIG_PATH" \
    --rest-keys-file "$REST_KEYS_PATH" \
    --rest-tls-cert "$REST_TLS_CERT" \
    --rest-tls-key "$REST_TLS_KEY" \
    --grpc-keys-file "$KEYS_PATH" \
    --ws-keys-file "$KEYS_PATH" \
    --tz "Asia/Kuala_Lumpur" \
    --allow-tcp-unauthenticated \
    --audit-log "$AUDIT_LOG_PATH"

  if [ -n "${FUTU_OPEND_DEVICE_ID:-}" ]; then
    set -- "$@" --device-id "$FUTU_OPEND_DEVICE_ID"
  fi

  exec "$@"
}

run_mcp() {
  validate_mcp_inputs
  exec /usr/local/bin/futu-mcp --config "$MCP_CONFIG_PATH"
}

run_setup() {
  validate_opend_inputs

  set -- /usr/local/bin/futu-opend --config "$OPEND_CONFIG_PATH" --tz "Asia/Kuala_Lumpur"

  if [ -n "${FUTU_OPEND_DEVICE_ID:-}" ]; then
    set -- "$@" --device-id "$FUTU_OPEND_DEVICE_ID"
  fi

  set -- "$@" --setup-only

  echo "OpenD setup command: $*"
  echo "Setup mode active; container will stay alive for SMS verification."

  while :; do
    sleep 3600
  done
}

run_both() {
  validate_opend_inputs
  validate_mcp_inputs
  prepare_rest_auth

  set -- /usr/local/bin/futu-opend \
    --config "$OPEND_CONFIG_PATH" \
    --rest-keys-file "$REST_KEYS_PATH" \
    --rest-tls-cert "$REST_TLS_CERT" \
    --rest-tls-key "$REST_TLS_KEY" \
    --grpc-keys-file "$KEYS_PATH" \
    --ws-keys-file "$KEYS_PATH" \
    --tz "Asia/Kuala_Lumpur" \
    --allow-tcp-unauthenticated \
    --audit-log "$AUDIT_LOG_PATH"

  if [ -n "${FUTU_OPEND_DEVICE_ID:-}" ]; then
    set -- "$@" --device-id "$FUTU_OPEND_DEVICE_ID"
  fi

  "$@" &
  OPEND_PID=$!

  trap terminate_children INT TERM

  i=0
  while [ "$i" -lt "$OPEND_HEALTH_RETRIES" ]; do
    if opend_health_ok; then
      break
    fi

    if ! kill -0 "$OPEND_PID" 2>/dev/null; then
      wait "$OPEND_PID"
      exit 1
    fi

    i=$((i + 1))
    sleep "$OPEND_HEALTH_DELAY"
  done

  if [ "$i" -eq "$OPEND_HEALTH_RETRIES" ]; then
    echo "Timed out waiting for OpenD health endpoint: $OPEND_HEALTH_URL" >&2
    terminate_children
    wait "$OPEND_PID" 2>/dev/null || true
    exit 1
  fi

  /usr/local/bin/futu-mcp --config "$MCP_CONFIG_PATH" &
  MCP_PID=$!

  while :; do
    if ! kill -0 "$OPEND_PID" 2>/dev/null; then
      wait "$OPEND_PID"
      terminate_children
      wait "$MCP_PID" 2>/dev/null || true
      exit 1
    fi

    if ! kill -0 "$MCP_PID" 2>/dev/null; then
      wait "$MCP_PID"
      terminate_children
      wait "$OPEND_PID" 2>/dev/null || true
      exit 1
    fi

    sleep 1
  done
}

MODE=${1:-both}

case "$MODE" in
  both)
    run_both
    ;;
  opend)
    run_opend
    ;;
  mcp)
    run_mcp
    ;;
  setup)
    run_setup
    ;;
  *)
    echo "Unsupported mode: $MODE" >&2
    echo "Supported modes: both, opend, mcp, setup" >&2
    exit 1
    ;;
esac
