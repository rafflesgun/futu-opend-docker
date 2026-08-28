#!/usr/bin/env bash
# ====================================================================
# Build helper for Moomoo OpenD arm64 Docker image
# ====================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Load .env if exists
if [ -f .env ]; then
    set -a
    source .env
    set +a
fi

# Defaults
FUTU_OPEND_VER="${FUTU_OPEND_VER:-10.6.6608}"
IMAGE_NAME="${IMAGE_NAME:-moomoo-opend-arm64}"

echo "============================================"
echo " Building Moomoo OpenD for arm64"
echo " Version:    ${FUTU_OPEND_VER}"
echo " Image:      ${IMAGE_NAME}:${FUTU_OPEND_VER}"
echo " Platform:   linux/arm64 (QEMU inside)"
echo "============================================"

# Build the image
docker buildx build \
    --platform linux/arm64/v8 \
    --load \
    -t "${IMAGE_NAME}:${FUTU_OPEND_VER}" \
    -t "${IMAGE_NAME}:latest" \
    --build-arg "FUTU_OPEND_VER=${FUTU_OPEND_VER}" \
    -f Dockerfile \
    .

echo ""
echo "✅ Build complete!"
echo ""
echo "Run with:"
echo "  docker compose up -d"
echo ""
echo "Or manually:"
echo "  docker run -d \\"
echo "    --name moomoo-opend \\"
echo "    --restart unless-stopped \\"
echo "    --network host \\"
echo "    --env-file .env \\"
echo "    -v moomoo_opend_data:/home/moomoo/.com.futunn.FutuOpenD \\"
echo "    ${IMAGE_NAME}:${FUTU_OPEND_VER}"
