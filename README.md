# FUTU-OpenD-rs Docker Bundle

Personal Docker deployment for `FUTU-OpenD-rs` with native `arm64`
and `amd64` builds, an HTTP MCP service, and repo-local nanobot
assets.

## What this repo provides

- one native Docker image that bundles `futu-opend`, `futu-mcp`, and `futucli`
- one default single-container runtime that starts `opend` and `mcp` together
- a `toml`-first runtime configuration workflow under `examples/`
- repo-local nanobot MCP templates and the compliant skill package under `skills/`

## Supported architectures

- `linux/arm64`
- `linux/amd64`

The image build downloads the matching upstream `FUTU-OpenD-rs`
release for the target architecture and runs it natively. There is no
translation layer in this bundle.

## Runtime model

This repo packages the Rust-native `FUTU-OpenD-rs` runtime rather than
the legacy desktop OpenD distribution.

- `opend` runs the trading gateway and exposes:
  - native TCP on `11111`
  - REST/health over HTTPS on `22222` (Bearer-token auth, self-signed cert)
  - gRPC on `33333`
- `mcp` runs in the same container and serves HTTP MCP on `38765`
- the container mounts repo-local config files from `examples/`
- persistent runtime state and logs live in the named volumes
  `futu-state` and `futu-log`

The MCP service is published on `38765` and serves HTTP MCP requests at `/mcp`.

## Quick start

1. Edit `examples/futu-opend.toml` with your account, region, and
   platform settings.
1. Generate or rotate the plaintext bearer token you want MCP clients
   to send, hash that token, and store the hash plus scopes in
   `examples/keys.json`. The checked-in example token is
   `fc_replace_me`.
1. Adjust `examples/futu-mcp.toml` if you want to change the default
   MCP HTTP listen address or audit log path.
1. Run `docker compose up -d --build`.
1. Point your MCP client at `http://<host>:38765/mcp` and send the
   plaintext token in `Authorization: Bearer <token>`.

The default startup path uses `FUTU_MCP_API_KEY` for the local MCP bearer
token. Keep that plaintext token aligned with the matching `sha256:`
entry in `examples/keys.json`, or override it with a different local
environment value when you launch the container.

## Configuration workflow

The runtime is configured with mounted files, not generated config or a
startup-only environment variable shim.

### `examples/futu-opend.toml`

Primary gateway configuration for `futu-opend`.

- login identity and password or password MD5
- market region such as `cn`, `hk`, or `us`
- platform such as `futunn` or `moomoo`
- listen addresses and ports for TCP, REST, and gRPC
- logging and language settings

The example stack leaves REST on plain HTTP, so it does not pass
`--rest-keys-file`. Native REST key authentication requires both
`--rest-tls-cert` and `--rest-tls-key`; configure and mount those files before
enabling REST key authentication.

Mounted in compose as `/etc/futu-opend/futu-opend.toml`.

### `examples/futu-mcp.toml`

Configuration for the MCP service running in the same container.

- upstream gateway target, defaulting to `opend:11111`
- `keys.json` path for MCP auth and capability mapping
- bearer token env supplied by compose, defaulting to `fc_replace_me`
- HTTP listen address, defaulting to `:38765`
- audit log path

Mounted in compose as `/etc/futu-opend/futu-mcp.toml`.

### `examples/keys.json`

Hashed key records and scope mapping for `futu-mcp`.

Clients send a plaintext bearer token. `futu-mcp` hashes the presented
token and compares it with the stored `hash` entries in this file.

Compose mounts the file into the container for the MCP auth flow. The
combined `both` startup path requires `/etc/futu-opend/keys.json` for MCP;
OpenD REST key authentication is separate and requires native REST TLS.

## Runtime usage

Start or rebuild the local bundle with both OpenD and MCP in one
container:

```bash
docker compose up -d --build
```

The image entrypoint is mode-aware and defaults to `both` through Docker
`CMD`. These mode values are supported:

- `both`: start OpenD and MCP together
- `opend`: start only OpenD
- `mcp`: start only MCP
- `setup`: print the full OpenD `--setup-only` command and keep the
  container alive for SMS verification flow

For a direct `docker run` flow, mount both TOML files plus `keys.json`:

```bash
docker run --rm \
  -e FUTU_MCP_API_KEY=fc_replace_me \
  -e FUTU_OPEND_DEVICE_ID=your-stable-device-id \
  -v "$PWD/examples/futu-opend.toml:/etc/futu-opend/futu-opend.toml:ro" \
  -v "$PWD/examples/futu-mcp.toml:/etc/futu-opend/futu-mcp.toml:ro" \
  -v "$PWD/examples/keys.json:/etc/futu-opend/keys.json:ro" \
  -p 11111:11111 \
  -p 22222:22222 \
  -p 33333:33333 \
  -p 38765:38765 \
  futu-opend-rs:local
```

