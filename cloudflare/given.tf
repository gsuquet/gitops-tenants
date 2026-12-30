locals {
  made_ids = {
    d1           = { for name, database in cloudflare_d1_database.resource : name => database.uuid }
    hyperdrive   = { for name, connection in cloudflare_hyperdrive_config.resource : name => connection.id }
    kv_namespace = { for name, cache in cloudflare_workers_kv_namespace.resource : name => cache.id }
    pipelines    = { for name, stream in cloudflare_pipeline_stream.resource : name => stream.id }
  }
  bindable = merge(local.made_ids, {
    artifacts = { for name, resource in local.storage : name => name if resource.makes == "artifacts" }
    queue     = { for name in keys(local.queues) : name => name }
    r2_bucket = { for name in keys(local.buckets) : name => name }
  })

  open_to_components = [for endpoint in values(local.endpoints) : endpoint.to if contains(["internet", "projects"], endpoint.open_to)]

  given = {
    for name, component in local.components : name => merge(
      { for kind, ids in local.bindable : kind => [for name, id in ids : id if contains(component.uses, name)] },
      { for kind in ["durable_object_namespace", "workflow"] : kind => [for other, neighbour in local.components : other if neighbour.project == component.project] },
      { service = [for other, neighbour in local.components : other if neighbour.project == component.project || contains(local.open_to_components, other)] },
    )
  }
}
