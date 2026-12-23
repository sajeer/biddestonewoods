terraform {
  required_version = ">= 1.9.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }

  # Remote state stored in private Cloudflare R2 bucket (biddestone-tfstate).
  # Populate infra/cloudflare/backend.hcl (gitignored) from backend.hcl.example,
  # and pass R2 S3 credentials via AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY.
  backend "s3" {
    key                         = "biddestonewoods/cloudflare.tfstate"
    region                      = "auto"
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
    use_path_style              = true
  }

  # OpenTofu client-side AES-GCM encryption for remote state and plan files.
  # Supply a strong passphrase (>= 16 chars) via TF_VAR_state_passphrase
  # and store it in your shared 2-admin HOA password manager vault.
  encryption {
    key_provider "pbkdf2" "state_key" {
      passphrase = var.state_passphrase
    }

    method "aes_gcm" "state_cipher" {
      keys = key_provider.pbkdf2.state_key
    }

    state {
      method   = method.aes_gcm.state_cipher
      enforced = true
    }

    plan {
      method   = method.aes_gcm.state_cipher
      enforced = true
    }
  }
}

# Authenticates automatically via the CLOUDFLARE_API_TOKEN environment variable.
provider "cloudflare" {}
