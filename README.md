# Project Bedrock — Online Boutique on Amazon EKS

InnovateMart's first production deployment: Google's Online Boutique (v0.10.7, 11 microservices) on Amazon EKS in `us-east-1`, with infrastructure as code (Terraform), the cart backed by Amazon ElastiCache for Redis, images in Amazon ECR, traffic through an Application Load Balancer, CI/CD with GitHub Actions (OIDC, no stored keys), and monitoring with kube-prometheus-stack.

- **Student:** Toluwani Saheed (`altsoebar0260348`)
- **Store URL:** see `store_url` in [submission.json](submission.json)

## Architecture

![Architecture](architecture.png)

| Layer | What runs there |
|---|---|
| Network | VPC `project-bedrock-vpc` (10.0.0.0/16) with 2 public subnets (ALB, NAT gateway) and 2 private subnets (EKS nodes, ElastiCache) across `us-east-1a` and `us-east-1b`; exactly one NAT gateway |
| Compute | EKS `project-bedrock-cluster` 1.37 (STANDARD support, API auth mode, api/audit/authenticator logs to CloudWatch) with node group `bedrock-nodes`: 3 × t3.medium, AL2023 x86_64, in the private subnets |
| Application | The 11 Online Boutique services installed from the app's own Helm chart (`helm-chart/`, unmodified) as release `onlineboutique` in namespace `online-boutique` |
| Data | Cart stored in ElastiCache Redis `bedrock-cart-redis` (cache.t4g.micro, no transit encryption); the connection string lives in Secrets Manager `project-bedrock/cart-redis`; no in-cluster `redis-cart` |
| Images | Built from `src/` by the pipeline for `linux/amd64`, tagged with the 40-character commit SHA, pushed to 11 ECR repositories `project-bedrock/<service>` (scan on push, keep last 10) |
| Traffic | Internet → ALB (created by the AWS Load Balancer Controller from Ingress `boutique-ingress`) → `frontend` Service |
| Access | `bedrock-dev-view` IAM user: `ReadOnlyAccess` + EKS access entry with `AmazonEKSViewPolicy` (cluster scope) |
| Delivery | GitHub Actions assumes `bedrock-github-actions` through OIDC; `terraform.yml` plans on PRs and applies on `main` behind the `production` environment; `deploy.yml` builds, pushes and deploys |
| Monitoring | kube-prometheus-stack (Prometheus + Grafana) as release `kps` in `monitoring`, plus EKS control plane logs in CloudWatch |

Every AWS resource carries the tag `Project = barakat-2026-capstone` (Terraform `default_tags`; the ALB through the Ingress `tags` annotation).

## Prerequisites

- An AWS account (not root; an IAM admin user with MFA on root) and the AWS CLI v2 configured for `us-east-1`
- Terraform ≥ 1.11, kubectl, Helm 3, Docker (Docker Desktop with WSL2 on Windows), Git and jq
- The `bedrock-budget` AWS Budget ($20/month, email alert at 80% of actual spend), created by hand on day one and imported into Terraform
- An S3 state bucket created once by hand (the only resource outside Terraform):

```bash
aws s3api create-bucket --bucket bedrock-tfstate-altsoebar0260348 --region us-east-1
aws s3api put-bucket-versioning --bucket bedrock-tfstate-altsoebar0260348 --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket bedrock-tfstate-altsoebar0260348 \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

- `terraform/terraform.tfvars` (git-ignored) with `budget_email = "..."`; the pipeline reads it from the repository variable `BUDGET_EMAIL`
- GitHub: environment `production` with a required reviewer, repository variable `BUDGET_EMAIL`. No AWS keys are stored in GitHub.

## Rehearsal on the AWS Emulator

Before touching real AWS, the whole Terraform configuration was applied to the AWS Emulator on the laptop.

1. Build and start the emulator (Dockerfile in [`emulator/`](emulator/Dockerfile)):

```bash
docker build -t aws-emulator emulator
docker run --rm -d --name aws-emulator --memory=2g -p 127.0.0.1:9297:9297 \
  -e HOME="$HOME" -v "$HOME/.aws/emulator:$HOME/.aws/emulator" aws-emulator -p 9297 --telemetry off
```

2. Point the shell at it (account `000000000000`):

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_PROFILE
export AWS_ENDPOINT_URL=https://127.0.0.1:9297
export AWS_SHARED_CREDENTIALS_FILE=~/.aws/emulator/9297/emulator_credentials
export AWS_CONFIG_FILE=~/.aws/emulator/9297/config
export AWS_CA_BUNDLE=~/.aws/emulator/9297/ca.pem
export AWS_REGION=us-east-1 AWS_EC2_METADATA_DISABLED=true AWS_DISABLE_HOST_PREFIX_INJECTION=true
aws sts get-caller-identity
```

3. `variables.tf` declares `use_emulator` (bool, default `false`); `emulator.tfvars` sets it to `true`. In `providers.tf` a `dynamic "endpoints"` block points ec2, eks, ecr, elasticache, iam, secretsmanager and sts at `https://127.0.0.1:9297` and sets the emulator CA bundle and credentials; with `use_emulator = false` all of these are unset. The budget uses `count = var.use_emulator ? 0 : 1`.

4. A local-only `terraform/emulator_override.tf` (git-ignored) swaps the S3 backend for `backend "local" { path = "emulator.tfstate" }`. Then:

```bash
cd terraform
export TF_DATA_DIR=.terraform-emulator
terraform init
terraform apply -auto-approve -var-file=emulator.tfvars -no-color | tee ../evidence/emulator-apply.txt
terraform plan -var-file=emulator.tfvars -no-color | tee ../evidence/emulator-replan.txt
```

