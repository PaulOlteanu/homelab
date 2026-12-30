terraform {
  required_version = ">= 1.10.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.70.0, < 1.0.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket = "homelab-tofu-state"
    key    = "proxmox/terraform.tfstate"
    region = "auto"

    endpoints = {
      s3 = "https://f2ce347937df52d83880053750e5d2dc.r2.cloudflarestorage.com"
    }

    use_lockfile                = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    use_path_style              = true
  }

  encryption {
    key_provider "pbkdf2" "state_pass" {
      passphrase = var.state_encryption_passphrase
    }

    method "aes_gcm" "default" {
      keys = key_provider.pbkdf2.state_pass
    }

    state {
      method   = method.aes_gcm.default
      enforced = true
    }
  }
}

provider "proxmox" {
  endpoint  = coalesce(var.proxmox_endpoint, "https://${local.hosts.proxmox.titan1.ip}:8006/")
  api_token = var.proxmox_api_token
  insecure  = true

  ssh {
    agent    = true
    username = "root"
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}
