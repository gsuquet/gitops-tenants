locals {
  passwords      = { for name in keys(local.reached) : name => try(tostring(jsondecode(var.database_passwords)[name]), "") }
  with_password  = { for name, reach in local.reached : name => reach if nonsensitive(local.passwords[name] != "") }
  with_token     = { for name, resource in local.analytics : name => resource if nonsensitive(var.catalog_token != "") }
  without_secret = sort(setunion(setsubtract(keys(local.reached), keys(local.with_password)), setsubtract(keys(local.analytics), keys(local.with_token))))
}
