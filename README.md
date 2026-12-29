# Deploy the Varnir agent server to your own cloud

One-click templates for running [`@varnir/agent-server`](https://www.npmjs.com/package/@varnir/agent-server)
in **your** cloud account, so your own AI assistant — Claude, Gemini, ChatGPT —
can trade and move funds on Varnir.

This repository contains no application code. It is a Dockerfile that installs
the published npm package, plus one deployment template per cloud. That is
deliberate: everything here is small enough to read before you run it.

## Why you run it, and not us

The server signs with a Varnir **agent key** that carries an on-ledger spending
policy — a per-transaction ceiling, a rolling-period cap, an asset allowlist,
and a threshold above which a human must co-sign. Those limits are enforced by
the ledger's contracts, not by this server and not by the assistant. A
compromised or simply mistaken assistant cannot sign its way past them.

The key lives in your environment, on infrastructure you control. Varnir never
holds it. That is the whole point, and it is why there is no hosted version:
a server somewhere else that can sign for your funds is exactly the thing this
removes.

The cost is yours too — a service to keep running, a host to keep patched, and
a key whose safety is your account's safety. The policy limits what a stolen
key could do. It does not make the host someone else's problem.

## Before you deploy

Mint a **policy-scoped agent key** in the Varnir scanner's keys card, with the
spending policy you want the assistant bound by. Do not use your identity's
owner key: the server reads its own key off the ledger at boot and starts
**read-only** behind an owner key, a key with no policy, or a `readonly`,
`offledger` or `verifier` key — refusing to sign rather than pretending it can.

You will need the key, your Varnir identity, and a random token of at least 32
characters. A cloud deployment serves MCP over HTTP, and that transport will
not start without a token.

## Your key is never written to a file

Each template below collects the key **inside your cloud provider's own
authenticated interface** — Google's Cloud Shell prompt, Azure's masked portal
field, AWS's `NoEcho` console field. Nothing here downloads a file containing
it, and nothing asks you to put it on a command line.

That is not squeamishness. A downloaded file holding a signing key lands in
`~/Downloads`, gets swept into cloud backup, and a pasted command lands in
shell history — three copies you did not intend and will not remember.

## Build your own image

**Varnir publishes no container image.** This container receives your signing
key, so run only an image you built yourself, or one from someone you trust
with that key. The Azure and AWS templates have no default image and ask for
yours; [DEPLOY.md](./DEPLOY.md#build-your-own-image) has the two commands. AWS
also needs a domain name and a certificate, because it serves HTTPS only.

## Templates

See [DEPLOY.md](./DEPLOY.md) for the button URLs, prerequisites and the exact
steps per provider.

| Cloud | Idle cost | Notes |
|---|---|---|
| **Google Cloud Run** | **Free** | Perpetual free grant, scales to zero. The recommended path. |
| **Azure Container Apps** | **Free** | Perpetual free grant, scales to zero, no separate load-balancer charge. |
| AWS | **~£16/month** | The container path bills an Application Load Balancer continuously, regardless of traffic. |

The AWS figure is not a typo and not traffic-dependent. It is stated here
rather than left for a bill to explain.

## Documentation

- [Connect your AI assistant](https://docs.varnir.site/guides/connect-your-ai/) — the full guide
- [Keys and spend policies](https://docs.varnir.site/sdk/keys) — what bounds the agent
- [Treasury approval](https://docs.varnir.site/sdk/treasury) — the propose/confirm mechanics

## Licence

MIT. See [LICENSE](./LICENSE).
