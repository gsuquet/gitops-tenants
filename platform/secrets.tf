locals {
  passwords      = { for name in keys(local.reached) : name => try(coalesce(tostring(jsondecode(var.database_passwords)[name])), "") }
  with_password  = { for name, reach in local.reached : name => reach if nonsensitive(local.passwords[name] != "") }
  with_token     = { for name, resource in local.analytics : name => resource if nonsensitive(var.catalog_token != "") }
  wants_secret   = [for name in concat(keys(local.reached), keys(local.analytics)) : name if !local.by_name.resources[name][0].is_retired]
  without_secret = sort(setsubtract(local.wants_secret, concat(keys(local.with_password), keys(local.with_token))))
}
