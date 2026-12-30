import {
  for_each = setintersection(["portfolio"], keys(local.components))

  to = cloudflare_worker.component[each.key]
  id = "${var.account_id}/${each.key}"
}
