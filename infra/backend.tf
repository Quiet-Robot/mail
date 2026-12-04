# Cloudflare R2. use_lockfile relies on conditional writes, which R2 applies atomically.
terraform {
  backend "s3" {
    bucket         = "quietrobot-tfstate"
    key            = "mail/terraform.tfstate"
    region         = "auto"
    use_lockfile   = true
    use_path_style = true

    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }
}
