module "before" {
  source = "../files"

  folder = var.before
}

module "after" {
  source = "../files"

  folder = var.after
}

locals {
  gone  = { for name, part in module.before.kept : name => part if !contains(keys(module.after.kept), name) }
  moved = { for name, part in module.before.kept : name => part if part.runs != "" && try(module.after.kept[name].runs, part.runs) != part.runs }

  mistakes = concat(
    [for name, part in local.gone : "${part.path}: mark it as retired instead of deleting it, so that nothing is lost by accident." if part.until == null],
    [for name, part in local.gone : "${part.path}: it is kept until ${part.until}." if part.until != null && !try(tonumber(replace(part.until, "-", "")) < tonumber(replace(var.today, "-", "")), false)],
    [for name, part in local.moved : "${part.path}: it cannot move from ${part.runs} to another place. Make a new one there, and retire this one."],
  )
}
