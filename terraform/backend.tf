terraform {
  backend "s3" {
    bucket       = "invoice-platform-tfstate-152844031671"
    key          = "invoice-platform/dev/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
