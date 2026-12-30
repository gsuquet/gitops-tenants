locals {
  on_buckets = ["basin", "r2"]
  can_make = merge(
    { for place, cluster in local.cluster_of : place => { components = ["workload"], resources = [] } },
    { cloudflare = { components = ["worker"], resources = concat(["artifacts", "d1", "kv", "queues"], local.on_buckets) } },
  )

  opened = { for path, endpoint in local.endpoints : path => endpoint if endpoint.open_to != "nobody" }

  running_names = concat(
    [for path in local.folders.components : "${local.file_name[path]}${local.previews_suffix}"],
    [for path in keys(local.runs) : local.file_name[path]],
  )
  type_names = [for path in local.folders.types : local.file_name[path]]
  addresses  = [for path in local.folders.endpoints : local.file_name[path]]

  mistakes = concat(
    [for path in setsubtract(local.known, keys(local.files)) : "${path}: it cannot be read."],
    [for path in local.stray : "${path}: no file belongs here."],
    [for path, file in local.files : "${path}: metadata.name must be ${local.file_name[path]}, as in its path." if try(file.metadata.name, null) != local.file_name[path]],
    [for path, part in local.parts : "${path}: projects/${part.project}/project.yaml is missing." if !contains(keys(local.projects), part.project)],
    [for name in distinct(local.running_names) : "${name}: two things have this name." if length([for other in local.running_names : other if other == name]) > 1],
    [for name in distinct(local.addresses) : "${name}: two projects have this address." if length([for other in local.addresses : other if other == name]) > 1],
    [for path, part in local.runs : "${path}: platform.yaml has no place ${part.runs}." if part.place == null],
    [for path, part in local.runs : "${path}: ${part.type_file} is missing." if !contains(local.folders.types, part.type_file)],
    [for path, part in local.runs : "${path}: ${part.runs} offers no ${part.type}." if part.place != null && contains(keys(local.types), part.type_file) && part.makes == null],
    [for path, part in local.runs : "${path}: ${part.type} has no size to choose." if part.sized && try(!local.types[part.type_file].sized, false)],
    [for path, part in local.runs : "${path}: its name needs 3 characters at least." if part.runs == "cloudflare" && contains(local.on_buckets, coalesce(part.makes, "nothing")) && length(part.name) < 3],
    [for place in keys(local.cluster_of) : "platform.yaml: the place cloudflare cannot be a cluster." if place == "cloudflare"],
    [for path, part in local.runs : "${path}: ${part.runs} makes no storage yet, so it cannot use ${join(", ", part.uses)}." if contains(keys(local.cluster_of), part.runs) && length(part.uses) > 0],
    [for path, part in local.runs : "${path}: YAML does not read this name as text, so a cluster refuses it." if contains(keys(local.cluster_of), part.runs) && yamldecode("name: ${part.name}").name != part.name],
    [for path, part in local.runs : "${path}: only the type database can have hyperdrive, and only elsewhere." if part.reach != null && (part.type != "database" || part.runs == "cloudflare")],
    [for path, part in local.runs : "${path}: ${part.project} stays at home, so Cloudflare cannot reach it." if part.reach != null && try(local.projects[part.project].privacy, null) == "home"],
    [for path in local.folders.components : "${path}: it can have 45 characters at most." if length(local.file_name[path]) > 45 && try(local.runs[path].runs, "") == "cloudflare"],
    [for path, part in local.runs : "${path}: ${part.project} stays at home, so nothing of it can run on ${part.runs}." if !part.is_retired && try(local.projects[part.project].privacy, null) == "home" && part.place != null && !try(part.place.home, false)],
    [for name in distinct(local.type_names) : "${name}: two types have this name." if length([for other in local.type_names : other if other == name]) > 1],
    flatten([for path, type in local.types : [for place in keys(type.places) : "${path}: platform.yaml has no place ${place}." if !contains(keys(local.platform.places), place)]]),
    flatten([for path, type in local.types : [for place, makes in type.places : "${path}: ${place} makes ${coalesce(join(", ", sort(local.can_make[place][split("/", path)[1]])), "nothing of this kind")}, and no ${coalesce(makes, "other thing")}." if contains(keys(local.can_make), place) && !contains(local.can_make[place][split("/", path)[1]], coalesce(makes, "other thing"))]]),
    [for path, type in local.types : "${path}: it is not offered at its keeper, ${coalesce(type.keeper, "nowhere")}." if type.keeper != null && !contains(keys(type.places), coalesce(type.keeper, "nowhere"))],
    [for path, type in local.types : "${path}: every place has to say what it speaks, or none." if length(distinct([for word in values(type.speaks) : word == null])) > 1],
    [for path, type in local.types : "${path}: it writes what it speaks in two ways." if length(distinct(compact(values(type.speaks)))) != length(distinct([for word in compact(values(type.speaks)) : lower(word)]))],
    [for path, release in local.releases : "${path}: its image needs a version and a digest." if release.name_only == null],
    [for path, release in local.releases : "${path}: ${release.project} has no component ${release.name}." if !contains(local.folders.components, release.component)],
    [for path, release in local.releases : "${path}: ${release.name} runs on ${local.runs[release.component].runs}, which runs no image, so its version comes from its deployment." if try(local.runs[release.component].place, null) != null && !try(local.runs[release.component].place.images == true, false)],
    [for path, release in local.releases : "${path}: it runs ${release.name_only}, but ${release.component} says ${release.named}." if release.name_only != null && release.named != null && release.name_only != release.named],
    [for path, endpoint in local.endpoints : "${path}: ${endpoint.project} has no component ${endpoint.to}." if !contains(local.folders.components, endpoint.component)],
    flatten([for path, part in local.runs : [for used in part.uses : "${path}: ${part.project} has no resource ${used}." if !contains(local.folders.resources, "projects/${part.project}/resources/${used}.yaml")]]),
    [for path, endpoint in local.opened : "${path}: ${endpoint.to} does not answer calls, so no address can lead to it." if try(!local.types[local.parts[endpoint.component].type_file].answers, false)],
    [for path, endpoint in local.opened : "${path}: it is not under ${join(" or ", local.platform.domains)}." if endpoint.domain == null],
    [for path, endpoint in local.opened : "${path}: on a cluster, Cloudflare has a certificate for one name before ${coalesce(endpoint.zone, "a domain")} at most." if try(length(split(".", trimsuffix(endpoint.name, endpoint.zone))) > 2, false) && contains(keys(local.cluster_of), try(local.runs[endpoint.component].runs, ""))],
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
