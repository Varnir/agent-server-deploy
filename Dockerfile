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
RUN npm install -g @varnir/agent-server@0.1.0

# A cloud deployment (Cloud Run, Azure Container Apps) has no local process
# to talk stdio to, so it can only serve MCP over HTTP. VARNIR_MCP_HTTP_TOKEN
# (>=32 characters) is mandatory for that transport - see src/config.ts -
# and the deploy templates in deploy/ always collect one.
ENV VARNIR_MCP_STDIO=off
ENV VARNIR_MCP_HTTP=on

# The real "varnir-agent-server" bin name from package.json.
CMD ["varnir-agent-server"]
