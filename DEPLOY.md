# Deploying your own agent-server

These four files are meant to be copied into the **public deploy repo** -
the plain, source-free repo that only holds the `Dockerfile` and this
`deploy/` directory (see `../Dockerfile`'s header comment: it installs
`@varnir/agent-server` from npm, not from this monorepo). None of this
requires anyone but you to hold your signing key at any point.

| File | Provider | What it is |
|---|---|---|
| `app.json` | Google Cloud Run | Cloud Run Button config |
| `azuredeploy.json` | Azure Container Apps | ARM deployment template |
| `aws-cloudformation.yaml` | AWS (ECS Fargate + ALB) | CloudFormation template |

All three run the same image, built from `../Dockerfile`, and all three
require **`VARNIR_PRIVATE_KEY`** and **`VARNIR_MCP_HTTP_TOKEN`** (32+
characters - the server refuses to boot without one; see
`../src/config.ts`). Prefer GCP or Azure: both scale to zero and are
genuinely free while idle. AWS's path is continuous ECS + ALB billing
(~£16/month) regardless of traffic - see the cost comment at the top of
`aws-cloudformation.yaml` before choosing it.

## The key never touches a file, on any provider

This is deliberate on all three templates, not incidental:

- **GCP**: you type it into **Cloud Shell's own prompt** when the Cloud Run
  Button walks you through the deploy.
- **Azure**: you type it into the **portal's masked field** - it's a
  `secureString` parameter, so the portal renders it as a password-style
  input rather than plain text.
- **AWS**: you type it into the **console's `NoEcho` field**. AWS
  deliberately refuses to accept `NoEcho` parameters via a CloudFormation
  quick-create URL's query string - there is no link that can pre-fill it -
  so you always end up typing it directly into the console form.

A downloaded file containing a signing key ends up in `~/Downloads`, gets
picked up by cloud backup, and often ends up in shell history the moment
someone `cat`s it to check the value. None of these flows ever write the
key to disk; it goes straight from the input field to the platform's own
environment-variable or secret store, in **your own cloud account**. Varnir
runs none of this infrastructure and never sees the key.

## Google Cloud Run

Prerequisites: a GCP project with billing enabled and the Cloud Run and
Cloud Build APIs enabled (the button prompts you to enable both if needed).

Button URL form (replace `REPO_URL` with the public deploy repo's HTTPS
clone URL; add `&dir=SUBDIR` only if `app.json`/`Dockerfile` live in a
subdirectory of that repo rather than at its root):

```
https://deploy.cloud.run/?git_repo=REPO_URL
```

As markdown:

```markdown
[![Run on Google Cloud](https://deploy.cloud.run/button.svg)](https://deploy.cloud.run/?git_repo=REPO_URL)
```

The button walks you through: sign in, pick a project and region, enable
billing/APIs if needed, then a form for `VARNIR_PRIVATE_KEY`,
`VARNIR_IDENTITY`, `VARNIR_NETWORK`, and `VARNIR_MCP_HTTP_TOKEN` -
all typed into that Cloud Shell-hosted form, not a file. Cloud Run injects
`PORT` and this server now listens on it automatically (falling back to
`VARNIR_MCP_HTTP_PORT` -> `PORT` -> `8787`; see `../src/config.ts`), so no
manual port configuration is needed.

## Azure Container Apps

Prerequisites: an Azure subscription. Push the image built from
`../Dockerfile` to a registry Azure can pull from (Azure Container Registry,
Docker Hub, or GHCR) and set `containerImage` to that pinned tag - either
before deploying, or by editing the parameter in the portal.

Deploy button URL form (replace `REPO_RAW_URL` with the raw HTTPS URL to
`azuredeploy.json` in the public deploy repo, e.g.
`https://raw.githubusercontent.com/<org>/<repo>/main/azuredeploy.json`):

```
https://portal.azure.com/#create/Microsoft.Template/uri/REPO_RAW_URL
```

As markdown:

```markdown
[![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/REPO_RAW_URL)
```

The portal renders `varnirPrivateKey` and `varnirMcpHttpToken` as masked
password fields (they're `secureString` parameters) - type them there. The
Container App is Consumption plan, scale-to-zero (`minReplicas: 0`),
external ingress, and Azure Container Apps injects `PORT` the same way
Cloud Run does, so this server's `PORT` fallback covers this platform too.

## AWS (ECS Fargate + Application Load Balancer)

**Read the cost comment at the top of `aws-cloudformation.yaml` first** -
this is the one provider here that bills continuously even when idle.

Prerequisites: a VPC with at least two subnets in different Availability
Zones that route to an internet gateway (the default VPC in most accounts
qualifies), and the image built from `../Dockerfile` pushed to a registry
ECS can pull from (Amazon ECR, Docker Hub, or GHCR) with `ContainerImage`
set to that pinned tag.

Console: CloudFormation -> Create stack -> "Upload a template file" (or
"Template is ready" with an Amazon S3 URL to the raw file in your public
deploy repo) -> upload/point at `aws-cloudformation.yaml` -> fill in the
parameters. `VarnirPrivateKey` and `VarnirMcpHttpToken` are `NoEcho`
parameters: **AWS will not let a quick-create link pre-fill these**, so
there is no one-click URL for AWS the way there is for GCP and Azure - you
always land on the console's own form and type them into those two masked
fields yourself. Both values are then stored in AWS Secrets Manager in your
own account and handed to the container only via `Secrets` (`ValueFrom`),
never as a plain `Environment` value on the task definition.

ECS/Fargate has no `PORT`-injection convention, so the template sets
`VARNIR_MCP_HTTP_PORT=8787` explicitly and points the ALB's target group at
that same port.
