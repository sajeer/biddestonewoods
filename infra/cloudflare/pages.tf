# Cloudflare Pages project and custom domain for the public Hugo site (biddestonewoods.us)

resource "cloudflare_pages_project" "public_site" {
  account_id        = var.cloudflare_account_id
  name              = var.pages_project_name
  production_branch = "main"

  source = {
    type = "github"
    config = {
      owner                          = var.github_owner
      repo_name                      = var.github_repo
      production_branch              = "main"
      production_deployments_enabled = true
      pr_comments_enabled            = true
      preview_deployment_setting     = "all"
      preview_branch_includes        = ["*"]
      path_includes                  = ["*"]
    }
  }

  build_config = {
    build_command   = "hugo --minify --source site"
    destination_dir = "site/public"
    root_dir        = ""
  }

  deployment_configs = {
    production = {
      env_vars = {
        HUGO_VERSION = {
          type  = "plain_text"
          value = var.hugo_version
        }
      }
    }
    preview = {
      env_vars = {
        HUGO_VERSION = {
          type  = "plain_text"
          value = var.hugo_version
        }
      }
    }
  }
}

resource "cloudflare_pages_domain" "apex" {
  account_id   = var.cloudflare_account_id
  project_name = cloudflare_pages_project.public_site.name
  name         = var.domain
}
