import {
  for_each = var.is_test ? [] : setintersection(["portfolio"], keys(local.workers))

  to = cloudflare_worker.component[each.key]
  id = "${var.account_id}/${each.key}"
}
