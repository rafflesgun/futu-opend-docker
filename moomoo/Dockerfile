# ====================================================================
# Moomoo OpenD for arm64 (Raspberry Pi / Apple Silicon)
#
# Runs the x86_64 Moomoo OpenD binary on arm64 using QEMU user-mode
# emulation — ALL emulation lives INSIDE the container, the host
# kernel stays 100% clean (no binfmt_misc registrations needed).
#
# Build:  docker build -t moomoo-opend-arm64 .
# Run:    docker compose up -d
# ====================================================================

# ------------------------------------------------------------------
# Stage 1: x86_64 library sysroot
# Extract system libraries from the SAME Ubuntu version OpenD was
# compiled against (18.04 = glibc 2.27) so library versions match.
# ------------------------------------------------------------------
FROM --platform=linux/amd64 ubuntu:18.04 AS x86-sysroot

RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && \
    rm -rf /var/lib/apt/lists/* && \
    mkdir -p /sysroot /sysroot/usr/lib /sysroot/etc/ssl && \
    cp -rL /lib /sysroot/ && \
    cp -rL /lib64 /sysroot/ && \
    cp -rL /usr/lib/* /sysroot/usr/lib/ && \
    cp -a /etc/ssl/* /sysroot/etc/ssl/

# ------------------------------------------------------------------
# Stage 2: Download official Moomoo OpenD tarball
# ------------------------------------------------------------------
FROM --platform=linux/amd64 ubuntu:22.04 AS downloader

ARG FUTU_OPEND_VER=10.6.6608
ARG DOWNLOAD_URL=https://softwaredownload.futustatic.com/moomoo_OpenD_${FUTU_OPEND_VER}_Ubuntu18.04.tar.gz

RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && \
    rm -rf /var/lib/apt/lists/* && \
    echo "Downloading OpenD ${FUTU_OPEND_VER}..." && \
    curl -k -fSL -o /tmp/opend.tar.gz "$DOWNLOAD_URL" && \
    echo "Extracting..." && \
    mkdir -p /tmp/opend /tmp/opend-extracted && \
    tar -xzf /tmp/opend.tar.gz -C /tmp/opend-extracted && \
    echo "=== Extracted tarball structure ===" && \
    find /tmp/opend-extracted -type f -o -type l | sort && \
    echo "=== Copying files to /tmp/opend/ ===" && \
    find /tmp/opend-extracted -type f -exec cp -v {} /tmp/opend/ \; && \
    ls -la /tmp/opend/ && \
    [ "$(ls -A /tmp/opend/)" ] || { echo "FATAL: /tmp/opend/ is empty!"; exit 1; } && \
    rm -rf /tmp/opend.tar.gz /tmp/opend-extracted && \
    echo "Download complete."

# ------------------------------------------------------------------
# Stage 3: Final arm64 image
# ------------------------------------------------------------------
FROM --platform=linux/arm64 ubuntu:22.04

ARG FUTU_OPEND_VER=10.6.6608

LABEL maintainer="Raffles Gun" \
      description="Moomoo OpenD for arm64 via QEMU user-mode emulation" \
      version="${FUTU_OPEND_VER}"

# --- Install QEMU user-mode static binary ---
# qemu-x86_64-static is a FULLY STATIC binary — it runs on any arm64
# Linux without needing any shared libraries. No host kernel changes.
RUN apt-get update && apt-get install -y --no-install-recommends \
    qemu-user-static \
    ca-certificates \
    tzdata \
    && rm -rf /var/lib/apt/lists/*

# --- Verify QEMU is usable ---
RUN /usr/bin/qemu-x86_64-static --version

# --- Copy x86_64 library sysroot ---
COPY --from=x86-sysroot /sysroot /opt/x86_64-sysroot

# --- Copy Moomoo OpenD binary + bundled .so files ---
# The bundled libs (libf3c*.so) are also x86_64 — they live alongside
# FutuOpenD and are loaded via relative paths at runtime. QEMU handles
# the instruction translation transparently.
COPY --from=downloader /tmp/opend/ /opt/moomoo-opend/

RUN chmod +x /opt/moomoo-opend/* && \
    ls -la /opt/moomoo-opend/

# --- Create runtime user ---
RUN groupadd -r moomoo && \
    useradd -r -g moomoo -m -d /home/moomoo moomoo && \
    mkdir -p /.futu /home/moomoo/.com.moomoo.OpenD && \
    chown -R moomoo:moomoo /.futu /home/moomoo /opt/moomoo-opend

# --- Config generator (runs at container start) ---
# Generates FutuOpenD.xml from environment variables so credentials
# stay out of the image layer.
COPY <<'CONFGEN' /usr/local/bin/generate-config.sh
#!/bin/bash
set -e

CONF_PATH="${FUTU_OPEND_CONF:-/opt/moomoo-opend/OpenD.xml}"

if [ ! -f "$CONF_PATH" ] || [ "${FUTU_OPEND_FORCE_CONF:-0}" = "1" ]; then
    # Validate required env vars
    if [ -z "$FUTU_ACCOUNT_ID" ]; then
        echo "FATAL: FUTU_ACCOUNT_ID is required" >&2
        exit 1
    fi
    if [ -z "$FUTU_ACCOUNT_PWD_MD5" ] && [ -z "$FUTU_ACCOUNT_PWD" ]; then
        echo "FATAL: FUTU_ACCOUNT_PWD_MD5 (or deprecated FUTU_ACCOUNT_PWD) is required" >&2
        exit 1
    fi

    # Use MD5 if available, else hash plaintext at runtime
    PWD_VAL="${FUTU_ACCOUNT_PWD_MD5}"
    if [ -z "$PWD_VAL" ] && [ -n "$FUTU_ACCOUNT_PWD" ]; then
        echo "WARNING: Using plaintext password — set FUTU_ACCOUNT_PWD_MD5 for security" >&2
        PWD_VAL="$FUTU_ACCOUNT_PWD"
        PWD_FIELD="login_pwd"
    else
        PWD_FIELD="login_pwd_md5"
    fi

    cat > "$CONF_PATH" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<moomoo_opend>
    <ip>${FUTU_OPEND_IP:-0.0.0.0}</ip>
    <api_port>${FUTU_OPEND_PORT:-11111}</api_port>
    <telnet_ip>${FUTU_OPEND_TELNET_IP:-0.0.0.0}</telnet_ip>
    <telnet_port>${FUTU_OPEND_TELNET_PORT:-22222}</telnet_port>
    <login_account>${FUTU_ACCOUNT_ID}</login_account>
    <${PWD_FIELD}>${PWD_VAL}</${PWD_FIELD}>
    <rsa_private_key>${FUTU_OPEND_RSA_FILE_PATH:-/.futu/futu.pem}</rsa_private_key>
    <lang>${FUTU_OPEND_LANG:-en}</lang>
    <log_level>${FUTU_OPEND_LOG_LEVEL:-info}</log_level>
    <push_proto_type>${FUTU_OPEND_PROTO:-0}</push_proto_type>
    <auto_hold_quote_right>${FUTU_OPEND_AUTO_HOLD_QUOTE:-1}</auto_hold_quote_right>
    <pdt_protection>${FUTU_PDT_PROTECTION:-0}</pdt_protection>
    <dtcall_confirmation>${FUTU_DTCALL_CONFIRM:-0}</dtcall_confirmation>
</moomoo_opend>
XML
    echo "Config generated: $CONF_PATH"
fi
CONFGEN

# --- Entrypoint ---
# Runs FutuOpenD under QEMU with the x86_64 library sysroot.
# -L /opt/x86_64-sysroot  → redirects the x86_64 dynamic linker to
#   the extracted libraries (glibc, libstdc++, libssl, etc.)
# Bundled libs (libf3c*.so) are in the same directory and resolved
# via RPATH / relative paths — they work transparently.
COPY <<'ENTRYPOINT' /usr/local/bin/entrypoint.sh
#!/bin/bash
set -e

# Generate configuration from env vars
/usr/local/bin/generate-config.sh

CONF_PATH="${FUTU_OPEND_CONF:-/opt/moomoo-opend/OpenD.xml}"
OPEND_BIN=$(find /opt/moomoo-opend -maxdepth 1 -type f -executable \
    ! -name "*.so" ! -name "*.txt" ! -name "*.xml" \
    ! -name "*.ini" ! -name "*.dat" ! -name "*.AppImage" \
    -printf "%s %p\n" | sort -rn | head -1 | awk '{print $2}')
if [ -z "$OPEND_BIN" ]; then
    echo "FATAL: No executable binary found in /opt/moomoo-opend/" >&2
    ls -la /opt/moomoo-opend/
    exit 1
fi

echo "Starting Moomoo OpenD ${FUTU_OPEND_VER:-unknown} under QEMU..."
echo "  Binary: $OPEND_BIN"
echo "  Config: $CONF_PATH"
echo "  API:    ${FUTU_OPEND_IP:-0.0.0.0}:${FUTU_OPEND_PORT:-11111}"
echo "  Telnet: ${FUTU_OPEND_TELNET_IP:-0.0.0.0}:${FUTU_OPEND_TELNET_PORT:-22222}"

exec nice -n 19 /usr/bin/qemu-x86_64-static \
    -R 256M \
    -L /opt/x86_64-sysroot \
    "$OPEND_BIN" \
    -conf "$CONF_PATH" 2>/dev/null
ENTRYPOINT

RUN chmod +x /usr/local/bin/generate-config.sh /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
USER moomoo

# Health check
HEALTHCHECK --interval=30s --timeout=30s --start-period=180s --retries=3 \
    CMD pgrep -f "/opt/moomoo-opend/" || exit 1
