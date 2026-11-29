# syntax=docker/dockerfile:1
#
# InfraHive: the official LibreChat image with our branding laid on top.
#
# This is a thin "overlay" image, not a fork. We don't rebuild LibreChat from
# source; we start FROM the exact image the LibreChat project published and
# change only a handful of files:
#
#   assets/*.png, assets/logo.svg   our logo and icons, replacing LibreChat's
#                                   files of the same names
#   assets/fonts/sora-*.woff2       the Sora heading font (SIL OFL licence,
#                                   Sora-OFL.txt), served from our own site
#   assets/infrahive.css            a small stylesheet for what the theme
#                                   can't do (login page layout, honeycomb)
#   patch-dist.cjs                  renames the browser tab title and the
#                                   "install as app" name, links the
#                                   stylesheet, and makes browsers that cached
#                                   the old icons fetch the new ones
#
# Everything that LibreChat lets you change by configuration (app title, footer,
# welcome text, the colour/font/radius theme) is NOT here; it lives in gitops/apps/librechat
# (values.yaml and files/librechat.yaml), so it can change without a rebuild.
#
# Licence: LibreChat is MIT licensed. The base image keeps its LICENSE file at
# /app/LICENSE untouched, and the footer credits LibreChat.
#
# Built by .github/workflows/image.yml (in GitHub Actions; no Docker needed on
# your laptop) and pushed to Amazon ECR.

# The base image, pinned twice: by its tag (readable) and by its digest (the
# sha256 of the exact image, so nobody can swap what "v0.8.9" points to).
# To upgrade LibreChat, change both. Get the new digest with:
#   docker buildx imagetools inspect ghcr.io/librechat-ai/librechat:<tag>
# or read "Digest" on https://github.com/danny-avila/LibreChat/pkgs/container/librechat
ARG LIBRECHAT_IMAGE=ghcr.io/librechat-ai/librechat:v0.8.9@sha256:4a3967a47031c1fdba8302a6a341be7671101e40b617f7934ba25aac69fcea2b
FROM ${LIBRECHAT_IMAGE}

# The base image already runs as the unprivileged "node" user in /app; we keep
# both. /app/client/dist is the built web app the server sends to browsers.
COPY --chown=node:node assets/ /app/client/dist/assets/

# Run the patch script without copying it into the image (a bind mount exists
# only while this RUN step runs).
RUN --mount=type=bind,source=patch-dist.cjs,target=/tmp/patch-dist.cjs \
    node /tmp/patch-dist.cjs /app/client/dist

# Labels anyone can read with "docker inspect" or in the ECR console.
LABEL org.opencontainers.image.title="InfraHive" \
      org.opencontainers.image.description="LibreChat with InfraHive branding" \
      org.opencontainers.image.source="https://github.com/itskalpitgudigar/librechat-eks-platform" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.base.name="ghcr.io/librechat-ai/librechat:v0.8.9"
