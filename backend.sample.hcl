# Copy to <env>.backend.hcl (e.g. dev.backend.hcl) and use:
#   terraform init -backend-config=dev.backend.hcl
# Switching environments: terraform init -reconfigure -backend-config=<env>.backend.hcl
bucket       = "myproject-tfstate-123456789012" # `terraform output state_bucket_name` in bootstrap/
key          = "dev/terraform.tfstate"          # one key per environment
region       = "us-east-1"                      # bootstrap output state_bucket_region
use_lockfile = true
encrypt      = true
