locals {
  opened = { for path, endpoint in local.endpoints : path => endpoint if endpoint.open_to != "nobody" }

  running_names = concat(
    [for path in local.folders.components : "${local.file_name[path]}${local.previews_suffix}"],
    [for path in keys(local.runs) : local.file_name[path]],
  )
  addresses = [for path in local.folders.endpoints : local.file_name[path]]

  mistakes = concat(
    [for path in setsubtract(local.known, keys(local.files)) : "${path}: it cannot be read."],
    [for path in local.stray : "${path}: no file belongs here."],
    [for path, file in local.files : "${path}: metadata.name must be ${local.file_name[path]}, as in its path." if try(file.metadata.name, null) != local.file_name[path]],
    [for path, part in local.parts : "${path}: projects/${part.project}/project.yaml is missing." if !contains(keys(local.projects), part.project)],
    [for name in distinct(local.running_names) : "${name}: two things have this name." if length([for other in local.running_names : other if other == name]) > 1],
    [for name in distinct(local.addresses) : "${name}: two projects have this address." if length([for other in local.addresses : other if other == name]) > 1],
    [for path, part in local.runs : "${path}: platform.yaml has no place ${part.runs}." if part.place == null],
    [for path, part in local.runs : "${path}: ${part.runs} offers no ${part.type}." if part.place != null && !part.is_retired && !contains(keys(try(part.place.offers, {})), part.type)],
    [for path, part in local.runs : "${path}: Terraform makes no ${part.type} on ${part.runs} yet." if part.runs == "cloudflare" && part.type == "event-stream"],
    [for path, part in local.runs : "${path}: its name needs 3 characters at least." if part.runs == "cloudflare" && contains(["analytics", "file-storage"], part.type) && length(part.name) < 3],
    [for path, part in local.runs : "${path}: only a database that runs elsewhere can have hyperdrive." if part.reach != null && (part.type != "database" || part.runs == "cloudflare")],
    [for path, part in local.runs : "${path}: ${part.project} stays at home, so Cloudflare cannot reach it." if part.reach != null && try(local.projects[part.project].privacy, null) == "home"],
    [for path in local.folders.components : "${path}: it can have 45 characters at most." if length(local.file_name[path]) > 45 && try(local.runs[path].runs, "") == "cloudflare"],
    [for path, part in local.runs : "${path}: ${part.project} stays at home, so nothing of it can run on ${part.runs}." if !part.is_retired && try(local.projects[part.project].privacy, null) == "home" && part.place != null && !try(part.place.home, false)],
    [for path, endpoint in local.endpoints : "${path}: ${endpoint.project} has no component ${endpoint.to}." if !contains(local.folders.components, endpoint.component)],
    flatten([for path, part in local.runs : [for used in part.uses : "${path}: ${part.project} has no resource ${used}." if !contains(local.folders.resources, "projects/${part.project}/resources/${used}.yaml")]]),
    [for path, endpoint in local.opened : "${path}: ${endpoint.to} does not answer calls, so no address can lead to it." if try(!contains(["service", "web-app"], local.parts[endpoint.component].type), false)],
    [for path, endpoint in local.opened : "${path}: it is not under ${join(" or ", local.platform.domains)}." if endpoint.domain == null],
    [for path, endpoint in local.opened : "${path}: the platform keeps this address for itself." if endpoint.is_kept],
    [for path, endpoint in local.opened : "${path}: ${endpoint.project} is not public, so it cannot open to the internet." if endpoint.open_to == "internet" && endpoint.privacy != "public"],
    [for path, endpoint in local.opened : "${path}: ${endpoint.project} stays at home, so nobody can sign in to it." if endpoint.open_to == "sign-in" && endpoint.privacy == "home"],
  )
}

resource "terraform_data" "files" {
  lifecycle {
    precondition {
      condition     = length(local.mistakes) == 0
      error_message = join("\n", local.mistakes)
    }
  }
}
