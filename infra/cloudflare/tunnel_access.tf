# Dedicated Cloudflare Tunnel (biddestone-portal) + Cloudflare Access One-Time PIN on /admin*

resource "cloudflare_zero_trust_tunnel_cloudflared" "portal" {
  account_id = var.cloudflare_account_id
  name       = var.tunnel_name
  config_src = "cloudflare"
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "portal" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.portal.id

  config = {
    ingress = [
      {
        hostname = "${var.portal_subdomain}.${var.domain}"
        service  = var.tunnel_origin_service
      },
      {
        service = "http_status:404"
      }
    ]
    warp_routing = {
      enabled = false
    }
  }
}

# Edge gate protecting ONLY community.biddestonewoods.us/admin* via One-Time PIN
resource "cloudflare_zero_trust_access_application" "portal_admin" {
  account_id                = var.cloudflare_account_id
  name                      = "Biddestone Woods Portal Admin"
  type                      = "self_hosted"
  domain                    = "${var.portal_subdomain}.${var.domain}/admin*"
  session_duration          = "24h"
  allowed_idps              = [var.onetimepin_idp_id]
  auto_redirect_to_identity = false
  app_launcher_visible      = true

  policies = [
    {
      name       = "HOA Portal Admins"
      decision   = "allow"
      precedence = 1
      include = [
        for email in var.admin_emails : {
          email = {
            email = email
          }
        }
      ]
    }
  ]
}
