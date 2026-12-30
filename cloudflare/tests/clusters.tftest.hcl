mock_provider "cloudflare" {}

variables {
  is_test         = true
  account_id      = "0123456789abcdef0123456789abcdef"
  access_policies = { internet-open = "everyone", household-standard = "people", owner-sensitive = "owner" }
  folder          = "../kubernetes/tests/files"
}

override_data {
  target = data.cloudflare_zero_trust_tunnel_cloudflared.cluster["gke-example"]
  values = { id = "tunnel-of-gke" }
}

override_data {
  target = data.cloudflare_zero_trust_tunnel_cloudflared.cluster["talos-example"]
  values = { id = "tunnel-of-talos" }
}

run "an_address_on_a_cluster_leads_to_its_tunnel" {
  assert {
    condition = { for address, record in cloudflare_dns_record.address : address => "${record.type} ${record.content}" } == {
      "diary.example.com" = "CNAME tunnel-of-talos.cfargotunnel.com"
      "example.com"       = "CNAME tunnel-of-talos.cfargotunnel.com"
      "far.example.com"   = "CNAME tunnel-of-gke.cfargotunnel.com"
      "www.example.com"   = "CNAME tunnel-of-talos.cfargotunnel.com"
    }
    error_message = "Each open address must lead to the tunnel of its cluster, and the others to nothing."
  }

  assert {
    condition     = alltrue([for record in cloudflare_dns_record.address : record.proxied])
    error_message = "An address must pass through Cloudflare, where its sign-in is."
  }

  assert {
    condition = { for address, door in cloudflare_zero_trust_access_application.address : address => join(" ", door.policies[*].id) } == {
      "diary.example.com" = "people"
      "example.com"       = "everyone"
      "far.example.com"   = "owner"
      "www.example.com"   = "everyone"
    }
    error_message = "Each open address on a cluster must have the policy of its audience."
  }

  assert {
    condition     = length(cloudflare_workers_custom_domain.address) == 0 && keys(cloudflare_worker.component) == ["edge", "edge-previews"]
    error_message = "A component on a cluster must have no Worker."
  }

  assert {
    condition     = toset(keys(cloudflare_dns_record.address)) == toset(flatten([for route in fileset("../kubernetes/tests/expected", "**/httproute-*.yaml") : yamldecode(file("../kubernetes/tests/expected/${route}")).spec.hostnames]))
    error_message = "The addresses that lead to a tunnel must be those that the job clusters makes a route for."
  }
}