This default startup path launches `futu-opend` first, waits for
`https://127.0.0.1:22222/health` (with `curl -k`, because the certificate
is self-signed), then starts `futu-mcp`.

You can override the default mode by passing a command argument:

```bash
docker run --rm futu-opend-rs:local
docker run --rm futu-opend-rs:local opend
docker run --rm futu-opend-rs:local mcp
docker run --rm futu-opend-rs:local setup
```

In real usage, mount the required files for each mode. For example, setup
mode needs the OpenD config and `keys.json`:

```bash
docker run --rm \
  -e FUTU_OPEND_DEVICE_ID=your-stable-device-id \
  -v "$PWD/examples/futu-opend.toml:/etc/futu-opend/futu-opend.toml:ro" \
  -v "$PWD/examples/keys.json:/etc/futu-opend/keys.json:ro" \
  futu-opend-rs:local setup
```

Setup mode does not start normal OpenD or MCP services. It prints the
exact OpenD command with `--setup-only` to the container logs and keeps
the container alive so you can complete SMS verification manually.

If you want OpenD to reuse a fixed device ID, set
`FUTU_OPEND_DEVICE_ID` when you launch the container. This is optional;
the entrypoint maps it to `--device-id`.

If you are using Compose, add an optional environment entry under
`opend`:

```yaml
services:
  opend:
    environment:
      FUTU_OPEND_DEVICE_ID: your-stable-device-id
```

Build and push a multi-arch image:

```bash
docker buildx create --name multiarch --driver docker-container --use
docker buildx inspect --bootstrap
docker buildx build --platform linux/amd64,linux/arm64 --push \
  -t rafflesg/futo-opend:latest .
```

The Dockerfile stays pinned by default through `FUTU_OPEND_RS_VER`, so a
plain build remains reproducible:

```bash
docker build .
docker build --build-arg FUTU_OPEND_RS_VER=1.4.70 .
```

If you want the newest upstream Linux tarball at build time, opt in with
`latest`:

```bash
docker build --no-cache --build-arg FUTU_OPEND_RS_VER=latest .
docker buildx build --platform linux/amd64,linux/arm64 \
  --no-cache \
  --build-arg FUTU_OPEND_RS_VER=latest .
```

When `FUTU_OPEND_RS_VER=latest`, the build helper fetches
`https://www.futuapi.com/download/`, reads the actual Linux tarball name
from the `二进制下载` table for the target architecture, downloads the
matching `.tar.gz` plus `.sha256`, verifies the checksum, and then
extracts that release into the image build stage.

Docker does not know that `latest` depends on live upstream page content,
so a cached build can reuse the previous resolved release. Use `--no-cache`
when you want Docker to re-check upstream and pull a newer latest version.

If `docker buildx build` fails with `Multi-platform build is not supported
for the docker driver`, the active builder is using the plain `docker`
driver. Switch to a container-backed builder first:

```bash
docker buildx use multiarch
docker buildx inspect --bootstrap
```

Stop the stack:

```bash
docker compose down
```

Check service status:

```bash
docker compose ps
```

The default stack exposes these ports:

- `11111` for the native OpenD TCP gateway
- `22222` for the OpenD REST API and health endpoints over HTTPS
- `33333` for the OpenD gRPC endpoint
- `38765` for the MCP HTTP server

## REST authentication and TLS

Upstream v1.5.0 made native TLS mandatory for REST API-key mode, so the
container serves REST over HTTPS with Bearer-token auth:

- `examples/keys.json` stays a read-only mount. It is copied to
  `/var/lib/futu/rest-keys/keys.json` on the `futu-state` volume because
  the daemon locks the file in place (`keys.json.lock`).
- a self-signed X.509 v3 certificate pair is generated on first start at
  `/var/lib/futu/tls/rest-cert.pem` and `rest-key.pem`, then reused on
  later restarts. Mount your own pair at the same paths, or point
  `FUTU_REST_TLS_CERT` / `FUTU_REST_TLS_KEY` elsewhere, to skip
  generation.
- `FUTU_REST_TLS_SAN` overrides the certificate SAN (default
  `DNS:localhost,IP:127.0.0.1`). Add your host name if you call the API
  from another machine without disabling verification.
- `OPEND_HEALTH_URL` overrides the startup health probe. The default is
  `https://127.0.0.1:22222/health`. Set it to `/readyz` when strict stock-list
  readiness is required.

```bash
curl -k -H "Authorization: Bearer fc_replace_me" \
  https://127.0.0.1:22222/api/global-state
```

Mutating endpoints require a key with the matching scope; `trade:real`
is intentionally absent from the example key. The `/livez`, `/health`
and `/readyz` probes stay unauthenticated so container health checks
keep working.

## Upstream connectivity

