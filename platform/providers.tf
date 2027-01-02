provider "cloudflare" {}

provider "cloudflare" {
  alias     = "token_maker"
  api_token = var.token_maker
}

provider "github" {
  owner = var.github_owner
}
