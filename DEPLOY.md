# Deploying your own agent-server

Nothing here requires anyone but you to hold your signing key at any point.

| File | Provider | What it is |
|---|---|---|
| `app.json` | Google Cloud Run | Cloud Run Button config |
| `azuredeploy.json` | Azure Container Apps | ARM deployment template |
| `aws-cloudformation.yaml` | AWS (ECS Fargate + ALB) | CloudFormation template |

All three run an image built from `Dockerfile`, and all three
require **`VARNIR_PRIVATE_KEY`** and **`VARNIR_MCP_HTTP_TOKEN`** (32+
characters - the server refuses to boot without one). Prefer GCP or Azure: both scale to zero and are
genuinely free while idle. AWS's path is continuous ECS + ALB billing
(~£16/month) regardless of traffic - see the cost comment at the top of
`aws-cloudformation.yaml` before choosing it.

All three also set **`VARNIR_MCP_HTTP_HOST=0.0.0.0`** and
**`VARNIR_MCP_HTTP_ALLOW_REMOTE=i-understand`**. Each platform's ingress
(Cloud Run, Container Apps, the ALB) talks to the container's external
interface, not its loopback, so the process has to bind `0.0.0.0` *inside
the container* to accept that traffic at all - the default `127.0.0.1`
would make the deploy unreachable. `VARNIR_MCP_HTTP_HOST` being non-loopback
is exactly what `VARNIR_MCP_HTTP_ALLOW_REMOTE=i-understand` unlocks; the endpoint stays authenticated regardless, via the
mandatory bearer token above.

## HTTPS only

Every MCP request carries the bearer token, so all three templates serve
the endpoint over HTTPS only:

- **GCP**: Cloud Run serves `https://` URLs only.
- **Azure**: the Container App's ingress has `allowInsecure: false`, so
  plain HTTP is redirected, not forwarded.
- **AWS**: the load balancer forwards only from an HTTPS listener on 443,
  with the ACM certificate you pass as `AcmCertificateArn`. Port 80 is
  closed in its security group, and its listener only redirects.

Always give your MCP client the `https://` URL. A client set up with an
`http://` URL sends the token before any redirect can happen.
The Dockerfile pins `@varnir/agent-server@0.8.0` - the latest version
actually published to npm (published 2026-12-04). 

## Build your own image

**Varnir publishes no container image.** An image on Docker Hub or anywhere
else that carries the Varnir name is not ours; do not run it. The container
receives your signing key, so run only an image you built, or one from
someone you trust with that key.

The Cloud Run Button builds the image from the Dockerfile in your own
project. The Azure and AWS templates have no default image: a deployment that
does not name one is refused before anything is created. Build and push it to
your own registry, from the folder that holds the `Dockerfile`:

```bash
docker build --platform linux/amd64 -t YOUR_REGISTRY/varnir-agent-server:0.8.0 .
docker push YOUR_REGISTRY/varnir-agent-server:0.8.0
```

`docker push` ends with `digest: sha256:...`. Pass the image with that digest,
not the tag, because a tag can be moved to another image later:
`YOUR_REGISTRY/varnir-agent-server@sha256:...`. The AWS template accepts only
this form; the Azure template format cannot check it, so check it yourself.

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
`VARNIR_MCP_HTTP_PORT` -> `PORT` -> `8787`), so no
manual port configuration is needed.

### Keep the key in Secret Manager (recommended)

The Cloud Run Button has no way to reference Secret Manager: every value in
`app.json` becomes a plain environment variable on the service. Anyone who
can read the service's configuration in your project
(`run.services.get`, which the basic Viewer role includes) can then read the
signing key. Azure and AWS do not have this problem: their templates store
the key as a secret.

To keep the key out of the service configuration on Cloud Run, deploy with
`gcloud` from Cloud Shell instead of the button, and pass the key and the
token as Secret Manager references:

```bash
# Each `read -rs` prompts without echoing, so the value never reaches
# shell history or a file.
read -rs -p 'Agent key: ' KEY; echo
printf %s "$KEY" | gcloud secrets create varnir-key --data-file=-
read -rs -p 'MCP bearer token (32+ characters): ' TOKEN; echo
printf %s "$TOKEN" | gcloud secrets create varnir-mcp-token --data-file=-
unset KEY TOKEN

# Let the service's runtime account read the two secrets. Without
# --service-account, Cloud Run uses the Compute Engine default account.
SA="$(gcloud projects describe "$(gcloud config get-value project)" --format='value(projectNumber)')-compute@developer.gserviceaccount.com"
for s in varnir-key varnir-mcp-token; do
  gcloud secrets add-iam-policy-binding "$s" \
    --member="serviceAccount:$SA" --role=roles/secretmanager.secretAccessor
done

gcloud run deploy varnir-agent-server \
  --image IMAGE_URL --region REGION --allow-unauthenticated \
  --memory 256Mi --cpu 1 \
  --set-secrets VARNIR_PRIVATE_KEY=varnir-key:latest,VARNIR_MCP_HTTP_TOKEN=varnir-mcp-token:latest \
  --set-env-vars VARNIR_IDENTITY=YOUR_IDENTITY,VARNIR_NETWORK=testnet,VARNIR_MCP_HTTP_HOST=0.0.0.0,VARNIR_MCP_HTTP_ALLOW_REMOTE=i-understand
```

Replace `IMAGE_URL` with your own image by digest (see "Build your own image"
above), and `REGION` and `YOUR_IDENTITY` with your own values. The image
already sets `VARNIR_MCP_STDIO=off` and `VARNIR_MCP_HTTP=on`.

If you already deployed with the button, move the key the same way: create
the secrets and grant access as above, then update the service in two
steps, because gcloud may refuse to change a variable from a plain value to
a secret in one call:

```bash
gcloud run services update varnir-agent-server --region REGION \
  --remove-env-vars VARNIR_PRIVATE_KEY,VARNIR_MCP_HTTP_TOKEN
gcloud run services update varnir-agent-server --region REGION \
  --set-secrets VARNIR_PRIVATE_KEY=varnir-key:latest,VARNIR_MCP_HTTP_TOKEN=varnir-mcp-token:latest
```

The first step's revision has no key, so the server refuses to start and
gcloud reports a failure; Cloud Run keeps serving the previous revision
until the second step succeeds. We have not run this sequence ourselves, so
check the service afterwards. Then delete the older revisions (`gcloud run
revisions delete`), which still hold the plain values. Treat a key that sat in a plain variable as exposed
to everyone with Viewer access, and replace it with a new key if that is
more people than you intended.

## Azure Container Apps

Prerequisites: an Azure subscription, and your own image (see "Build your
own image" above) in a registry Azure can pull from without credentials, since
the template sets none (for example a public GHCR package; the image holds no
secret). Enter it by digest as `containerImage`. The field starts empty and is
required.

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
qualifies), your own image (see "Build your own image" above) in a registry
ECS can pull from (Amazon ECR is the simplest), entered by digest as
`ContainerImage`, which is required and starts empty, and a domain name with an AWS Certificate Manager
certificate for it in the same region (pass its ARN as
`AcmCertificateArn`). After the stack is up, point that domain at the
`LoadBalancerDnsName` output with a CNAME or alias record and use
`https://<your domain>/mcp`.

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
