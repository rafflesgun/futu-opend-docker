#!/bin/sh
# Shared REST auth preparation for the futu-opend entrypoints.
#
# Since upstream v1.5.0, REST API-key scope mode requires native TLS
# (--rest-tls-cert plus --rest-tls-key), and the daemon writes a
# keys.json.lock file next to the key file. That means a read-only bind
# mount of keys.json cannot be used directly: it is staged into the
# writable state volume here, and a self-signed certificate pair is
# generated on first start unless both files are provided.

FUTU_STATE_DIR=${FUTU_STATE_DIR:-/var/lib/futu}
REST_KEYS_DIR="$FUTU_STATE_DIR/rest-keys"
REST_KEYS_PATH="$REST_KEYS_DIR/keys.json"
REST_TLS_DIR="$FUTU_STATE_DIR/tls"
REST_TLS_CERT=${FUTU_REST_TLS_CERT:-$REST_TLS_DIR/rest-cert.pem}
REST_TLS_KEY=${FUTU_REST_TLS_KEY:-$REST_TLS_DIR/rest-key.pem}
REST_TLS_SAN=${FUTU_REST_TLS_SAN:-DNS:localhost,IP:127.0.0.1}

prepare_rest_auth() {
  mkdir -p "$REST_KEYS_DIR" "$REST_TLS_DIR"
  chmod 700 "$REST_KEYS_DIR" "$REST_TLS_DIR"

  cp "$KEYS_PATH" "$REST_KEYS_PATH"
  chmod 600 "$REST_KEYS_PATH"

  if [ -s "$REST_TLS_CERT" ] || [ -s "$REST_TLS_KEY" ]; then
    if [ -s "$REST_TLS_CERT" ] && [ -s "$REST_TLS_KEY" ]; then
      return 0
    fi

    echo "REST TLS certificate and key must be provided together:" >&2
    echo "  cert: $REST_TLS_CERT" >&2
    echo "  key:  $REST_TLS_KEY" >&2
    exit 1
  fi

  if ! command -v openssl >/dev/null 2>&1; then
    echo "REST TLS certificate missing and openssl is unavailable: $REST_TLS_CERT" >&2
    exit 1
  fi

  # rustls rejects X.509 v1 certificates, so force a v3 cert with a SAN.
  openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 825 \
    -keyout "$REST_TLS_KEY" \
    -out "$REST_TLS_CERT" \
    -subj "/CN=localhost" \
    -addext "subjectAltName=$REST_TLS_SAN" \
    -addext "basicConstraints=critical,CA:FALSE" \
    -addext "keyUsage=critical,digitalSignature,keyEncipherment" \
    -addext "extendedKeyUsage=serverAuth" >/dev/null 2>&1

  chmod 600 "$REST_TLS_KEY"
  chmod 644 "$REST_TLS_CERT"
}
