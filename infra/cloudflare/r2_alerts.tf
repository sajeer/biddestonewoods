# Cloudflare R2 daily Discourse backup bucket + Tunnel Health & Free-Tier Quota Alerts

resource "cloudflare_r2_bucket" "discourse_backups" {
  account_id    = var.cloudflare_account_id
  name          = var.r2_backup_bucket_name
  location      = var.r2_location_hint
  storage_class = "Standard"
}

resource "cloudflare_notification_policy" "tunnel_health" {
  account_id  = var.cloudflare_account_id
  name        = "Biddestone Portal Tunnel Health"
  description = "Alert when ${var.tunnel_name} tunnel status changes"
  alert_type  = "tunnel_health_event"
  enabled     = true

  filters = {
    tunnel_id = [cloudflare_zero_trust_tunnel_cloudflared.portal.id]
  }

  mechanisms = {
    email = [for email in var.admin_emails : { id = email }]
  }
}

resource "cloudflare_notification_policy" "free_tier_budget" {
  account_id  = var.cloudflare_account_id
  name        = "Cloudflare Free Tier Guard (${format("$%s", var.budget_alert_dollars)} Budget Alert)"
  description = "Immediate alert if usage-based charges (including R2) reach ${format("$%s", var.budget_alert_dollars)} in a billing cycle"
  alert_type  = "billing_budget_alert"
  enabled     = true

  filters = {
    total_spend_dollars = [var.budget_alert_dollars]
  }

  mechanisms = {
    email = [for email in var.alert_emails : { id = email }]
  }
}

resource "cloudflare_notification_policy" "r2_storage_quota" {
  account_id  = var.cloudflare_account_id
  name        = "R2 Free Tier Storage Alert (${var.r2_storage_alert_gb} GB of 10 GB)"
  description = "Alert before hitting Cloudflare R2 10 GB/month free storage limit"
  alert_type  = "billing_usage_alert"
  enabled     = true

  filters = {
    product = ["r2_storage"]
    # Cloudflare's billing_usage_alert evaluates r2_storage limits in bytes, not GB.
    limit = [format("%.0f", tonumber(var.r2_storage_alert_gb) * 1000000000)]
  }

  mechanisms = {
    email = [for email in var.alert_emails : { id = email }]
  }
}

resource "cloudflare_notification_policy" "r2_class_a_quota" {
  account_id  = var.cloudflare_account_id
  name        = "R2 Free Tier Class A Ops Alert (800K of 1M)"
  description = "Alert at 80% of R2 1M/month free Class A write operations"
  alert_type  = "billing_usage_alert"
  enabled     = true

  filters = {
    product = ["r2_class_a_operations"]
    limit   = [var.r2_class_a_alert_limit]
  }

  mechanisms = {
    email = [for email in var.alert_emails : { id = email }]
  }
}

resource "cloudflare_notification_policy" "r2_class_b_quota" {
  account_id  = var.cloudflare_account_id
  name        = "R2 Free Tier Class B Ops Alert (8M of 10M)"
  description = "Alert at 80% of R2 10M/month free Class B read operations"
  alert_type  = "billing_usage_alert"
  enabled     = true

  filters = {
    product = ["r2_class_b_operations"]
    limit   = [var.r2_class_b_alert_limit]
  }

  mechanisms = {
    email = [for email in var.alert_emails : { id = email }]
  }
}
