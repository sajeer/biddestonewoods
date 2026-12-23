# DNS records and Cloudflare Email Routing rules for biddestonewoods.us

# Proxied apex CNAME (CNAME-flattened by Cloudflare) pointing biddestonewoods.us to Cloudflare Pages
resource "cloudflare_dns_record" "apex" {
  zone_id = var.cloudflare_zone_id
  name    = var.domain
  type    = "CNAME"
  content = cloudflare_pages_project.public_site.subdomain
  proxied = true
  ttl     = 1
}

# Proxied www record so the zone-level 301 Redirect Rule matches www.biddestonewoods.us
resource "cloudflare_dns_record" "www" {
  zone_id = var.cloudflare_zone_id
  name    = "www.${var.domain}"
  type    = "CNAME"
  content = var.domain
  proxied = true
  ttl     = 1
}

# Proxied CNAME pointing community.biddestonewoods.us to the dedicated Cloudflare Tunnel
resource "cloudflare_dns_record" "portal" {
  zone_id = var.cloudflare_zone_id
  name    = "${var.portal_subdomain}.${var.domain}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.portal.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
}

# Inbound Email Routing: board@biddestonewoods.us -> HOA leadership destination
resource "cloudflare_email_routing_rule" "board" {
  zone_id  = var.cloudflare_zone_id
  name     = "HOA Board forwarding"
  enabled  = true
  priority = 0

  matchers = [
    {
      type  = "literal"
      field = "to"
      value = "board@${var.domain}"
    }
  ]

  actions = [
    {
      type  = "forward"
      value = [var.board_forward_email]
    }
  ]
}

# Inbound Email Routing: admin@biddestonewoods.us -> portal admin destination
resource "cloudflare_email_routing_rule" "admin" {
  zone_id  = var.cloudflare_zone_id
  name     = "Portal admin forwarding"
  enabled  = true
  priority = 0

  matchers = [
    {
      type  = "literal"
      field = "to"
      value = "admin@${var.domain}"
    }
  ]

  actions = [
    {
      type  = "forward"
      value = [var.admin_forward_email]
    }
  ]
}

# Inbound Email Routing: president@biddestonewoods.us -> HOA President
resource "cloudflare_email_routing_rule" "president" {
  zone_id  = var.cloudflare_zone_id
  name     = "HOA President forwarding"
  enabled  = true
  priority = 0

  matchers = [
    {
      type  = "literal"
      field = "to"
      value = "president@${var.domain}"
    }
  ]

  actions = [
    {
      type  = "forward"
      value = [var.president_forward_email]
    }
  ]
}

# Inbound Email Routing: secretary@biddestonewoods.us -> HOA Secretary
resource "cloudflare_email_routing_rule" "secretary" {
  zone_id  = var.cloudflare_zone_id
  name     = "HOA Secretary forwarding"
  enabled  = true
  priority = 0

  matchers = [
    {
      type  = "literal"
      field = "to"
      value = "secretary@${var.domain}"
    }
  ]

  actions = [
    {
      type  = "forward"
      value = [var.secretary_forward_email]
    }
  ]
}

# Inbound Email Routing: treasurer@biddestonewoods.us -> HOA Treasurer
resource "cloudflare_email_routing_rule" "treasurer" {
  zone_id  = var.cloudflare_zone_id
  name     = "HOA Treasurer forwarding"
  enabled  = true
  priority = 0

  matchers = [
    {
      type  = "literal"
      field = "to"
      value = "treasurer@${var.domain}"
    }
  ]

  actions = [
    {
      type  = "forward"
      value = [var.treasurer_forward_email]
    }
  ]
}
