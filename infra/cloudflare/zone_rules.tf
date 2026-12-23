# Zone TLS settings, www -> apex 301 Redirect Rule, and Discourse compatibility Configuration Rule

resource "cloudflare_zone_setting" "ssl_automatic_mode" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "ssl_automatic_mode"
  value      = "custom"
}

resource "cloudflare_zone_setting" "ssl" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "ssl"
  value      = "strict"

  depends_on = [cloudflare_zone_setting.ssl_automatic_mode]
}

resource "cloudflare_zone_setting" "always_use_https" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "always_use_https"
  value      = "on"
}

# Redirect https://www.biddestonewoods.us/* -> https://biddestonewoods.us/* (301)
resource "cloudflare_ruleset" "www_redirect" {
  zone_id     = var.cloudflare_zone_id
  name        = "default"
  description = "Redirect rules for ${var.domain}"
  kind        = "zone"
  phase       = "http_request_dynamic_redirect"

  rules = [
    {
      action      = "redirect"
      description = "www to apex"
      enabled     = true
      expression  = "(http.host eq \"www.${var.domain}\")"
      action_parameters = {
        from_value = {
          status_code           = 301
          preserve_query_string = true
          target_url = {
            expression = "concat(\"https://${var.domain}\", http.request.uri.path)"
          }
        }
      }
    }
  ]
}

# Discourse compatibility: disable Rocket Loader and Email Obfuscation on community.biddestonewoods.us
resource "cloudflare_ruleset" "discourse_config" {
  zone_id     = var.cloudflare_zone_id
  name        = "default"
  description = "Discourse compatibility rules"
  kind        = "zone"
  phase       = "http_config_settings"

  rules = [
    {
      action      = "set_config"
      description = "Disable Rocket Loader and Email Obfuscation for Discourse"
      enabled     = true
      expression  = "(http.host eq \"${var.portal_subdomain}.${var.domain}\")"
      action_parameters = {
        rocket_loader     = false
        email_obfuscation = false
      }
    }
  ]
}
