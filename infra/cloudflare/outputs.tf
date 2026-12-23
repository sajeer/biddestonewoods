output "public_site_url" {
  description = "Public static website URL on Cloudflare Pages."
  value       = "https://${var.domain}"
}

output "pages_subdomain" {
  description = "Cloudflare Pages default subdomain."
  value       = cloudflare_pages_project.public_site.subdomain
}

output "portal_url" {
  description = "Private Discourse resident portal URL."
  value       = "https://${var.portal_subdomain}.${var.domain}"
}

output "tunnel_id" {
  description = "Dedicated Cloudflare Tunnel UUID for biddestone-portal."
  value       = cloudflare_zero_trust_tunnel_cloudflared.portal.id
}

output "access_app_aud" {
  description = "Cloudflare Access AUD tag for community.biddestonewoods.us/admin*."
  value       = cloudflare_zero_trust_access_application.portal_admin.aud
}

output "r2_backup_bucket" {
  description = "Cloudflare R2 bucket storing Discourse daily backups."
  value       = cloudflare_r2_bucket.discourse_backups.name
}