Results: [`evidence/emulator-apply.txt`](evidence/emulator-apply.txt) ends with `Apply complete! Resources: 66 added` and [`evidence/emulator-replan.txt`](evidence/emulator-replan.txt) shows `No changes.` Move `emulator_override.tf` out of `terraform/` (and `unset TF_DATA_DIR`) before working against real AWS.

## Deploy

**1. Infrastructure** (first apply from the laptop, because it creates the GitHub OIDC role; later changes go through the pipeline):

```bash
cd terraform
terraform init
terraform import 'aws_budgets_budget.main[0]' <account-id>:bedrock-budget   # first time only
terraform apply
aws eks update-kubeconfig --name project-bedrock-cluster --region us-east-1
kubectl get nodes   # 3 nodes Ready
```

**2. Application** — run the `deploy` workflow (Actions → deploy → Run workflow), or push a change under `src/`, `helm/` or `k8s/` to `main`. It:

- builds the 11 images for `linux/amd64` in a job matrix and pushes them to ECR tagged with `${{ github.sha }}`;
- installs/upgrades the AWS Load Balancer Controller (`eks/aws-load-balancer-controller` 3.8.0, credentials through the Pod Identity association to `bedrock-lbc`, no IRSA annotation);
- reads the Redis connection string from Secrets Manager and runs:

```bash
helm upgrade --install onlineboutique ./helm-chart \
  -n online-boutique --create-namespace \
  -f helm/values-eks.yaml \
  --set images.repository="$PREFIX" \
  --set images.tag="$TAG" \
  --set cartDatabase.connectionString="$REDIS" \
  --wait --timeout 10m
```

- applies [`k8s/ingress.yaml`](k8s/ingress.yaml) and fails the run unless `http://$ALB/_healthz` returns 200.

**3. Monitoring:**

```bash
helm upgrade --install kps oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
  -n monitoring --create-namespace -f monitoring/kps-values.yaml --wait --timeout 10m
kubectl port-forward -n monitoring svc/kps-grafana 3000:80
```

[`monitoring/kps-values.yaml`](monitoring/kps-values.yaml) gives Grafana a 120 s liveness initial delay and a 512Mi memory limit. Screenshot: [`evidence/grafana-boutique.png`](evidence/grafana-boutique.png).

**4. Developer access:** `bedrock-dev-view` gets a console password and one access key created by hand (never in Terraform state or Git):

```bash
aws iam create-login-profile --user-name bedrock-dev-view --password '<password>' --no-password-reset-required
aws iam create-access-key --user-name bedrock-dev-view
```

**Verify:**

```bash
kubectl get pods -n online-boutique        # 11 Running, no redis-cart
ALB=$(kubectl get ingress boutique-ingress -n online-boutique -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl -s -o /dev/null -w '%{http_code}\n' "http://$ALB/_healthz"   # 200
```

## Pipeline

Both workflows authenticate with `aws-actions/configure-aws-credentials` and `role-to-assume` (`permissions: id-token: write`); there are no AWS access keys in the workflows or in GitHub secrets.

The role `bedrock-github-actions` trusts only `token.actions.githubusercontent.com`, requires `aud = sts.amazonaws.com`, and limits `sub` to this repository. GitHub issues immutable subject claims for repositories created after 15 July 2026 (`repo:<owner>@<owner_id>/<repo>@<repo_id>:...`), so the trust policy accepts both `repo:Toluwani-1234/project-bedrock:*` and `repo:Toluwani-1234@111239640/project-bedrock@1501667102:*`. The role has an EKS access entry with `AmazonEKSClusterAdminPolicy` so the deploy job can run Helm.

| Workflow | Trigger | What it does |
|---|---|---|
| [`terraform.yml`](.github/workflows/terraform.yml) | PR or push to `main` touching `terraform/**` | PR: `terraform fmt -check`, `validate`, `plan`, and posts the plan as a PR comment starting with `### Terraform plan`. Push to `main`: `terraform apply -auto-approve` in a job using environment `production` (required reviewer, so nothing applies without approval) |
| [`deploy.yml`](.github/workflows/deploy.yml) | push to `main` touching `src/**`, `helm/**`, `k8s/**`; `workflow_dispatch` | Builds and pushes the 11 images (matrix), installs the Load Balancer Controller, deploys the chart with the exact command above, applies the Ingress, and checks `/_healthz` returns 200 |

## Teardown

Run steps 1–3 at the end of every work session; step 4 only after the grade is published.

1. Delete the Ingress first, then wait until the ALB is gone from the EC2 console (otherwise its security groups block VPC deletion):

```bash
kubectl delete -f k8s/ingress.yaml
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'   # wait until the k8s-onlinebo-... ALB is gone
```

2. Uninstall the Helm releases:

```bash
helm uninstall kps -n monitoring
helm uninstall onlineboutique -n online-boutique
helm uninstall aws-load-balancer-controller -n kube-system
```

3. Destroy the infrastructure:

```bash
cd terraform && terraform destroy
```

4. Delete the access key of `bedrock-dev-view` if Terraform did not, then empty and delete the state bucket:

```bash
aws iam list-access-keys --user-name bedrock-dev-view
aws iam delete-access-key --user-name bedrock-dev-view --access-key-id <key-id>
aws s3api delete-objects --bucket bedrock-tfstate-altsoebar0260348 \
  --delete "$(aws s3api list-object-versions --bucket bedrock-tfstate-altsoebar0260348 \
  --query '{Objects: [Versions,DeleteMarkers][][].{Key:Key,VersionId:VersionId}}' --output json)"
aws s3api delete-bucket --bucket bedrock-tfstate-altsoebar0260348
```

To bring the stack back: `terraform apply`, then run the `deploy` workflow and reinstall `kps`.
