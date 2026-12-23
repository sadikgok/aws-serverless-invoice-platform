# The bucket name is account-specific and comes from backend.hcl:
#   terraform init "-backend-config=backend.hcl"
terraform {
  backend "s3" {
    key          = "invoice-platform/dev/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
