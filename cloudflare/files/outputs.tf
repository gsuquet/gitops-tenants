output "mistakes" {
  description = "What is wrong in the files, one line for each mistake"
  value       = local.mistakes
}

output "previews_suffix" {
  description = "End of the name of what holds the previews of a component"
  value       = local.previews_suffix
}

output "components" {
  description = "Components, keyed by name"
  value = {
    for name, paths in { for path in local.folders.components : local.file_name[path] => path... } : name => {
      runs    = local.runs[paths[0]].spec.runs
      retired = local.runs[paths[0]].is_retired
      until   = local.runs[paths[0]].until
    }
  }
}

output "endpoints" {
  description = "Addresses of the platform, keyed by name"
  value = {
    for name, paths in { for path in local.folders.endpoints : local.file_name[path] => path... } : name => {
      to      = local.endpoints[paths[0]].spec.to
      open_to = local.endpoints[paths[0]].spec.openTo
      domain  = local.endpoints[paths[0]].domain
    }
  }
}

output "kept" {
  description = "Components and resources that hold a Worker or data, keyed by kind and name, with the day from which their file may go"
  value = {
    for name, paths in { for path in keys(local.runs) : "${split("/", path)[2]}/${local.file_name[path]}" => path... } : name => {
      path  = paths[0]
      runs  = local.runs[paths[0]].spec.runs
      until = local.runs[paths[0]].until
    }
  }
}
