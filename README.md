# Cheap AWS Infra Bootstrap

A Terraform template for a **cheap, pay-per-use, scalable** web stack on AWS. You deploy the infrastructure once, then ship application code separately:

- **Frontend (SPA)** → upload built files to a private **S3** bucket.
- **Backend** → deploy your own **Lambda** functions and attach them to the **API Gateway (HTTP API)** this template creates.
- **CloudFront** is the single front door on one domain: `/*` is the SPA, `/api/*` is the backend.
- Also included: **ACM** certificate, **Secrets Manager** + **Parameter Store**, **budget alerts**, and **CloudWatch alarms** that tell you when this architecture is outgrown.

```text
                         ┌──────────────────────── CloudFront ────────────────────────┐
 Browser ── https ─────► │  /*      → S3 bucket (private, Origin Access Control)       │
 app.example.com         │  /api/*  → API Gateway HTTP API → your Lambda functions     │
                         └─────────────────────────────────────────────────────────────┘
                                  ACM cert (us-east-1)    Secrets Manager / SSM    Budgets + CloudWatch alarms
```

Terraform owns the **infrastructure only**. It never owns your frontend files, Lambda code, API routes, or real secret values.

## Contents

1. [Prerequisites](#1-prerequisites)
2. [Quick start](#2-quick-start)
3. [Variables and outputs](#3-variables-and-outputs)
4. [Custom domain and DNS](#4-custom-domain-and-dns)
5. [Deploying the frontend](#5-deploying-the-frontend)
6. [Customizing SPA routing](#6-customizing-spa-routing)
7. [Backend guide: API Gateway + Lambda](#7-backend-guide-api-gateway--lambda)
8. [Secrets and parameters](#8-secrets-and-parameters)
9. [Operations](#9-operations)
10. [One AWS account or many](#10-one-aws-account-or-many)
11. [Budget and CloudWatch alerts](#11-budget-and-cloudwatch-alerts)
12. [Troubleshooting](#12-troubleshooting)
13. [Cost notes](#13-cost-notes)

## 1. Prerequisites

- Terraform **>= 1.10** (uses native S3 state locking, no DynamoDB table needed)
- AWS CLI v2, with credentials for the target account (`aws sts get-caller-identity` works)
- For the secrets script: `jq` (bash version) or Windows PowerShell 5.1+ / PowerShell 7 (PowerShell version)
- Permissions to create S3, CloudFront, ACM, API Gateway, SNS, CloudWatch, Budgets, Secrets Manager and SSM resources. An administrator role is simplest for the first deployment.

## 2. Quick start

### Step 1: Create the state bucket (once per AWS account)

Terraform needs somewhere to store its state. `bootstrap/` creates just that bucket, using local state:

```bash
cd bootstrap
cp sample.tfvars terraform.tfvars      # set project_name (and region if you want)
terraform init
terraform apply
terraform output                       # note state_bucket_name and state_bucket_region
cd ..
```

The bucket is versioned, encrypted, private, and protected by `prevent_destroy`. `bootstrap/` keeps its own **local** state file (git-ignored). Keep it somewhere safe: you need it to ever destroy or change the bucket. The environments themselves only need the bucket *name*.

> Running `bootstrap/` for a second AWS account? Use a separate state file per account, or Terraform will try to replace the first account's bucket:
> `terraform apply -state=terraform-<account-or-profile>.tfstate` (use the same `-state` flag on later `plan`/`destroy`). See [section 10](#10-one-aws-account-or-many).

> `bootstrap.tf` lives in its own `bootstrap/` folder because Terraform merges every `.tf` file in a directory. A separate folder is the only way to run it on its own.

### Step 2: Deploy an environment

Each environment (dev, staging, uat, test, prod, ...) has its own two small files and its own state key:

```bash
cp backend.sample.hcl dev.backend.hcl   # bucket + region from step 1; key = "dev/terraform.tfstate"
cp sample.tfvars dev.tfvars             # edit: project_name, environment, strip_api_prefix, budget, emails

terraform init -backend-config=dev.backend.hcl
terraform apply -var-file=dev.tfvars
```

When it finishes, the site and API already work at the CloudFront URL:

```bash
terraform output cloudfront_domain_name     # https://<this>
```

To switch to another environment in the same checkout:

```bash
terraform init -reconfigure -backend-config=staging.backend.hcl
terraform apply -var-file=staging.tfvars
```

> Always check which backend is initialized before applying. Using `dev.tfvars` against the `prod` state key is the most common mistake (see [section 10](#10-one-aws-account-or-many)).

### Step 3: Ship your code

- Frontend: [section 5](#5-deploying-the-frontend)
- Backend: [section 7](#7-backend-guide-api-gateway--lambda)
- Domain: [section 4](#4-custom-domain-and-dns)

## 3. Variables and outputs

### Required (no defaults, on purpose)

| Variable | Meaning |
|---|---|
| `project_name` | Short name used in resource names and secret/parameter paths. |
| `environment` | `dev`, `staging`, `uat`, `test`, `prod`, ... |
| `strip_api_prefix` | `true`: CloudFront removes `/api` before API Gateway, so routes are written `/users`. `false`: API Gateway receives `/api/users`, so routes are written `/api/users`. Choose based on how your APIs are written. |
| `monthly_budget_usd` | Monthly budget in USD (must be > 0). |
| `alert_emails` | Emails for budget and CloudWatch alerts (at least one). |

### Optional

| Variable | Default | Meaning |
|---|---|---|
| `aws_region` | `us-east-1` | Main region (S3, API Gateway, alarms). |
| `tags` | `{}` | Extra tags on everything. |
| `domain_name` | `""` | Custom domain. Empty = CloudFront URL only. |
| `attach_custom_domain` | `false` | Phase 2 switch for the custom domain (needs `domain_name`). |
| `spa_fallback` | `true` | Serve `/index.html` for client-side routes (extension-less paths) with a CloudFront Function on the SPA behavior. |
| `price_class` | `PriceClass_100` | Cheapest CloudFront price class. |
| `enable_cloudfront_additional_metrics` | `false` | Paid CloudFront metrics; enables the origin latency alarm. |
| `api_throttling_rate_limit` | `50` | API requests/second cap (cost guard). |
| `api_throttling_burst_limit` | `100` | API burst cap (cost guard). |
| `secret_names` | `["app"]` | Secrets Manager placeholders to create. |
| `parameters` | `{}` | Non-secret Parameter Store values (`name = value`). Stored in Terraform state, so never secrets. |
| `budget_tag_filters` | `{}` | Scope the budget by tag (shared accounts). Empty = whole account. |
| `enable_account_level_alarms` | `true` | Lambda account-wide alarms. In a shared account, enable in one environment only. |
| `lambda_concurrency_limit` | `1000` | Your account's Lambda concurrency limit. |
| `lambda_concurrency_threshold_pct` | `80` | Alarm at this percent of the limit. |
| `integration_latency_p95_ms` | `10000` | Backend p95 latency alarm threshold. |
| `latency_p99_ms` | `25000` | End-to-end p99 latency alarm threshold. |
| `api_5xx_threshold` | `5` | 5xx responses per 5 minutes. |
| `sustained_requests_per_hour` | `36000` | Hourly requests that, held for 24 hours, signal always-on traffic. |
| `cloudfront_5xx_rate_pct` | `5` | CloudFront 5xx error rate alarm (%). |
| `cloudfront_4xx_rate_pct` | `30` | CloudFront 4xx error rate alarm (%). |
| `origin_latency_p95_ms` | `5000` | CloudFront origin latency alarm (needs additional metrics). |

### Outputs

| Output | Use |
|---|---|
| `cloudfront_domain_name` | Site and API URL immediately after apply; also the DNS target. |
| `dns_cname_target` | What your domain's DNS record points to (same value as above). |
| `acm_validation_records` | DNS records to validate the certificate (`name`, `type`, `value`). |
| `frontend_bucket` | Where to upload the built SPA. |
| `distribution_id` | For CloudFront cache invalidations. |
| `api_id` | The HTTP API your Lambda routes attach to. |
| `api_endpoint` | Direct API Gateway URL (debugging; bypasses CloudFront). |
| `secret_ids` | Secret names for the upsert script. |
| `parameter_names` | Parameter Store names created. |
| `sns_topic_arns` | Alert topics (`main` and `us_east_1`). |

## 4. Custom domain and DNS

This template does **not** touch DNS, so it works with Route53, GoDaddy, Cloudflare, or anything else. The custom domain is attached in two phases. CloudFront cannot use an ACM certificate that is not yet issued, so the site runs on its `*.cloudfront.net` URL first.

### Phase 1: request the certificate

In `<env>.tfvars`:

```hcl
domain_name          = "app.example.com"
attach_custom_domain = false
```

```bash
terraform apply -var-file=dev.tfvars
terraform output -json acm_validation_records
```

This prints one or more records like:

```json
[{ "name": "_abc123.app.example.com.", "type": "CNAME", "value": "_def456.acm-validations.aws." }]
```

Create that record at your DNS provider:

| Provider | How |
|---|---|
| **Route53** | Hosted zone → Create record → type `CNAME`, name from `name`, value from `value`. |
| **GoDaddy** | DNS → Add → `CNAME`. **Name** is the `name` *without* your zone suffix (e.g. `_abc123.app` for `_abc123.app.example.com.`). **Value** is `value` (drop the trailing dot if the form rejects it). |
| **Cloudflare** | DNS → Add record → `CNAME`. Set proxy status to **DNS only** (grey cloud). Name as for GoDaddy. |

Wait until ACM shows **Issued** (usually a few minutes after the record propagates):

```bash
aws acm list-certificates --region us-east-1 \
  --query "CertificateSummaryList[?DomainName=='app.example.com'].[CertificateArn,Status]" --output table
```

### Phase 2: attach the domain

```hcl
attach_custom_domain = true
```

```bash
terraform apply -var-file=dev.tfvars
```

This waits up to about 5 minutes for the certificate. If it is still pending, the apply **fails with a clear error**: wait for "Issued" and run it again. The CloudFront update then takes a few more minutes.

Finally, point the domain at CloudFront:

```bash
terraform output -raw dns_cname_target     # e.g. d111111abcdef8.cloudfront.net
```

| Provider | Subdomain (`app.example.com`) | Apex (`example.com`) |
|---|---|---|
| **Route53** | `CNAME` → target, or `A`/`AAAA` **Alias** → the distribution | `A`/`AAAA` **Alias** → the distribution |
| **GoDaddy** | `CNAME` `app` → target | Apex `CNAME` is not supported. Use a subdomain (like `www`) and forward the apex, or move DNS to Route53/Cloudflare. |
| **Cloudflare** | `CNAME` `app` → target (DNS only is simplest) | `CNAME` on the apex works (CNAME flattening) |

> Using the same hostname on another CloudFront distribution fails with `CNAMEAlreadyExists`. Remove the alias from the other distribution first.

## 5. Deploying the frontend

Terraform creates an empty private bucket. You upload the built files; CloudFront serves them. Every example follows the same pattern:

```bash
BUCKET=$(terraform output -raw frontend_bucket)
DIST=$(terraform output -raw distribution_id)
```

### React + Vite (also Vue + Vite)

```bash
npm run build                                  # outputs dist/
OUT=dist

# 1) hashed assets first (additive: old files stay, so open browser tabs keep working)
aws s3 sync "$OUT" "s3://$BUCKET" --exclude "*" --include "assets/*" \
  --cache-control "public,max-age=31536000,immutable"

# 2) everything else (index.html, favicon, robots.txt, ...): always revalidate
aws s3 sync "$OUT" "s3://$BUCKET" --exclude "assets/*" --cache-control "no-cache"

# 3) clear CloudFront's copy of index.html
aws cloudfront create-invalidation --distribution-id "$DIST" --paths "/index.html"

# 4) a day or two later (optional): remove files the new build no longer has
aws s3 sync "$OUT" "s3://$BUCKET" --delete
```

Order matters. The new `index.html` points at new hashed files, so those are uploaded **before** it, and old files are deleted only after browsers have stopped using them. Running `--delete` in the same step would remove files that still-open tabs lazy-load, which shows up as `Unexpected token <` errors. Files that are not content-hashed (`favicon.ico`, `robots.txt`, `manifest.json`) get `no-cache` rather than the one-year cache.

Call your backend with a **relative** URL so there is no CORS to configure:

```ts
const res = await fetch("/api/users");
```

For local development, proxy `/api` to your local backend in `vite.config.ts`:

```ts
export default defineConfig({
  server: { proxy: { "/api": "http://localhost:3000" } },
});
```

### Other frameworks (same four steps, different folders)

Set `OUT` to the output folder and replace `assets/*` with the framework's content-hashed folder:

| Framework | Build | Output folder (`OUT`) | Hashed files (long cache) |
|---|---|---|---|
| React / Vue + Vite | `npm run build` | `dist/` | `assets/*` |
| Create React App | `npm run build` | `build/` | `static/*` |
| Vue CLI | `npm run build` | `dist/` | `js/*` and `css/*` |
| Angular | `ng build` | `dist/<project>/browser/` | hashed names in the root: use `--include "*.js" --include "*.css"` in step 1 and `--exclude "*.js" --exclude "*.css"` in step 2 |
| Next.js static export (`output: "export"`) | `next build` | `out/` | `_next/static/*` |
| SvelteKit (`adapter-static`, SPA mode) | `npm run build` | `build/` | `_app/immutable/*` |

> Multi-page static exports (for example Next.js `out/about/index.html`) need the SPA function changed so `/about` maps to `/about/index.html`; see [section 6](#6-customizing-spa-routing).

### In CI

Run the same commands with credentials that allow only `s3:PutObject`, `s3:DeleteObject`, `s3:ListBucket` on the bucket and `cloudfront:CreateInvalidation` on the distribution.

## 6. Customizing SPA routing

A single-page app handles URLs like `/dashboard/settings` in the browser, but S3 has no such file. A small **CloudFront Function** on the SPA behavior ([modules/cloudfront/functions/spa-rewrite.js](modules/cloudfront/functions/spa-rewrite.js)) serves `/index.html` for any path whose last segment has **no file extension**. Real files (`/assets/app.js`, `/favicon.ico`) are left alone.

It deliberately runs only on the default (SPA) behavior, never on `/api/*`. CloudFront's alternative, custom error responses, applies to the whole distribution and would rewrite API 403/404 responses (an authorizer denial, an unmatched route) into `200` plus HTML. With the function, API status codes always reach your client untouched.

Things to know:

- A **missing file** (for example `/assets/old.3f2a.js` after a deploy) returns S3's own `403` (a private bucket does not reveal which keys exist), not `index.html`.
- A client route whose **last segment contains a dot** (`/users/john.doe`) is treated as a file and returns `403`. Avoid dots in route segments, or change the function (below).
- The function runs on every request to the site. See [section 13](#13-cost-notes) for the cost (about $0.10 per million after 2 million free per month).

Customize by editing the function, then `terraform apply` (Terraform publishes the new code). Keep the tests in [tests/functions/functions.test.js](tests/functions/functions.test.js) in step (`node tests/functions/functions.test.js`).

**Turn it off** (a normal multi-page website, not an SPA): set `spa_fallback = false`.

**Leave a prefix alone** (for example static docs under `/docs/`): add to the start of `handler`:

```js
if (uri.indexOf('/docs/') === 0) { return request; }
```

**Multi-page static export** (Next.js `output: "export"`, where `/about` is `about/index.html`): replace the rewrite with

```js
if (uri.indexOf('.', uri.lastIndexOf('/')) === -1) {
  request.uri = (uri.charAt(uri.length - 1) === '/' ? uri : uri + '/') + 'index.html';
}
```

**Allow dots in routes** (for example `/users/john.doe`): treat only known extensions as files:

```js
if (!/\.(js|css|map|png|jpe?g|gif|svg|ico|webp|woff2?|json|txt|xml)$/i.test(uri)) {
  request.uri = '/index.html';
}
```

**Different handling for part of the site** (for example `/docs/*` from another origin): add another `ordered_cache_behavior` in [modules/cloudfront/main.tf](modules/cloudfront/main.tf) with its own `path_pattern` and origin. The `/api/*` behavior is the model to copy.

## 7. Backend guide: API Gateway + Lambda

Terraform creates an **empty HTTP API** with a `$default` stage (auto-deploy). It has no routes. You deploy your Lambda functions and attach routes with your own tooling. The stage is owned by Terraform, so your tooling should attach **routes only**.

Because CloudFront forwards `/api/*` to the API, browsers use `/api/...` URLs. What the API itself sees depends on `strip_api_prefix`:

| `strip_api_prefix` | Browser calls | API route you write |
|---|---|---|
| `true` | `/api/users` | `/users` |
| `false` | `/api/users` | `/api/users` |

`true` costs a CloudFront Function on `/api` and `/api/*` requests only (about $0.10 per million after 2 million free per month). `false` costs nothing extra but your routes must carry the `/api` prefix.

### Serverless Framework example

Get the API id from Terraform and hand it to Serverless:

```bash
terraform output -raw api_id
```

`serverless.yml`:

```yaml
service: my-backend

provider:
  name: aws
  runtime: nodejs22.x
  region: us-east-1
  httpApi:
    id: ${param:apiId}          # attach to the API created by Terraform

functions:
  listUsers:
    handler: src/users.list
    events:
      - httpApi:
          method: GET
          path: /users          # use /api/users if strip_api_prefix = false
```

```bash
serverless deploy --stage dev --param="apiId=$(cd ../infra && terraform output -raw api_id)"
```

Verify with the direct URL first, then through CloudFront:

```bash
curl "$(terraform output -raw api_endpoint)/users"                      # API Gateway direct
curl "https://$(terraform output -raw cloudfront_domain_name)/api/users" # through CloudFront
```

Notes:

- The path in the direct URL is the **route path**. With `strip_api_prefix = false`, call `/api/users` on both.
- Lambda `rawPath` and `routeKey` follow your route definition; nothing about stages appears in the path because the stage is `$default`.
- **No CORS configuration is needed**: the browser sees one origin (CloudFront).
- Your Lambda functions run outside Terraform, so give them read access to their secrets (see [section 8](#8-secrets-and-parameters)).
- SAM, CDK, or plain `aws apigatewayv2 create-route` work the same way: attach routes and integrations to the existing API id.
- **Authorizers:** this template creates none. Serverless cannot create an authorizer on an API it did not create (`provider.httpApi.authorizers` fails with "Cannot setup authorizers for externally configured HTTP API"). Create the JWT/Cognito/Lambda authorizer yourself (console, `aws apigatewayv2 create-authorizer`, or your own Terraform), then reference its id in the route's `authorizer: { id: ... }`. CloudFront forwards the `Authorization` header to the API.
- Pick a Lambda runtime that is currently supported (the example uses `nodejs22.x`); check AWS's runtime list before you deploy.

## 8. Secrets and parameters

### Secrets Manager (real secrets)

Terraform creates the secret(s) **empty**, with no value or version, and never manages a value, so real values never enter Terraform or its state. Until you run the upsert script once, reading the secret fails with `ResourceNotFoundException`. One JSON secret per environment, `<project_name>/<environment>/app`, holds all keys (one secret is cheaper than one per key).

Put your values in an env file named for the environment. File names are up to you (`dev.env`, `staging.env`, `uat.env`, `test.env`, `prod.env`, ...) and are git-ignored:

```bash
cp scripts/sample.env prod.env      # then edit the values
```

Then upsert them. **You must always name the file explicitly**; the script never guesses:

```bash
# bash (needs jq)
bash scripts/upsert-secrets.sh prod.env
bash scripts/upsert-secrets.sh prod.env --secret-id myproject/prod/app
```

```powershell
# PowerShell
.\scripts\upsert-secrets.ps1 -EnvFile .\prod.env
.\scripts\upsert-secrets.ps1 -EnvFile .\prod.env -SecretId myproject/prod/app
```

- Without `--secret-id` / `-SecretId`, the script uses `terraform output -json secret_ids` from the **currently initialized environment**. If Terraform created several secrets (`secret_names`), it stops and asks you to choose.
- It rewrites the whole secret value from the file (upsert), and creates the secret if it does not exist.
- Env file format: `KEY=VALUE`; `#` comment lines and blank lines are ignored; the value is everything after the first `=`; Windows line endings are fine.
- Quotes: a value wrapped in single or double quotes is taken literally between the quotes. **Unquoted values end at whitespace followed by `#`** (an inline comment), so `API_KEY=abc # prod key` stores `abc`. A `#` with no whitespace before it is part of the value (`a#b`). If a secret contains ` #`, quote it.
- Keys are case-sensitive (`api_key` and `API_KEY` are two different keys). A key must match `[A-Za-z_][A-Za-z0-9_]*`.
- Non-ASCII values (accents, symbols) are stored correctly: the scripts force UTF-8 for the AWS CLI.
- Values are never printed. An empty file is refused (it will not overwrite a secret with `{}`).
- Double-check the initialized environment before running it without a secret id.

### Parameter Store (configuration)

Non-secret settings go in `parameters` in your `.tfvars`, managed by Terraform under `/<project>/<env>/...`:

```hcl
parameters = {
  "api/base-url" = "https://app.example.com/api"
}
```

> Parameter values are stored in **Terraform state**. Put only non-secret configuration here. Anything sensitive belongs in Secrets Manager.

Terraform deliberately does not manage `SecureString` parameters: even with `ignore_changes`, the provider reads the decrypted value back into state. If you want an encrypted parameter, create it yourself under the same prefix:

```bash
aws ssm put-parameter --name "/myproject/prod/third-party-token" --type SecureString --overwrite --value "..."
```

### Reading both from Lambda

IAM policy for your function (Serverless `provider.iam.role.statements`):

```yaml
provider:
  iam:
    role:
      statements:
        - Effect: Allow
          Action: secretsmanager:GetSecretValue
          Resource: arn:aws:secretsmanager:us-east-1:*:secret:myproject/prod/app-*
        - Effect: Allow
          Action: ssm:GetParametersByPath
          Resource:
            - arn:aws:ssm:us-east-1:*:parameter/myproject/prod
            - arn:aws:ssm:us-east-1:*:parameter/myproject/prod/*
```

```ts
import { SecretsManagerClient, GetSecretValueCommand } from "@aws-sdk/client-secrets-manager";
const client = new SecretsManagerClient({});
// Cache this outside the handler: it saves latency and API cost on warm invocations.
const secrets = JSON.parse(
  (await client.send(new GetSecretValueCommand({ SecretId: "myproject/prod/app" }))).SecretString!
);
```

Reading Parameter Store (non-secret config):

```ts
import { SSMClient, GetParametersByPathCommand } from "@aws-sdk/client-ssm";
const ssm = new SSMClient({});
const { Parameters } = await ssm.send(
  new GetParametersByPathCommand({ Path: "/myproject/prod", Recursive: true, WithDecryption: true })
);
```

## 9. Operations

| I want to... | Do this |
|---|---|
| **Deploy a frontend update** | Build, then run the steps in [section 5](#5-deploying-the-frontend) (hashed assets, other files, invalidate; prune old files later). No Terraform needed. |
| **Deploy backend code** | Run your own tooling (`serverless deploy ...`). Terraform is not involved. |
| **Change a config value** | Edit `parameters` in `<env>.tfvars` and `terraform apply -var-file=<env>.tfvars`. Lambda picks it up when it re-reads Parameter Store. |
| **Change or rotate a secret** | Edit `<env>.env`, run `scripts/upsert-secrets.*` with that file. Restart or redeploy functions that cache the value. |
| **Change infrastructure** | Edit variables or the modules, then `terraform plan` / `apply -var-file=<env>.tfvars`. |
| **Add an environment** | New `<env>.backend.hcl` (new `key`), new `<env>.tfvars`, then `terraform init -reconfigure -backend-config=<env>.backend.hcl` and apply. Create its secrets from a new `<env>.env`. |
| **Flush CloudFront caches** | `aws cloudfront create-invalidation --distribution-id "$(terraform output -raw distribution_id)" --paths "/*"` |
| **Tear an environment down** | `terraform destroy -var-file=<env>.tfvars`. The frontend bucket is emptied automatically (including old versions). Secrets Manager keeps a deleted secret for 7 days; to reuse the name immediately: `aws secretsmanager delete-secret --secret-id <id> --force-delete-without-recovery`. |
| **Remove the state bucket** | Only after every environment is destroyed. It is protected by `prevent_destroy`; remove that line in `bootstrap/bootstrap.tf`, empty the bucket including all versions, then `terraform destroy` in `bootstrap/`. |

Your Lambda functions, their log groups and any routes you attached are **not** removed by `terraform destroy`; remove them with your own tooling first (`serverless remove`).

## 10. One AWS account or many

Both layouts are supported.

### Separate account per environment

Run `bootstrap/` **once per account** (one state bucket per account), using that account's credentials or `AWS_PROFILE`. Give each account its **own local state file** with `-state=`; otherwise the second run sees the first account's bucket in the shared `terraform.tfstate` and tries to replace it:

```bash
(cd bootstrap && AWS_PROFILE=prod terraform init && AWS_PROFILE=prod terraform apply -state=terraform-prod.tfstate)
AWS_PROFILE=prod terraform init -reconfigure -backend-config=prod.backend.hcl
AWS_PROFILE=prod terraform apply -var-file=prod.tfvars
```

Budgets and the Lambda account-level alarms are naturally scoped to that environment. Leave `enable_account_level_alarms = true` and `budget_tag_filters` empty.

### One shared account for all environments

Run `bootstrap/` **once**. All environments share the bucket and differ by state key (`dev/terraform.tfstate`, `prod/terraform.tfstate`, ...). Resources are separated by the `<project>-<env>` name prefix.

Two things are account-wide and need care:

- **Budget:** set `budget_tag_filters = { Environment = "prod" }` so each budget counts only its own environment. Every resource gets an `Environment` tag, but the tag must first be **activated as a cost allocation tag** in Billing, and it can take up to about 24 hours to appear in cost data.
- **Lambda concurrency and throttle alarms** read account-wide metrics, so they would fire in every environment for the same traffic. Set `enable_account_level_alarms = true` in **one** environment (recommended: prod) and `false` in the others.

### Common mistakes

- Applying `dev.tfvars` while the `prod` backend is initialized (or the reverse). Re-run `terraform init -reconfigure -backend-config=<env>.backend.hcl` whenever you switch.
- Wrong `AWS_PROFILE` or account when running `bootstrap/` or `apply`.
- Forgetting that the state bucket name is unique per account.
- Running the secrets script without `--secret-id` while the wrong environment is initialized.

## 11. Budget and CloudWatch alerts

`alert_emails` receives everything. Budget emails arrive without any setup. **CloudWatch alert emails need a one-time confirmation:** each recipient must click the link in the "AWS Notification - Subscription Confirmation" email, once per SNS topic. There are two topics (see below) unless your main region is `us-east-1`.

> Why two topics? A CloudWatch alarm can only notify an SNS topic in its own region, and CloudFront publishes its metrics only in `us-east-1`. So CloudFront alarms use a `us-east-1` topic and the rest use a topic in your main region.

### Budget

Notifies at **50%, 80% and 100% of actual** spend and at **100% of forecast** for the month. In a shared account, see `budget_tag_filters` above.

### Alarms and what to do

Alarm names start with `<project>-<env>-`. Alarms fall into two groups.

**"Is this still the right architecture?" signals**

| Alarm | Fires when | What it means / what to do |
|---|---|---|
| `api-integration-latency-p95` | Backend p95 latency stays above `integration_latency_p95_ms` (10s) for 15 minutes | Requests are long-running. Optimize first; if work is inherently slow, move it off the request path (SQS + worker, Step Functions) or to containers. |
| `api-latency-p99` | p99 latency above `latency_p99_ms` (25s) | You are near the **30s hard timeout** of HTTP API. Requests will start failing with 503/504. Long-running work needs an async design or a different compute model. |
| `api-5xx` | 5xx count reaches `api_5xx_threshold` in 5 minutes | Crashes or timeouts. Check Lambda logs; a burst of 504s points to the timeout above. |
| `lambda-concurrency-high` | Account concurrency stays above `lambda_concurrency_threshold_pct` of `lambda_concurrency_limit` for an hour | Constant high load. If this is the steady state, always-on compute (ECS/Fargate, App Runner) is usually cheaper than Lambda. Otherwise request a quota increase. |
| `api-sustained-traffic` | Requests per hour stay above `sustained_requests_per_hour` for **24 hours in a row** | Always-on traffic with no idle time, where Lambda's pay-per-use advantage fades. Compare your monthly Lambda + API Gateway bill against a small always-on container. |
| `lambda-throttles` | Any throttled invocation | You hit the concurrency ceiling now. Raise the limit or reduce concurrency per function. |

**Health signals**

| Alarm | Fires when | Notes |
|---|---|---|
| `cloudfront-5xx-rate` | 5xx rate above `cloudfront_5xx_rate_pct` | Origin failures reaching users. |
| `cloudfront-4xx-rate` | 4xx rate above `cloudfront_4xx_rate_pct` | Broken links, bad deploy, auth problems. |
| `cloudfront-origin-latency-p95` | Origin latency above `origin_latency_p95_ms` | Only with `enable_cloudfront_additional_metrics = true` (about $1/month). |

The Lambda alarms use **account-level** metrics. This template deliberately has no per-function alarms because it does not manage your functions. If you need them, add alarms in your Serverless/SAM project.

### Limits that metrics cannot detect

- **Payload size:** Lambda accepts 6 MB request/response bodies via API Gateway (10 MB at the gateway). Large uploads or downloads should use S3 pre-signed URLs.
- **Cold starts:** infrequent traffic means occasional slow first requests. If this matters, look at provisioned concurrency (it has an idle cost, which works against this template's goals) or an always-on service.

### When to rearchitect (rule of thumb)

Rearchitect when you see **any** of these repeatedly, not once:

1. `api-latency-p99` or `api-integration-latency-p95` firing regularly: the work does not fit request/response in 30 seconds.
2. `api-sustained-traffic` or `lambda-concurrency-high` firing daily: the load is constant, and always-on compute is likely cheaper.
3. `lambda-throttles` firing even after a quota increase.

The frontend, CloudFront, ACM, secrets and alerts all remain valid when you move the backend to containers; only the `/api/*` origin changes.

## 12. Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| Phase 2 apply fails waiting for the certificate | The ACM certificate is not **Issued** yet. Check the validation CNAME (name has no doubled zone suffix; Cloudflare is DNS-only), wait, then apply again. |
| Phase 2 keeps failing days later | ACM gives up on an unvalidated request after about 72 hours (status `FAILED` / `VALIDATION_TIMED_OUT`), so waiting never helps. Request a new certificate: `terraform apply -var-file=<env>.tfvars -replace='module.acm.aws_acm_certificate.this[0]'` (with `attach_custom_domain = false`), create the **new** validation record, and repeat phase 2. |
| `CNAMEAlreadyExists` | The domain is already an alias on another CloudFront distribution. Remove it there first. |
| Site shows `AccessDenied` / 403 XML | Nothing uploaded yet, or `index.html` is missing from the bucket root. Run the upload commands. |
| Old frontend after a deploy | Cached `index.html`. Re-upload with `--cache-control no-cache` and invalidate `/index.html`. |
| `/api/...` returns 404 | Route not attached, or `strip_api_prefix` does not match your routes (see the table in [section 7](#7-backend-guide-api-gateway--lambda)). Compare the direct `api_endpoint` URL with the CloudFront URL. API status codes are never rewritten. |
| `/api/...` returns `{"message":"Not Found"}` from API Gateway | No matching route for that method and path. |
| A site path returns a `403` XML error | The path ends in something that looks like a file (it has a dot in the last segment) and is not in the bucket, or an asset from the previous deploy was removed. See [section 6](#6-customizing-spa-routing). |
| `Backend initialization required` | Run `terraform init -backend-config=<env>.backend.hcl` (add `-reconfigure` if switching). |
| Applying hit the wrong environment | You initialized another environment's backend. Re-initialize with the right `-backend-config` file and re-check `terraform output`. |
| Alerts never arrive | Confirm the SNS subscription email (both regions). Check spam. |
| Recreating a secret fails ("scheduled for deletion") | Secrets Manager keeps deleted secrets for 7 days. Use `--force-delete-without-recovery`, or restore the secret. |

## 13. Cost notes

Approximate, for a low-traffic site. Verify against current AWS pricing for your region.

| Item | Typical cost |
|---|---|
| S3 (SPA files) | Pennies per month |
| CloudFront | Includes an always-free monthly allowance (about 1 TB transfer and 10 million requests) |
| API Gateway HTTP API | About $1 per million requests |
| Lambda | Free tier covers 1 million requests and 400,000 GB-seconds per month |
| CloudFront Functions | About $0.10 per million invocations after 2 million free per month. The SPA rewrite runs on every site request (`spa_fallback = true`); the `/api` prefix strip runs on API requests only (`strip_api_prefix = true`). |
| Secrets Manager | About $0.40 per secret per month (this template uses one per environment) |
| Parameter Store (standard) | Free |
| CloudWatch alarms | About $0.10 per alarm per month (eight alarms by default is roughly $0.80; nine with CloudFront additional metrics) |
| SNS email, ACM certificate | Free |
| Budgets | First two budgets are free; more can add a small daily charge, relevant when many environments share an account |
| CloudFront additional metrics | About $1 per month, only if enabled |

There are no NAT gateways, no provisioned concurrency and no databases in this template, so idle cost stays near zero.

---

**Repository layout**

```text
bootstrap/            state bucket (run first, local state)
modules/              s3, acm, cloudfront, api_gateway, secrets, ssm, budget, alarms
scripts/              upsert-secrets.sh / .ps1, sample.env
tests/                every test in the repository (see below)
provider.tf main.tf variables.tf outputs.tf   the environment root
sample.tfvars backend.sample.hcl              copy per environment
```

**Tests.** Everything lives in `tests/` and needs no AWS credentials (AWS is mocked):

```text
tests/
  run-all.sh                         runs everything below
  terraform/                         Terraform tests, run with `terraform test`
    root.tftest.hcl                    the environment root (validation rules, wiring)
    bootstrap.tftest.hcl               the state bucket
    module-<name>.tftest.hcl           one file per module (s3, acm, api_gateway, cloudfront, ...)
  functions/
    functions.test.js                CloudFront Function logic (Node)
  scripts/
    test-upsert-secrets.sh           secrets script, bash
    test-upsert-secrets.ps1          secrets script, PowerShell
  checks/
    required-variables.sh            required variables have no defaults
    provider-pins.sh                 AWS provider is version-constrained
    gitignore-check.sh               real env/state files are ignored, samples are kept (needs git)
```

Run everything with one command (needs Terraform, plus Node, `jq` and PowerShell for the script tests; missing tools are skipped with a message):

```bash
bash tests/run-all.sh
```

Or run one part, from the repository root:

```bash
# Terraform tests live in tests/terraform, so Terraform needs to be told where:
terraform init -backend=false -test-directory=tests/terraform
terraform test -test-directory=tests/terraform

node tests/functions/functions.test.js
bash tests/scripts/test-upsert-secrets.sh
powershell -NoProfile -File tests/scripts/test-upsert-secrets.ps1
bash tests/checks/required-variables.sh
```

## License

MIT. See [LICENSE](LICENSE).
