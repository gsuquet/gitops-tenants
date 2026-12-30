import {
  for_each = { for name in keys(local.workers) : name => module.found.workers[name] if contains(keys(module.found.workers), name) }

  to = cloudflare_worker.component[each.key]
  id = "${var.account_id}/${each.value}"
}

import {
  for_each = { for name in keys(local.databases) : name => module.found.databases[name] if contains(keys(module.found.databases), name) }

  to = cloudflare_d1_database.resource[each.key]
  id = "${var.account_id}/${each.value}"
}

import {
  for_each = { for address in keys(local.live) : address => module.found.addresses[address].id }

  to = cloudflare_workers_custom_domain.address[each.key]
  id = "${var.account_id}/${each.value}"
}
