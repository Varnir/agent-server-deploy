# Deliberately minimal and auditable: this file is public, and a reader
# should be able to see at a glance that it does nothing beyond installing
# the published package and running its bin. It installs
# @varnir/agent-server FROM NPM, not from this monorepo's source - the
# public deploy repo that ships this Dockerfile does not contain that
# source at all.
#
# Node 24, matching this repo's own Node version (see the root .nvmrc).
FROM node:24-slim

# Pinned, not "latest", and bumped deliberately when a new version ships -
# floating here would let an unreviewed release start signing transactions
# for every user who deploys from this template on its next build.
# 0.8.0 is the latest version published to npm (2026-12-04). If the
# source's package.json moves ahead, don't bump the pin until that version is
# actually published.
RUN npm install -g @varnir/agent-server@0.8.0

# A cloud deployment (Cloud Run, Azure Container Apps) has no local process
# to talk stdio to, so it can only serve MCP over HTTP. VARNIR_MCP_HTTP_TOKEN
# (>=32 characters) is mandatory for that transport - see src/config.ts -
# and the deploy templates in deploy/ always collect one.
#
# The container's own loopback (127.0.0.1) is not reachable from outside the
# container on any of these platforms - the platform's ingress/ALB talks to
# the container's external interface, not its loopback - so the process
# must bind 0.0.0.0 *inside the container* to accept that traffic at all.
# That is a purely intra-container bind; it does not by itself expose
# anything beyond what the platform's own ingress config (Cloud Run,
# Container Apps, or the ALB + security group in the AWS template) already
# lets through, and every deploy template in deploy/ still requires
# VARNIR_MCP_HTTP_TOKEN so the endpoint stays authenticated. VARNIR_MCP_HTTP_HOST=0.0.0.0
# is non-loopback, so config.ts additionally requires
# VARNIR_MCP_HTTP_ALLOW_REMOTE=i-understand, which the templates also set.
ENV VARNIR_MCP_STDIO=off
ENV VARNIR_MCP_HTTP=on
ENV VARNIR_MCP_HTTP_HOST=0.0.0.0
ENV VARNIR_MCP_HTTP_ALLOW_REMOTE=i-understand

# Run as the image's unprivileged `node` user, not root. The package was
# installed above as root into the global node_modules, which stays readable
# by every user; the server writes nothing to disk and listens on a port
# above 1024, so it needs no other permission.
USER node

# The real "varnir-agent-server" bin name from package.json.
CMD ["varnir-agent-server"]
