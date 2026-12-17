# SpiderBook EC2 and Terraform

Terraform creates a small public web server in `ap-southeast-3`. HTTP port 80
and HTTPS port 443 are public; server administration and deployments use AWS
Systems Manager (SSM), not SSH. Terraform does not run on every website push.
The static-site deployment uses Caddy to obtain and renew free Let's Encrypt
certificates automatically. Keep both Caddy data volumes when updating the
container so certificate state persists.

## One-time setup

1. Install Terraform 1.10+ and AWS CLI, then configure local AWS credentials
   with permission to create S3, VPC, EC2, and the SSM instance role.
2. Create the private, versioned state bucket:

   ```powershell
   $env:TF_VAR_state_bucket_name = "spiderbook-tfstate-choose-a-unique-name"
   terraform -chdir=terraform/bootstrap init
   terraform -chdir=terraform/bootstrap apply
   ```

3. Initialize the EC2 configuration with that bucket and create the server:

   ```powershell
   $bucket = terraform -chdir=terraform/bootstrap output -raw state_bucket_name
   terraform -chdir=terraform init `
     -backend-config="bucket=$bucket" `
     -backend-config="key=spiderbook/production.tfstate" `
     -backend-config="region=ap-southeast-3" `
     -backend-config="encrypt=true" `
     -backend-config="use_lockfile=true"
   terraform -chdir=terraform plan
   terraform -chdir=terraform apply
   terraform -chdir=terraform output
   ```

The Terraform configuration also creates a CloudWatch dashboard, CPU/status
alarms, an SNS email subscription, and a log group for OpenTelemetry. Confirm
the SNS email subscription from the inbox specified by `alert_email`.

Review the plan before applying; EC2 and its public IPv4 address can incur AWS
charges. The bootstrap configuration keeps its own state locally; back it up
securely. The EC2 configuration stores its state in the S3 bucket. State files
are ignored by Git.

## GitHub Actions

Create a GitHub OIDC identity provider in AWS if one does not already exist.
Create a deploy role whose trust policy is restricted to the immutable GitHub
OIDC subject for this repository:
`repo:yassiramrie@288062324/SpiderBook@1498084828:ref:refs/heads/main`.
Repositories created after July 15, 2026 use this subject format by default.
Grant the role `s3:ListBucket` for
the `spiderbook/` prefix, `s3:GetObject` for the state object, and
`s3:GetObject`, `s3:PutObject`, and `s3:DeleteObject` for its `.tflock` object.
For SSM, grant `ssm:DescribeInstanceInformation`,
`ssm:GetCommandInvocation`, and `ssm:SendCommand`; restrict `SendCommand` to
this EC2 instance and the `AWS-RunShellScript` document. Do not add AWS access
keys or an EC2 SSH private key to GitHub.

Set these repository **Actions variables**:

| Variable | Value |
| --- | --- |
| `AWS_REGION` | `ap-southeast-3` |
| `TF_STATE_BUCKET` | Output of the bootstrap Terraform |
| `AWS_DEPLOY_ROLE_ARN` | ARN of the GitHub OIDC deploy role |

After Terraform has created the EC2 instance and its SSM agent reports online,
each push to `main` runs checks, reads the instance ID from state, and deploys
the public repository with SSM. No database or application secrets are needed
for this static-site deployment.

Set the GitHub Actions secret `GRAFANA_ADMIN_PASSWORD` before deploying the
monitoring stack. Grafana is bound only to `127.0.0.1` and should be opened
through SSM port forwarding:

```powershell
aws ssm start-session --target i-01238cac4d71ec645 `
  --document-name AWS-StartPortForwardingSession `
  --parameters '{"portNumber":["3001"],"localPortNumber":["3001"]}'
```

Then open `http://localhost:3001` and sign in as `admin`. The monitoring stack
contains Node Exporter, Prometheus, Grafana, Blackbox Exporter, and an
OpenTelemetry Collector. The collector exports host and Caddy metrics to
CloudWatch and sends Caddy access logs to `/spiderbook/otel`.

The domain's A records for `spiderbooks.my.id` and `www.spiderbooks.my.id` must
point to the EC2 public IP before Caddy can issue certificates. Caddy serves
both names over HTTPS and redirects HTTP requests automatically.

The old RDS credential formerly present in the repository must still be rotated
in AWS; rewriting Git history cannot invalidate a credential that was already
used or copied.
