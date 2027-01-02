locals {
  previews_suffix = "-previews"

  folders = {
    platform   = fileset(var.folder, "platform.yaml")
    people     = fileset(var.folder, "people/*.yaml")
    groups     = fileset(var.folder, "groups/*.yaml")
    types      = fileset(var.folder, "types/{components,resources}/*.yaml")
    projects   = fileset(var.folder, "projects/*/project.yaml")
    components = fileset(var.folder, "projects/*/components/*.yaml")
    resources  = fileset(var.folder, "projects/*/resources/*.yaml")
    endpoints  = fileset(var.folder, "projects/*/endpoints/*.yaml")
    releases   = fileset(var.folder, "projects/*/releases/*.yaml")
  }
  known = setunion(values(local.folders)...)
  stray = setsubtract(fileset(var.folder, "{people,groups,projects,types}/**"), local.known)

  read      = { for path in local.known : path => try(yamldecode(file("${var.folder}/${path}")), null) }
  files     = { for path, file in local.read : path => file if can(keys(file.spec)) }
  file_name = { for path in local.known : path => basename(path) == "project.yaml" ? basename(dirname(path)) : trimsuffix(basename(path), ".yaml") }

  platform = {
    domains  = try(local.files["platform.yaml"].spec.domains, [])
    reserved = try(local.files["platform.yaml"].spec.reserved, [])
    places   = try(local.files["platform.yaml"].spec.places, {})
  }
  projects = { for path in local.folders.projects : local.file_name[path] => local.files[path].spec if contains(keys(local.files), path) }

  types = {
    for path in setintersection(keys(local.files), local.folders.types) : path => {
      name    = local.file_name[path]
      answers = try(local.files[path].spec.answers == true, false)
      sized   = can(local.files[path].spec.settings.gigabytes)
      places  = try({ for place, offer in local.files[path].spec.places : place => try(coalesce(tostring(offer.makes)), "") }, {})
      speaks  = try({ for place, offer in local.files[path].spec.places : place => try(tostring(offer.speaks), null) }, {})
      keeper  = try(tostring(local.files[path].spec.keeper), null)
    }
  }

  parts = {
    for path in setintersection(keys(local.files), setunion(local.folders.components, local.folders.resources, local.folders.endpoints, local.folders.releases)) : path => {
      name      = local.file_name[path]
      project   = split("/", path)[1]
      runs      = try(local.files[path].spec.runs, "")
      type      = try(coalesce(tostring(local.files[path].spec.type)), "")
      to        = try(local.files[path].spec.to, "")
      open_to   = try(local.files[path].spec.openTo, "nobody")
      retired   = try(local.files[path].spec.retired, null)
      uses      = try(tolist(local.files[path].spec.uses), [])
      sized     = can(local.files[path].spec.gigabytes)
      image     = try(tostring(local.files[path].spec.image), null)
      reach     = try(local.files[path].spec.provider.cloudflare.hyperdrive, null)
      type_file = "types/${split("/", path)[2]}/${try(coalesce(tostring(local.files[path].spec.type)), "")}.yaml"
    }
  }

  runs = {
    for path in setintersection(keys(local.parts), setunion(local.folders.components, local.folders.resources)) : path => merge(local.parts[path], {
      place      = try(local.platform.places[local.parts[path].runs], null)
      makes      = try(local.types[local.parts[path].type_file].places[local.parts[path].runs], null)
      is_retired = local.parts[path].retired != null || can(local.projects[local.parts[path].project].retired)
    })
  }

  endpoints = {
    for path in setintersection(keys(local.parts), local.folders.endpoints) : path => merge(local.parts[path], {
      component = "projects/${local.parts[path].project}/components/${local.parts[path].to}.yaml"
      domain    = try([for domain in local.longest_first : domain if local.parts[path].name == domain || endswith(local.parts[path].name, ".${domain}")][0], null)
      zone      = try(reverse([for domain in local.longest_first : domain if local.parts[path].name == domain || endswith(local.parts[path].name, ".${domain}")])[0], null)
      is_kept   = contains(local.kept_addresses, local.parts[path].name) || anytrue([for kept in local.kept_addresses : endswith(local.parts[path].name, ".${kept}") if !contains(local.shared_addresses, kept) && !anytrue([for domain in local.platform.domains : endswith(domain, ".${kept}")])])
      privacy   = try(local.projects[local.parts[path].project].privacy, null)
    })
  }

  releases = {
    for path in setintersection(keys(local.parts), local.folders.releases) : path => merge(local.parts[path], {
      component = "projects/${local.parts[path].project}/components/${local.parts[path].name}.yaml"
      name_only = try(regex("^(.+):[^:/@]+@[^@]+$", local.parts[path].image)[0], null)
      named     = try(replace(local.parts["projects/${local.parts[path].project}/components/${local.parts[path].name}.yaml"].image, "/(:[^:/@]+)?(@.+)?$/", ""), null)
    })
  }

  cluster_of = { for name, place in local.platform.places : name => place.cluster if can(coalesce(place.cluster)) }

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
  databases  = { for name, resource in local.storage : name => resource if resource.makes == "d1" }
  buckets    = { for name, resource in local.storage : name => resource if contains(local.on_buckets, resource.makes) }
  queues     = { for name, resource in local.storage : name => resource if resource.makes == "queues" }
  caches     = { for name, resource in local.storage : name => resource if resource.makes == "kv" }
  analytics  = { for name, resource in local.storage : name => resource if resource.makes == "basin" }
  reached    = { for name, found in local.by_name.resources : name => found[0].reach if found[0].reach != null }

  clusters = merge(
    { for name, component in local.components : name => null if !component.is_retired },
    { for release in values(local.releases) : release.name => local.cluster_of[local.runs[release.component].runs] if try(contains(keys(local.cluster_of), local.runs[release.component].runs) && !local.runs[release.component].is_retired, false) },
  )
  open = {
    for address, found in local.by_name.endpoints : address => merge(found[0], { cluster = local.clusters[found[0].to] })
    if contains(keys(local.audiences), found[0].open_to) && contains(keys(local.clusters), found[0].to)
  }
}
