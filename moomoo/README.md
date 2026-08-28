# Moomoo OpenD for arm64 🚀

Run the official **Moomoo OpenD** trading gateway on **Raspberry Pi 4** (or any arm64 Linux) — with the x86_64 binary running under QEMU user-mode emulation, **entirely inside Docker**. Zero host kernel modifications.

## Why This Exists

Moomoo only ships OpenD for **x86_64 Linux** (Ubuntu/CentOS). The Raspberry Pi 4 is **arm64**. Normally you'd need:

- A separate x86_64 machine running OpenD (current setup ✅ but extra hardware)
- Host-level `binfmt_misc` + QEMU registrations (modifies kernel state ❌)

This container bundles **everything** — QEMU emulator, x86_64 libraries, and the official OpenD binary — so it runs on any arm64 Docker host without touching the host OS.

## Architecture

```
┌─────────────────────────────────────────────┐
│  Docker Container (arm64v8/ubuntu:20.04)     │
│                                              │
│  ┌──────────────────────────────┐            │
│  │  qemu-x86_64-static          │  Static    │
│  │  (emulates x86_64 CPU)       │  binary    │
│  └──────────┬───────────────────┘            │
│             │  instruction translation       │
│  ┌──────────▼───────────────────┐            │
│  │  FutuOpenD (x86_64 binary)   │  Official  │
│  │  libf3c*.so (x86_64 libs)    │  Moomoo    │
│  └──────────┬───────────────────┘            │
│             │  library loading               │
│  ┌──────────▼───────────────────┐            │
│  │  /opt/x86_64-sysroot/        │  Extracted │
│  │  libc.so.6, libstdc++...     │  from      │
│  │  (glibc 2.27, Ubuntu 18.04)  │  amd64/    │
│  └──────────────────────────────┘  ubuntu    │
└─────────────────────────────────────────────┘
         ▲
         │ docker run
         │
┌────────┴────────┐
│  Pi4 (arm64)    │  No binfmt_misc
│  Docker Engine  │  No kernel changes
└─────────────────┘
```

## Prerequisites

- Raspberry Pi 4 running **64-bit** Raspberry Pi OS (or any arm64 Linux)
- Docker Engine installed (`curl -fsSL https://get.docker.com | sh`)
- A Moomoo account with API access enabled

## Quick Start

```bash
# 1. Clone / copy this directory to your Pi
#    (or grab the files from wherever Gun put them)

# 2. Set up your credentials
cp .env.example .env
nano .env     # Fill in FUTU_ACCOUNT_ID and FUTU_ACCOUNT_PWD_MD5

# 3. Generate an RSA key (required for non-localhost access)
openssl genrsa -out futu.pem 2048

# 4. Build the image (takes a few minutes — downloads OpenD tarball)
docker compose build

# 5. Run!
docker compose up -d

# 6. Check the logs
docker compose logs -f
```

## First-Time Login (SMS / 2FA)

On the first login, Moomoo will likely send an SMS verification code. Connect via telnet:

```bash
# Connect to the telnet port
telnet 127.0.0.1 22222

# You'll see a prompt asking for verification code.
# Type the code from your SMS:
input_phone_verify_code 123456
```

If a CAPTCHA image appears, extract it from the volume:

```bash
docker cp moomoo-opend:/home/moomoo/.com.futunn.FutuOpenD/F3CNN/PicVerifyCode.png .
# View the image, then send:
input_pic_verify_code <code_from_image>
```

> **Pro tip:** After successful login, the session is persisted in the `moomoo_opend_data` volume. Container restarts won't trigger re-verification (unless Moomoo invalidates the device whitelist server-side).

## Updating OpenD

When Moomoo releases a new OpenD version:

```bash
# 1. Update the version in .env
nano .env
# Set FUTU_OPEND_VER=10.7.6708 (or whatever the latest is)

# 2. Rebuild and restart
docker compose build
docker compose up -d
```

## Manual Build (without compose)

```bash
docker build \
  -t moomoo-opend-arm64 \
  --build-arg FUTU_OPEND_VER=10.6.6608 \
  -f Dockerfile .

docker run -d \
  --name moomoo-opend \
  --restart unless-stopped \
  --network host \
  --env-file .env \
  -v moomoo_opend_data:/home/moomoo/.com.futunn.FutuOpenD \
  -v ./futu.pem:/.futu/futu.pem:ro \
  moomoo-opend-arm64
```

## Connecting From Hermes

Once OpenD is running, configure your Hermes MCP or Python SDK to connect to:

| Parameter | Value |
|-----------|-------|
| Host | `127.0.0.1` (or the Pi's IP if accessing remotely) |
| Port | `11111` (default, change via `FUTU_OPEND_PORT`) |

Update your Moomoo MCP configuration to point to `localhost:11111` instead of `192.168.1.3:8211`.

## Performance

| Metric | Expectation |
|--------|-------------|
| Startup | ~30-60s (QEMU cache warmup) |
| API latency | +50-150ms vs native x86_64 |
| Market data streaming | Full speed (network-bound) |
| Memory | ~200-300MB additional over base OS |
| CPU | ~5-15% of one core when idle |

The Pi4's Cortex-A72 handles QEMU user-mode emulation well for network I/O-bound applications like OpenD.

## Host System Requirements

| Requirement | Status |
|-------------|--------|
| Docker installed | ✅ |
| 64-bit kernel | ✅ (Raspberry Pi OS 64-bit) |
| binfmt_misc registrations | ❌ **Not needed** |
| qemu-user package | ❌ **Not needed** |
| Kernel modules | ❌ **Not needed** |

## Troubleshooting

**QEMU: Unable to reserve memory**
- Reduce concurrent memory usage, or add `--memory=1g` to Docker run

**OpenD crashes immediately**
- Check logs: `docker compose logs`
- Ensure glibc compatibility — verify `extracted_libc_version`
- Try an older OpenD version (e.g., `10.5.6508`)

**Connection refused from MCP**
- Ensure OpenD is started and healthy: `docker compose ps`
- Check port: `timeout 3 bash -c 'echo > /dev/tcp/127.0.0.1/11111' && echo OK || echo FAIL`
- Verify `network_mode: host` is set in compose.yaml

## Files

| File | Purpose |
|------|---------|
| `Dockerfile` | Multi-stage build (3 stages) |
| `compose.yaml` | Docker Compose configuration |
| `.env.example` | Environment variable template |
| `README.md` | This file |

## License

This Dockerfile and configuration are provided as-is. Moomoo OpenD is proprietary software of Moomoo Technologies Inc. / Futu Holdings Ltd.