Startup logs in `NetworkUnreachable` / `raw_os_error=Some(101)` for
`auth.moomoo.com`, or `webtcp_connect_failed` for the site-config fetch,
mean the container has no route to the upstream hosts. That is a host
networking problem, not a container configuration problem: DNS still
resolves (Docker's embedded resolver forwards to the host), so only
outbound TCP is failing.

Check in this order, on the host that runs the container:

```bash
# 1. host egress
curl -sS -o /dev/null -w 'host  %{http_code} via %{remote_ip}\n' \
  --max-time 8 https://auth.moomoo.com/authority/salt

# 2. container egress with a stock image
docker run --rm curlimages/curl -sS -o /dev/null \
  -w 'ctr   %{http_code} via %{remote_ip}\n' \
  --max-time 8 https://auth.moomoo.com/authority/salt

# 3. what the container thinks its routes and resolvers are
docker compose exec opend cat /proc/net/route /etc/resolv.conf

# 4. anything rejecting forwarded traffic
sudo iptables -t nat -S POSTROUTING
sudo iptables -S OUTPUT | grep -i reject
```

`400` from `/authority/salt` is a success signal: the request reached the
server. If the host works but the container does not, look at Docker NAT
and at host firewalls or VPN kill-switches that `REJECT` with
`icmp-net-unreachable`, which surfaces as `ENETUNREACH` on every attempt.
If neither works, the host has no egress to those addresses and you need
a proxy.

Route upstream traffic through an HTTP proxy by exporting the variable
before `docker compose up` (or put it in `.env`):

```bash
FUTU_UPSTREAM_PROXY=http://user:pass@proxy.example.com:3128 \
  docker compose up -d
```

Constraints from upstream, all of which fail closed:

- only `http://` is accepted; percent-encode proxy credentials
- HTTPS, WebTCP and backend TCP all use `CONNECT`, and a refused CONNECT
  never falls back to a direct connection
- the setting freezes on first use, so restart after changing it
- an empty value is rejected, so the entrypoints unset
  `FUTU_UPSTREAM_PROXY` / `FUTU_UPSTREAM_CA_FILE` when they are blank

`FUTU_UPSTREAM_CA_FILE` appends a trusted PEM bundle for upstream TLS
when the proxy intercepts certificates.

## Python sample usage

You can test the deployed OpenD container from another machine, such as
your development laptop, by connecting to the native TCP gateway on
port `11111` with the upstream Python client.

Create a local virtual environment and install the sample dependency:

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r samples/python/requirements.txt
```

Run the smoke test against the Pi4 host:

```bash
python samples/python/quote_smoke_test.py \
  --host 192.168.1.50 \
  --code HK.00700
```

Optional flags:

- `--port` defaults to `11111`

Notes:

- the container must already be running and reachable from your laptop
- OpenD must be logged in and ready to serve quote requests
- the symbol you pass to `--code` must be valid for your account's
  available market data access

## MCP usage for nanobot

Nanobot can talk to the MCP service over HTTP.

- endpoint: `http://<host>:38765/mcp`
- header: `Authorization: Bearer <plaintext token>`

Bearer-token flow:

- the client keeps and sends the plaintext token
- `examples/keys.json` stores the corresponding `sha256:` hash and
  allowed scopes
- `futu-mcp` checks the presented token against those stored hashes

See:

- `nanobot/README.md` for the integration notes
- `nanobot/mcp-http-example.json` for an MCP client template
- `skills/moomooapi/SKILL.md` for the compliant market/trading
  skill package

Start with read-only scopes such as `qot:read` and `acc:read`, then
separate any simulated or live trading access into distinct keys.

## Repo layout

Important runtime and integration assets live here:

- `Dockerfile` builds the native multi-arch `FUTU-OpenD-rs` image
- `docker-compose.yaml` defines the local single-container stack
- `examples/futu-opend.toml` is the gateway config template
- `examples/futu-mcp.toml` is the MCP config template
- `examples/keys.json` stores hashed MCP bearer-token entries and scopes
- `nanobot/README.md` documents nanobot MCP setup
- `nanobot/mcp-http-example.json` contains a ready-to-edit MCP HTTP
  client example
- `skills/moomooapi/SKILL.md` contains the compliant market/trading
  skill package

## Migration note

Older revisions of this repo targeted the legacy upstream OpenD
runtime. Current `main` is centered on `FUTU-OpenD-rs` only.

If you are migrating from an older checkout, update your workflow to use:

- mounted `toml` config files under `examples/`
- `examples/keys.json` for MCP auth
- the default single-container startup for both `opend` and `mcp`

If an older checkout mentions compatibility shims, generated config,
interactive verification steps, injected key files, env-only login
startup, or a separate default `opend` and `mcp` container topology,
ignore that guidance and follow the file-mounted rs-native combined
startup workflow here instead.

The image runs as the container default root user so bind-mounted host
directories stay writable without UID/GID mismatches from the old
`futu` service account model.

## Disclaimer

This project is not affiliated with [Futu Securities International (Hong Kong) Limited](https://www.futuhk.com/).
