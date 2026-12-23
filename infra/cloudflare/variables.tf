variable "state_passphrase" {
  description = "Passphrase (>= 16 chars) for OpenTofu client-side AES-GCM state encryption (set via TF_VAR_state_passphrase)."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.state_passphrase) >= 16
    error_message = "state_passphrase must be at least 16 characters long."
  }
}

variable "cloudflare_account_id" {
  description = "Cloudflare Account ID (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "cloudflare_zone_id" {
  description = "Cloudflare Zone ID for biddestonewoods.us (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "domain" {
  description = "Apex domain name."
  type        = string
  default     = "biddestonewoods.us"
}

variable "portal_subdomain" {
  description = "Subdomain label for the private Discourse resident portal."
  type        = string
  default     = "community"
}

variable "github_owner" {
  description = "GitHub repository owner for Cloudflare Pages."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name for Cloudflare Pages."
  type        = string
  default     = "biddestonewoods"
}

variable "pages_project_name" {
  description = "Cloudflare Pages project name."
  type        = string
  default     = "biddestonewoods"
}

variable "hugo_version" {
  description = "Pinned HUGO_VERSION environment variable for Cloudflare Pages Production and Preview builds."
  type        = string
  default     = "0.171.2"
}

variable "tunnel_name" {
  description = "Dedicated Cloudflare Tunnel name for the Discourse portal."
  type        = string
  default     = "biddestone-portal"
}

variable "tunnel_origin_service" {
  description = "Internal service target reached from the cloudflared container over biddestone_net."
  type        = string
  default     = "http://app:80"
}

variable "onetimepin_idp_id" {
  description = "Cloudflare Zero Trust One-Time PIN identity provider UUID (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "admin_emails" {
  description = "HOA admin emails allowed through Cloudflare Access One-Time PIN on community.biddestonewoods.us/admin*."
  type        = list(string)
  default     = ["admin@biddestonewoods.us"]
}

variable "alert_emails" {
  description = "Email addresses notified for Tunnel Health, $1 Budget, and R2 free-tier quota alerts (kept in gitignored terraform.tfvars)."
  type        = list(string)
  sensitive   = true
}

variable "board_forward_email" {
  description = "Verified destination address receiving board@biddestonewoods.us (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "admin_forward_email" {
  description = "Verified destination address receiving admin@biddestonewoods.us (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "president_forward_email" {
  description = "Verified destination address receiving president@biddestonewoods.us (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "secretary_forward_email" {
  description = "Verified destination address receiving secretary@biddestonewoods.us (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "treasurer_forward_email" {
  description = "Verified destination address receiving treasurer@biddestonewoods.us (kept in gitignored terraform.tfvars)."
  type        = string
  sensitive   = true
}

variable "r2_backup_bucket_name" {
  description = "Private Cloudflare R2 bucket storing Discourse daily backups."
  type        = string
  default     = "biddestone-discourse-backups"
}

variable "r2_location_hint" {
  description = "Cloudflare R2 bucket location hint."
  type        = string
  default     = "ENAM"
}

variable "r2_storage_alert_gb" {
  description = "R2 storage alert threshold in GB (free tier is 10 GB/month; converted to bytes for Cloudflare's r2_storage billing_usage_alert filter)."
  type        = string
  default     = "8"
}

variable "r2_class_a_alert_limit" {
  description = "R2 Class A operations alert threshold (free tier is 1,000,000/month)."
  type        = string
  default     = "800000"
}

variable "r2_class_b_alert_limit" {
  description = "R2 Class B operations alert threshold (free tier is 10,000,000/month)."
  type        = string
  default     = "8000000"
}

variable "budget_alert_dollars" {
  description = "Monthly USD budget alert threshold across usage-based Cloudflare products."
  type        = string
  default     = "1"
}
