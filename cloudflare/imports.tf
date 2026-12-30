locals {
  handed_over = {
    workers   = ["atrium", "atrium-previews", "portfolio", "portfolio-previews"]
    databases = ["atrium-index", "atrium-passkeys"]
    addresses = ["gsuquet.com"]
  }
}

import {
  for_each = {
    for name in local.handed_over.workers : name => module.found.workers[name]
    if contains(keys(local.workers), name) && contains(keys(module.found.workers), name)
  }

  to = cloudflare_worker.component[each.key]
  id = "${var.account_id}/${each.value}"
}

import {
  for_each = {
    for name in local.handed_over.databases : name => module.found.databases[name]
    if contains(keys(local.databases), name) && contains(keys(module.found.databases), name)
  }

  to = cloudflare_d1_database.resource[each.key]
  id = "${var.account_id}/${each.value}"
}

import {
  for_each = {
    for address in local.handed_over.addresses : address => module.found.addresses[address]
    if contains(keys(local.attached), address) && contains(keys(module.found.addresses), address)
  }

  to = cloudflare_workers_custom_domain.address[each.key]
  id = "${var.account_id}/${each.value}"
}
