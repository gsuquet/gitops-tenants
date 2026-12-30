locals {
  previews_suffix = "-previews"

  folders = {
    platform   = fileset(var.folder, "platform.yaml")
    people     = fileset(var.folder, "people/*.yaml")
    groups     = fileset(var.folder, "groups/*.yaml")
    projects   = fileset(var.folder, "projects/*/project.yaml")
    components = fileset(var.folder, "projects/*/components/*.yaml")
    resources  = fileset(var.folder, "projects/*/resources/*.yaml")
    endpoints  = fileset(var.folder, "projects/*/endpoints/*.yaml")
  }
  known = setunion(values(local.folders)...)
  stray = setsubtract(fileset(var.folder, "{people,groups,projects}/**"), local.known)

  files     = { for path in local.known : path => yamldecode(file("${var.folder}/${path}")) }
  file_name = { for path in local.known : path => basename(path) == "project.yaml" ? basename(dirname(path)) : trimsuffix(basename(path), ".yaml") }

  platform = local.files["platform.yaml"].spec
  projects = { for path in local.folders.projects : local.file_name[path] => local.files[path].spec }

  parts = {
    for path in setunion(local.folders.components, local.folders.resources, local.folders.endpoints) : path => {
      name    = local.file_name[path]
      project = split("/", path)[1]
      spec    = local.files[path].spec
    }
  }

  runs = {
    for path in setunion(local.folders.components, local.folders.resources) : path => merge(local.parts[path], {
      place      = try(local.platform.places[local.parts[path].spec.runs], null)
      is_retired = can(local.parts[path].spec.retired) || can(local.projects[local.parts[path].project].retired)
      until      = try(substr(try(local.parts[path].spec.retired.until, local.projects[local.parts[path].project].retired.until), 0, 10), null)
    })
  }

  endpoints = {
    for path in local.folders.endpoints : path => merge(local.parts[path], {
      component = "projects/${local.parts[path].project}/components/${local.parts[path].spec.to}.yaml"
      domain    = try([for domain in local.platform.domains : domain if local.parts[path].name == domain || endswith(local.parts[path].name, ".${domain}")][0], null)
      is_kept = anytrue(concat(
        [for domain in local.platform.domains : local.parts[path].name == "home.${domain}"],
        [for kept in try(local.platform.reserved, []) : local.parts[path].name == kept || endswith(local.parts[path].name, ".${kept}")],
      ))
      others_above = [for other in local.folders.endpoints : local.parts[other].name if !contains(local.platform.domains, local.parts[other].name) && local.parts[other].project != local.parts[path].project && endswith(local.parts[path].name, ".${local.parts[other].name}")]
      privacy      = try(local.projects[local.parts[path].project].privacy, null)
    })
  }

  open = { for path, endpoint in local.endpoints : path => endpoint if endpoint.spec.openTo != "nobody" }

  running_names = concat(
    [for path in local.folders.components : "${local.file_name[path]}${local.previews_suffix}"],
    [for path in keys(local.runs) : local.file_name[path]],
  )
  addresses = [for path in local.folders.endpoints : local.file_name[path]]

  mistakes = concat(
    [for path in local.stray : "${path}: no file belongs here."],
    [for path, file in local.files : "${path}: metadata.name must be ${local.file_name[path]}, as in its path." if file.metadata.name != local.file_name[path]],
    [for path, part in local.parts : "${path}: projects/${part.project}/project.yaml is missing." if !contains(keys(local.projects), part.project)],
    [for name in distinct(local.running_names) : "${name}: two things have this name." if length([for other in local.running_names : other if other == name]) > 1],
    [for name in distinct(local.addresses) : "${name}: two projects have this address." if length([for other in local.addresses : other if other == name]) > 1],
    [for path, part in local.runs : "${path}: platform.yaml has no place ${part.spec.runs}." if part.place == null],
    [for path, part in local.runs : "${path}: ${part.spec.runs} offers no ${part.spec.type}." if part.place != null && !part.is_retired && !contains(keys(try(part.place.offers, {})), part.spec.type)],
    [for path, part in local.runs : "${path}: ${part.project} stays at home, so nothing of it can run on ${part.spec.runs}." if !part.is_retired && try(local.projects[part.project].privacy, null) == "home" && part.place != null && !try(part.place.home, false)],
    [for path, endpoint in local.endpoints : "${path}: ${endpoint.project} has no component ${endpoint.spec.to}." if !contains(local.folders.components, endpoint.component)],
    [for path, endpoint in local.open : "${path}: ${endpoint.spec.to} does not answer calls, so no address can lead to it." if try(!contains(["service", "web-app"], local.files[endpoint.component].spec.type), false)],
    [for path, endpoint in local.open : "${path}: it is not under ${join(" or ", local.platform.domains)}." if endpoint.domain == null],
    [for path, endpoint in local.open : "${path}: the platform keeps this address for itself." if endpoint.is_kept],
    [for path, endpoint in local.open : "${path}: ${endpoint.others_above[0]} belongs to another project." if length(endpoint.others_above) > 0],
    [for path, endpoint in local.open : "${path}: ${endpoint.project} is not public, so it cannot open to the internet." if endpoint.spec.openTo == "internet" && endpoint.privacy != "public"],
    [for path, endpoint in local.open : "${path}: ${endpoint.project} stays at home, so nobody can sign in to it." if endpoint.spec.openTo == "sign-in" && endpoint.privacy == "home"],
  )
}
