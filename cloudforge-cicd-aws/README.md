# CloudForge CI/CD on AWS

A complete delivery pipeline for a containerised Node.js service: every push to `main` is tested, scanned, built into a Docker image, published to GitHub Container Registry and rolled out to an auto-scaling AWS environment with no downtime. The pipeline then **verifies that the new commit is the one serving traffic** and fails the run if it is not.

The AWS infrastructure is defined in Terraform, and the pipeline authenticates to AWS with short-lived OpenID Connect (OIDC) credentials, so there are no AWS access keys stored in GitHub.

![CI/CD](https://github.com/Gowtham07070/cloudforge-cicd-aws/actions/workflows/ci-cd.yml/badge.svg)
![Terraform](https://github.com/Gowtham07070/cloudforge-cicd-aws/actions/workflows/terraform.yml/badge.svg)

## Architecture

```mermaid
flowchart LR
    Dev[Developer] -->|git push main| GH[GitHub]
    GH --> T[Test and lint]
    T --> B[Build image]
    B --> S[Smoke test + Trivy scan]
    S --> R[(GHCR: sha-COMMIT and latest)]
    R --> D[Deploy job]
    D -->|OIDC, temporary credentials| IAM[IAM role scoped to one ASG]
    IAM --> ASG

    subgraph AWS [AWS VPC, two availability zones]
      Users[Internet users] -->|HTTP :80| ALB[Application Load Balancer]
      ALB -->|/health checks| ASG[Auto Scaling Group]
      ASG --> I1[EC2 + Docker, AZ a]
      ASG --> I2[EC2 + Docker, AZ b]
    end
    R -.docker pull on boot.-> I1
    R -.docker pull on boot.-> I2
    D -->|curl / returns commit SHA?| ALB
```

## How a deployment works

1. **Test and lint**: unit tests, tests of the deploy script, ShellCheck, Hadolint.
2. **Build**: the commit SHA is baked into the image as `APP_VERSION`.
3. **Smoke test**: the container is started and `/health` must answer.
4. **Scan**: Trivy fails the pipeline on fixable HIGH or CRITICAL vulnerabilities.
5. **Publish**: pushed as `sha-<commit>` (immutable, used for rollbacks) and `latest`.
6. **Deploy** (needs approval if you enable the `production` environment reviewer): the job assumes the AWS role through OIDC and starts a rolling instance refresh. New instances launch first, pull `latest`, and only after the load balancer reports them healthy are the old ones removed.
7. **Verify**: the job polls the public URL until `/` reports the exact commit SHA. If the refresh fails, or the old version keeps serving, the run fails.

## What this demonstrates

| Area | Implementation |
|---|---|
| Continuous integration | GitHub Actions: tests, ShellCheck, Hadolint, layer caching, concurrency control |
| Containers | Multi-stage Dockerfile, non-root user, `HEALTHCHECK`, graceful `SIGTERM` handling |
| Supply-chain security | Trivy scan gates publishing; images tagged by immutable commit SHA |
| Continuous delivery | Rolling instance refresh with 100% minimum healthy capacity, so no downtime |
| Deployment verification | The pipeline checks the live URL reports the deployed commit, not just that the API call succeeded |
| Rollback | One-click `Rollback` workflow: pick a commit SHA, the pipeline repoints `latest` and redeploys |
| Keyless cloud auth | GitHub OIDC trust limited to this repository and to `main` or the `production` environment |
| Least privilege | Deploy role can start a refresh on one specific Auto Scaling Group and read rollout status, nothing else |
| Infrastructure as code | Terraform modules for network and compute; `fmt`, `validate`, TFLint and Checkov in CI |
| Instance hardening | No SSH (Session Manager instead), IMDSv2 required, encrypted volumes, security groups chained load balancer to instances |
| Self-healing | ASG with load balancer health checks replaces failed instances automatically |

## Repository layout

```
.
├── app/                       Express service (/, /health, /metrics)
├── tests/                     App unit tests and deploy-script tests (stubbed AWS)
├── scripts/deploy-asg.sh      Rolling deploy + verification used by the pipeline
├── Dockerfile
├── docker-compose.yml         Local run
├── terraform/
│   ├── modules/network        VPC, public subnets, routing
│   ├── modules/compute        ALB, security groups, IAM, launch template, ASG
│   └── environments/dev       Wires modules together, GitHub OIDC role
└── .github/workflows/
    ├── ci-cd.yml              Test, build, scan, publish, deploy
    ├── rollback.yml           Manual rollback to any published commit
    └── terraform.yml          Terraform fmt, validate, TFLint, Checkov
```

## Run it locally

```bash
docker compose up --build
curl localhost:3000/health     # {"status":"ok"}

# or without Docker
npm ci && npm test && npm start
```

## Set it up on AWS

Prerequisites: an AWS account, AWS CLI configured (`aws configure` or SSO), Terraform 1.6 or newer, and the GitHub CLI logged in to the account that owns this repository.

**1. Publish the image first.** Push to `main`. The test, build and publish jobs run; the deploy job is skipped automatically because AWS is not configured yet.

**2. Make the image public.** GitHub profile, Packages, `cloudforge-cicd-aws`, Package settings, Change visibility, Public. The EC2 instances pull the image without credentials.

**3. Create the infrastructure.**

```bash
cd terraform/environments/dev
terraform init
terraform plan -out tfplan
terraform apply tfplan

curl "$(terraform output -raw app_url)/health"   # allow a couple of minutes for boot
```

If your AWS account already has a GitHub OIDC provider, add `-var create_github_oidc_provider=false` to the plan.

**4. Connect the pipeline to AWS.** Still in `terraform/environments/dev`:

```bash
gh variable set AWS_ROLE_ARN --body "$(terraform output -raw github_actions_role_arn)"
gh variable set AWS_REGION   --body "$(terraform output -raw region)"
gh variable set ASG_NAME     --body "$(terraform output -raw asg_name)"
gh variable set APP_URL      --body "$(terraform output -raw app_url)"
```

Then create an environment named `production` under Settings, Environments. Add yourself as a required reviewer if you want a manual approval before every deploy.

**5. Ship a change.** Edit something in `app/`, push to `main`, approve the deploy, and watch the pipeline end with `Deploy verified: ... is serving <commit>`.

**Tear down** to stop AWS charges when you are finished:

```bash
cd terraform/environments/dev && terraform destroy
```

## Rolling back

Actions, Rollback, Run workflow, paste the full 40-character commit SHA of a known-good build. The workflow repoints `latest` to that image, runs the same rolling deploy, and verifies the old version is serving again.

## Design decisions

- **Why instance refresh instead of SSH or a deploy agent?** Instances stay disposable and nobody logs in. Every deployment is a fresh instance booted from the same launch template, so there is no configuration drift.
- **Why verify the version instead of trusting the AWS API call?** A successful refresh only means instances passed health checks. Checking that `/` returns the commit SHA proves the new code is live and catches a stale `latest` tag or image-pull problems.
- **Why OIDC instead of access keys?** Credentials last minutes, are never stored, and the trust policy names the exact repository and branch or environment. A leaked workflow log contains nothing reusable.
- **Why deploy `latest` plus an immutable SHA tag?** New instances boot with `latest`, which keeps the launch template stable. The SHA tag is the permanent record that makes rollback a one-step operation.
- **Why a 100% minimum healthy refresh?** With two instances across two availability zones, capacity never drops during a rollout.

## Known limitations

- Traffic is HTTP on port 80 so the project works without a domain. HTTPS would add an ACM certificate, a Route 53 record and a 443 listener.
- Instances sit in public subnets with no NAT gateway to keep the demo cheap. Security groups still allow traffic only from the load balancer. A production setup would use private subnets.
- Pulling `latest` at boot depends on the registry being reachable. A hardened version would pin the exact image digest in the launch template.
- Checkov runs in soft-fail mode and flags the points above; they are known and documented rather than hidden.
- The load balancer and instances bill by the hour while running, so destroy the stack after demos.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| Deploy job is skipped | Repository variables are not set yet (step 4) or the push was to a branch other than `main` |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | `github_repository` variable does not match the repo, or the job is not using the `production` environment |
| Instances never become healthy | Image is still private (step 2), or the container crashed: check with Session Manager and `docker logs cloudforge` |
| 502 or 503 from the load balancer | No healthy targets yet; check the target group health in the console |
| Deploy fails with "refresh already in progress" | A previous refresh is still running; wait for it or cancel it in the console |
| Trivy fails the build | A fixable HIGH or CRITICAL vulnerability: update the base image tag or the dependency and push again |

## Checks that run automatically

- Unit tests for the app and for the deploy script (stubbed `aws` and `curl`, covering success, failed refresh, rolled-back refresh, timeout and stale version)
- ShellCheck, Hadolint, Trivy
- `terraform fmt -check`, `terraform validate`, TFLint, Checkov

## License

MIT
