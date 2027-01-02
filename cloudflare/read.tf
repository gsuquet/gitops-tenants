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
      reach   = try(local.files[path].spec.provider.cloudflare.hyperdrive, null)
    }
  }

  runs = {
    for path in setintersection(keys(local.parts), setunion(local.folders.components, local.folders.resources)) : path => merge(local.parts[path], {
      place      = try(local.platform.places[local.parts[path].runs], null)
      is_retired = local.parts[path].retired != null || can(local.projects[local.parts[path].project].retired)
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

  by_name = {
    components = { for path in setintersection(keys(local.runs), local.folders.components) : local.file_name[path] => local.runs[path]... }
    resources  = { for path in setintersection(keys(local.runs), local.folders.resources) : local.file_name[path] => local.runs[path]... }
    endpoints  = { for path in keys(local.endpoints) : local.file_name[path] => local.endpoints[path]... }
  }
  components = { for name, found in local.by_name.components : name => found[0] if found[0].runs == "cloudflare" }
  storage    = { for name, found in local.by_name.resources : name => found[0] if found[0].runs == "cloudflare" }
  databases  = { for name, resource in local.storage : name => resource if resource.type == "database" }
  buckets    = { for name, resource in local.storage : name => resource if contains(["analytics", "file-storage"], resource.type) }
  queues     = { for name, resource in local.storage : name => resource if resource.type == "queue" }
  caches     = { for name, resource in local.storage : name => resource if resource.type == "cache" }
  analytics  = { for name, resource in local.storage : name => resource if resource.type == "analytics" }
  reached    = { for name, found in local.by_name.resources : name => found[0].reach if found[0].reach != null }
  open = {
    for address, found in local.by_name.endpoints : address => found[0]
    if contains(keys(local.audiences), found[0].open_to) && try(!local.components[found[0].to].is_retired, false)
  }
}
