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

  read      = { for path in local.known : path => try(yamldecode(file("${var.folder}/${path}")), null) }
  files     = { for path, file in local.read : path => file if can(keys(file.spec)) }
  file_name = { for path in local.known : path => basename(path) == "project.yaml" ? basename(dirname(path)) : trimsuffix(basename(path), ".yaml") }

  platform = {
    domains  = try(local.files["platform.yaml"].spec.domains, [])
    reserved = try(local.files["platform.yaml"].spec.reserved, [])
    places   = try(local.files["platform.yaml"].spec.places, {})
  }
  projects = { for path in local.folders.projects : local.file_name[path] => local.files[path].spec if contains(keys(local.files), path) }

  parts = {
    for path in setintersection(keys(local.files), setunion(local.folders.components, local.folders.resources, local.folders.endpoints)) : path => {
      name    = local.file_name[path]
      project = split("/", path)[1]
      runs    = try(local.files[path].spec.runs, "")
      type    = try(local.files[path].spec.type, "")
      to      = try(local.files[path].spec.to, "")
      open_to = try(local.files[path].spec.openTo, "nobody")
      retired = try(local.files[path].spec.retired, null)
      uses    = try(tolist(local.files[path].spec.uses), [])
    }
  }

  runs = {
    for path in setintersection(keys(local.parts), setunion(local.folders.components, local.folders.resources)) : path => merge(local.parts[path], {
      place      = try(local.platform.places[local.parts[path].runs], null)
      is_retired = local.parts[path].retired != null || can(local.projects[local.parts[path].project].retired)
      until      = try(substr(try(local.parts[path].retired.until, local.projects[local.parts[path].project].retired.until), 0, 10), null)
    })
  }

  endpoints = {
    for path in setintersection(keys(local.parts), local.folders.endpoints) : path => merge(local.parts[path], {
      component = "projects/${local.parts[path].project}/components/${local.parts[path].to}.yaml"
      domain    = try([for domain in local.longest_first : domain if local.parts[path].name == domain || endswith(local.parts[path].name, ".${domain}")][0], null)
      is_kept   = contains(local.kept_addresses, local.parts[path].name) || anytrue([for kept in local.kept_addresses : endswith(local.parts[path].name, ".${kept}") if !contains(local.shared_addresses, kept) && !anytrue([for domain in local.platform.domains : endswith(domain, ".${kept}")])])
      privacy   = try(local.projects[local.parts[path].project].privacy, null)
    })
  }

  longest_first    = [for domain in reverse(sort([for domain in local.platform.domains : format("%03d %s", length(domain), domain)])) : substr(domain, 4, -1)]
  shared_addresses = concat(local.platform.domains, local.home_addresses)
  home_addresses   = [for domain in local.platform.domains : "home.${domain}"]
  kept_addresses   = concat(local.home_addresses, local.platform.reserved)

  open = { for path, endpoint in local.endpoints : path => endpoint if endpoint.open_to != "nobody" }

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
    [for path, part in local.runs : "${path}: ${part.project} stays at home, so nothing of it can run on ${part.runs}." if !part.is_retired && try(local.projects[part.project].privacy, null) == "home" && part.place != null && !try(part.place.home, false)],
    [for path, endpoint in local.endpoints : "${path}: ${endpoint.project} has no component ${endpoint.to}." if !contains(local.folders.components, endpoint.component)],
    flatten([for path, part in local.runs : [for used in part.uses : "${path}: ${part.project} has no resource ${used}." if !contains(local.folders.resources, "projects/${part.project}/resources/${used}.yaml")]]),
    [for path, endpoint in local.open : "${path}: ${endpoint.to} does not answer calls, so no address can lead to it." if try(!contains(["service", "web-app"], local.parts[endpoint.component].type), false)],
    [for path, endpoint in local.open : "${path}: it is not under ${join(" or ", local.platform.domains)}." if endpoint.domain == null],
    [for path, endpoint in local.open : "${path}: the platform keeps this address for itself." if endpoint.is_kept],
    [for path, endpoint in local.open : "${path}: ${endpoint.project} is not public, so it cannot open to the internet." if endpoint.open_to == "internet" && endpoint.privacy != "public"],
    [for path, endpoint in local.open : "${path}: ${endpoint.project} stays at home, so nobody can sign in to it." if endpoint.open_to == "sign-in" && endpoint.privacy == "home"],
  )
}
