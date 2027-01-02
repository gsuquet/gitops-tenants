<picture>
  <source srcset="assets/logo/gitops-tenants-dark.svg" media="(prefers-color-scheme: dark)">
  <img src="assets/logo/gitops-tenants-light.svg" alt="The gitops-tenants logo: a shared building with one window lit" width="96" height="96">
</picture>

# gitops-tenants

<https://github.com/gsuquet/gitops-tenants>, owned by [Gabriel Suquet](https://github.com/gsuquet).

## Project description

With gitops-tenants you can deploy the components of a project to a cluster through pull requests. After a merge to
`main`, a job writes the manifests of every cluster to the branch `clusters`, and the Argo CD of each cluster follows that
branch. The folder `clusters/<cluster>/<project>/<component>/` there goes to the namespace `<project>-<component>`.
Infra calls the project a tenant, and its components the projects of that tenant.

`platform.yaml`, `types/`, `people/` and `projects/` describe the platform and its projects. They say what is wanted, and no
tool's settings. The OpenTofu configuration in [`cloudflare/`](cloudflare/) reads them to make the
Workers, the storage, the addresses and the sign-in on Cloudflare. The code of a component comes from its own repository. You can write these files by hand, or with
[`gsuquet/atrium`](https://github.com/gsuquet/atrium): the platform works without it. No cluster reads them.

The job makes the manifests of a component from [its file and its release](#put-a-component-online-on-a-cluster). What
that cannot say yet, such as a volume, is written by hand as manifests in `clusters/` on `main`, and the job copies them
as they are.

## Who this project is for

This project is intended for tenants who want to run their applications on a cluster of the platform without
cluster-wide access.

## Project dependencies

Before using gitops-tenants, ensure you have:

* write access to this repository;
* the [GitHub CLI](https://cli.github.com/);
* [mise](https://mise.jdx.dev/), to run the checks;
* for a component on a cluster, a file of its project in `tenants/` of [`gsuquet/infra`](https://github.com/gsuquet/infra),
  and its name under `tenants` in the cluster's `cluster.yaml`.

## Instructions for using gitops-tenants

Get started with gitops-tenants by writing what each cluster runs to a new folder:

```sh
mise run clusters:render --out /tmp/rendered
```

### Install gitops-tenants

1. Clone the repository and install its tools.

    ```sh
    gh repo clone gsuquet/gitops-tenants
    cd gitops-tenants
    mise install
    pre-commit install --install-hooks
    ```

### Configure gitops-tenants

1. The folder of a component that is written by hand holds one YAML file per resource:

    ```text
    clusters/<cluster>/<project>/<component>/
    └── *.yaml
    ```

2. infra decides what a component may hold: the AppProject of its project allows only workloads, Services,
   ConfigMaps, Secrets, ServiceAccounts, PersistentVolumeClaims, HorizontalPodAutoscalers, NetworkPolicies, HTTPRoutes and
   ExternalSecrets, in the namespaces of that project. The namespace enforces Pod Security `restricted`, a
   ResourceQuota and a LimitRange. [About tenants](https://github.com/gsuquet/infra/blob/main/docs/explanation/about-tenants.md)
   explains each limit.

3. A project in `projects/` is a domain, in the sense of domain-driven design: what belongs together because it serves one
   purpose, such as `developer-platform`. An app is a component in it.
   [A project is a domain](https://github.com/gsuquet/atrium/blob/main/docs/decisions/0013-a-project-is-a-domain.md)
   says why. Each one is a folder of small files, one for each thing. The name in a file is
   the one in its path, and for `project.yaml` that of its folder:

    ```text
    platform.yaml                                   the places, the domains and the limits
    types/components/<type>.yaml                    what a project can run, and where
    types/resources/<type>.yaml                     what storage a project can ask for, and who keeps it
    groups/<group>.yaml                             limits and rights of a group that owns projects
    people/<person>.yaml                            only for other limits or rights than everyone
    projects/<project>/project.yaml                 owner, members, privacy, where it runs
    projects/<project>/components/<component>.yaml  type, repository, where it runs
    projects/<project>/resources/<resource>.yaml    type, size, where it runs
    projects/<project>/endpoints/<address>.yaml     where the address leads, and who can reach it
    projects/<project>/releases/<component>.yaml    the version that runs on a cluster
    ```

    The files in [`schemas/`](schemas/) say which fields each file can have. A component that runs on Cloudflare has a
    Worker of the same name, and one named `<component>-previews`. [Storage on Cloudflare](#storage-on-cloudflare) says
    what a resource that runs there becomes. An endpoint open to
    `projects` gets no address there, because Workers call each other without one.
    [One file for each thing](https://github.com/gsuquet/atrium/blob/main/docs/decisions/0005-one-file-for-each-thing.md)
    explains the format.

### Run gitops-tenants

1. Change the files of a project folder on a branch and open a pull request.
   The summary of the check `clusters` shows what changes on each cluster.
2. Squash merge once the checks pass. The job `clusters` brings the branch `clusters` up to date. Argo CD syncs it, prunes
   the objects whose files were removed and reverts changes made by hand in the cluster. Write nothing else to that branch:
   Argo CD would deploy it without a review, until the next run undoes it.

### Put a component online on Cloudflare

1. Merge its files. The job `cloudflare` makes its Workers, storage, sign-in and address.
2. Deploy the component from its own repository. Its settings, secrets and bindings stay with that deployment.

If Cloudflare refuses the address because the Worker has no code yet, the job fails for that address alone. Start it again
after the first deployment. For the same reason, give an address that is already open to another component only once that
one is deployed: the address closes before it opens again. The summary of the job shows the identifiers of the storage that a
component binds, and the audience tag of each sign-in.

If the deployment looks at the component afterwards, it needs a pass for the sign-in. Add the component to
`checked_deployments` in `accounts/cloudflare` of infra, apply it, and add the identifier of the policy
`deployment-<component>` to [`cloudflare/policies.auto.tfvars.json`](cloudflare/policies.auto.tfvars.json).

### Put a component online on a cluster

Before the first component on a cluster, once:

1. Give the cluster a place in `platform.yaml`. `cluster` is its name in infra, and its folder in `clusters/`:

    ```yaml
    places:
      home:
        name: At home
        home: true
        images: true
        cluster: <cluster>
    ```

2. Offer a type there, in its file in `types/components/`:

    ```yaml
    places:
      home:
        cost: 0
        makes: workload
    ```

Then, for each component:

1. In infra, add the component to `projects` in `tenants/<project>.yaml`, and the project to `tenants` of the cluster.
   Infra checks the name there: 30 characters at most for the project, 32 for the component. Merge it, then promote
   `tenants` and `argo-cd-apps` to the cluster through gitops-platform. This makes the namespace.
2. Merge the file of the component here. Nothing runs yet.
3. Merge its [release](#releases). The job `clusters` then makes a Deployment, a NetworkPolicy, and for a type that
   answers calls a Service and the route of its addresses. The job `cloudflare` makes the sign-in of each address, then the
   name that leads to the tunnel.

OpenTofu finds the tunnel by its name, which is the name of the cluster. Before the first address on a cluster,
[put the Gateway on it](https://github.com/gsuquet/infra/blob/main/docs/explanation/about-tenants.md), and give the token of the
job `cloudflare` the rights `Cloudflare Tunnel: Read` and `DNS: Edit`.

The image must be public and fit these rules:

* It runs as the user 65532, and writes only to `/tmp`, which is lost when it restarts.
* When its type answers calls, it answers HTTP on the port in `PORT`, which is 8080.
* It gets 256 MiB of memory at most.

Everything is closed at first, also inside a project, and to the internet. An endpoint opens the component:

| `openTo` | Who reaches it |
|---|---|
| `internet`, `sign-in`, `platform` | Those who pass the sign-in at Cloudflare, which leads them through the tunnel to the Gateway of the cluster |
| `projects` | The components on the same cluster whose project has the same owner, at `http://<component>.<project>-<component>`. The address in the file leads nowhere |
| `nobody` | Nobody |

A component calls only those that are open to `projects`, and nothing on the internet.

The job makes no storage, no timers, no previews and no secrets on a cluster yet. A component that needs one is
written by hand in `clusters/`, and has no file in `projects/`. Give it the names above, so that the job can make it later
without moving its data. A component that is written by hand and one that the job makes cannot call each other yet, so write
both by hand when they need to.

A component that is written by hand gets no address either: its HTTPRoute counts only for an address that infra makes.

A component stays on its cluster and in its project. To move one, make a new one with another name in the other place, lead
its addresses there once it runs, then [remove](#remove-a-component) the first. If the job `cloudflare` fails because
Cloudflare has not forgotten the old address yet, start it again.

### Types

The people who run the platform own the types. Each type is one file that says what a project can ask for, and who
provides it. It holds plain data and no template:

```yaml
apiVersion: platform.gsuquet.com/v1alpha1
kind: ResourceType
metadata:
  name: database
spec:
  name: Database
  hint: For data your components read and change.
  order: 1
  suffix: db
  settings:
    gigabytes:
      sizes: [1, 5, 20]
      usual: 1
  places:
    cloudflare:
      cost: 0
      largest: 0.5
      speaks: SQLite
      backups: true
      makes: d1
```

[`schemas/resource-type.schema.json`](schemas/resource-type.schema.json) and
[`schemas/component-type.schema.json`](schemas/component-type.schema.json) say what each field means. To offer a type at
a place, add the place to its file. On Cloudflare, `makes` names what OpenTofu makes: `worker` for a component, and for
a resource one of [this list](#storage-on-cloudflare). On a cluster, it is `workload` for a component, and there are no resources yet.

While something of a type is at a place, even retired, the type keeps that place and what it `makes` there. The check
refuses anything else: OpenTofu would have to delete the thing, so it would stop, with every other change. To have new storage
kept elsewhere, name that place as `keeper` in the type.

### Releases

A release says which version of a component runs on a cluster, so that going back a version is one line to revert.
Renovate opens a pull request for each new version. For the images of `ghcr.io/gsuquet`, it merges by itself.

```yaml
apiVersion: platform.gsuquet.com/v1alpha1
kind: Release
metadata:
  name: blog
spec:
  image: ghcr.io/sam/blog:1.4.0@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
```

It has the name of a component of its project. When the component is a ready-made image, both
name the same one, and the version is that of the release. A component on Cloudflare has no release: its version is the last one that its repository deployed.

### Storage on Cloudflare

A project asks for a type of storage, and never for a product. What runs on Cloudflare becomes this, under the name of
the resource. Before the first resource of a type is merged, [offer the type](#types) on Cloudflare, and give the token of
the job `cloudflare` its right: without it, the job fails after each merge. Cloudflare also calls the
rights of Basin `Basin Pipelines` and `Basin Catalog`.

| Type | `makes` | On Cloudflare | Right of the token |
|---|---|---|---|
| `database` | `d1` | A D1 database | `D1: Edit` |
| `file-storage` | `r2` | An R2 bucket | `Workers R2 Storage: Edit` |
| `queue` | `queues` | A queue | `Queues: Edit` |
| `cache` | `kv` | A KV namespace | `Workers KV Storage: Edit` |
| `analytics` | `basin` | Basin: a stream that components send events to, and the table `default.events` that keeps them in an R2 bucket | `Pipelines: Edit`, `Workers R2 Data Catalog: Edit` and `Workers R2 Storage: Edit` |
| `git-storage` | `artifacts` | A namespace of Artifacts, which Cloudflare makes with the first repository in it. OpenTofu makes nothing | None |
| `event-stream` | None | K2. The Cloudflare provider cannot make it yet, so the check refuses it | None |

What only one provider needs goes under its name in `provider`. A database that runs elsewhere, but that a component on
Cloudflare uses, says there how Hyperdrive reaches it. This needs the right `Hyperdrive: Edit`:

```yaml
spec:
  type: database
  runs: elsewhere
  provider:
    cloudflare:
      hyperdrive:
        host: db.example.com
        database: orders
        user: orders
```

`scheme` is `postgres`, or `mysql` when you say so, and `port` is the usual one of that scheme. This repository is public,
so everybody can read these fields. Hyperdrive keeps no answers, so that a component reads what it has just written.

Hyperdrive tries the database before it makes a connection, so the database must answer from the internet by then.

Two secrets of the environment `cloudflare` hold what a public file cannot. Fill them before the resource is merged:

* `DATABASE_PASSWORDS` has the password of each such database, as a JSON object such as `{"orders": "the password"}`.
* `BASIN_CATALOG_TOKEN` is an R2 API token with `Admin Read & Write`, with which Basin writes the events of every
  `analytics`.

What has no secret yet is not made. The job then makes everything else, and fails with the names of what waits. The
OpenTofu state holds these secrets too, encrypted, in its private bucket. A new `BASIN_CATALOG_TOKEN` counts for new
`analytics` only: for the others, change the token of each sink on Cloudflare, then update its pipeline there.

### Remove a component

Nothing here can delete a Worker, or storage that holds data, so a component goes in three steps, and a resource too:

1. Stop its deployments and previews in its own repository: a later one would make the Worker again, without a sign-in.
   Then mark it as `retired`, with the day until which it is kept. Its addresses close and nobody can sign in to it. On a
   cluster, it stops running.

    ```yaml
    retired:
      by: gsuquet
      since: "2026-12-30"
      until: "2027-01-29"
    ```

2. After that day, delete its file, its release and those of its endpoints, in one pull request. For a resource, take its name out of
   `uses` too. The check refuses this before that day.
3. The job `cloudflare` now fails, and changes nothing, until you delete the Worker and the one of its previews, or the
   storage, on Cloudflare. Then start it again. For `analytics`, delete the pipeline, the sink, the stream, the catalog
   and the bucket. For a database that runs elsewhere, delete its Hyperdrive connection. The job does not notice a
   `git-storage`, so remember to delete its namespace.

On a cluster, the third step is to take the component out of `tenants/` in infra, to promote `argo-cd-apps` and `tenants`, then
to delete its namespace by hand. The same goes for a component written by hand: Argo CD does not remove the objects of a
folder that is gone.

### Troubleshoot gitops-tenants

| Issue | Solution |
|---|---|
| The check `projects` says that a type now makes something else | Something already runs with what the type made before. Bring `makes` back, and give new things a type of their own. |
| The check `projects` names a file | Correct what it says. A mistake in one file would stop the changes on Cloudflare for every project. |
| OpenTofu cannot destroy a Worker, a database, a bucket, a queue or a cache | A component or a resource lost its file, or moved to another place, while it was still on Cloudflare. Bring the file back, or follow [Remove a component](#remove-a-component). |
| OpenTofu cannot destroy a Hyperdrive connection, a stream, a sink or a pipeline | Its password is no longer in `DATABASE_PASSWORDS`, or `BASIN_CATALOG_TOKEN` is empty. Put it back. |
| Somebody deleted a Worker that is still wanted | Start the job `cloudflare`, and deploy the component only once it passes: the new Worker has no sign-in before that. |
| The OpenTofu state is lost | The bucket keeps no older copy. Set `CLOUDFLARE_CHANGES` to `false`, and write an `import` block for everything that exists before the next run. |
| Cloudflare says that a Worker exists already | It was deployed before its file was merged, or somebody deleted and deployed it again. No sign-in of a Worker changes until this is solved. Add its name to the set in [`cloudflare/imports.tf`](cloudflare/imports.tf), and take it out after the next run that passes. |
| infra made a shared policy again | Its identifier is new. Copy it from the output `zero_trust_access_policy_ids` of `accounts/cloudflare` to [`cloudflare/policies.auto.tfvars.json`](cloudflare/policies.auto.tfvars.json). |
| The job `clusters` says that a component is written by hand | It has a folder in `clusters/` and a file in `projects/`. Keep one of the two. |
| The job `clusters` refuses the hostname of an HTTPRoute | An HTTPRoute written by hand names no hostname, or one that another component has. Give it its own. |
| A component on a cluster does not start | Look if it has a release and a line in `tenants/` of infra, and if its image follows [the rules](#put-a-component-online-on-a-cluster). |
| A file is not synced | Name it `*.yaml`: the Application includes only that pattern. |
| The sync refuses a resource | Use a kind the AppProject allows, and leave `metadata.namespace` out or set it to the namespace of the component. |
| A pod is rejected for its limits | Set explicit limits on a container whose requests exceed the LimitRange defaults (200m CPU, 256Mi memory, 2Gi ephemeral storage). |
| A failed sync does not retry | Sync it by hand, or push a commit that changes the manifests. |
| A new folder gets no Application | Add the component to `tenants/<project>.yaml` in infra, then promote `tenants` and `argo-cd-apps` to the cluster through gitops-platform. |

## Contributing guidelines

[`ci.yml`](.github/workflows/ci.yml) and [`pr-title.yml`](.github/workflows/pr-title.yml) check every pull request:
title, secrets and typos always, and the workflow, shell, YAML, JSON, TOML, Renovate and mise lockfile checks when
their files change. Its check `projects` holds the project files and the types against `schemas/`, refuses a
change that loses a component or a resource, and tests the configuration with example files, without a key. Its check
`clusters` compares the manifests of [example files](kubernetes/tests/files/) with those in `kubernetes/tests/expected/`.
[`clusters.yml`](.github/workflows/clusters.yml) writes the branch `clusters` after each merge. It uses the chart `workload` of
[`gsuquet/helm-charts`](https://github.com/gsuquet/helm-charts), at the commit that
[`clusters:render`](.mise/tasks/clusters/render) names.
[`cloudflare.yml`](.github/workflows/cloudflare.yml) brings Cloudflare to what the files on `main` ask for: after each
merge, each hour, and when you start it by hand. It does so only while the repository variable `CLOUDFLARE_CHANGES` is
`true`. Without it, a start by hand shows the plan and changes nothing. The job needs the environment `cloudflare`,
limited to `main`, with these secrets:

| Secret | Value |
|---|---|
| `CLOUDFLARE_ACCOUNT_ID` | The identifier of the account |
| `CLOUDFLARE_API_TOKEN` | An account token with `Workers Scripts: Edit`, `D1: Edit`, `Access: Apps and Policies: Edit` and `Zone: Read`, `Cloudflare Tunnel: Read` and `DNS: Edit` for addresses on a cluster, and the rights of the other [storage](#storage-on-cloudflare) that is used |
| `DATABASE_PASSWORDS`, `BASIN_CATALOG_TOKEN` | Only for the [storage](#storage-on-cloudflare) that needs them |
| `STATE_ACCESS_KEY_ID`, `STATE_SECRET_ACCESS_KEY`, `STATE_ENDPOINT_URL` | The S3 credentials of the bucket `terraform-state-tenants`, from the outputs of `accounts/cloudflare` in infra |
| `STATE_ENCRYPTION_KEY` | The key with which OpenTofu encrypts the state and the plan, from infra. Nobody can read the state without it, and the job stops when it is missing. |

Every check is a mise task of [`.mise/tasks/`](.mise/tasks/), with the tools pinned in
[`.mise/config.toml`](.mise/config.toml) and its lockfile; `mise tasks` lists them. Run the same checks locally:

```sh
pre-commit run --all-files
mise run lint:lock
```

Use conventional commits and squash pull requests. Work is tracked in [infra issues](https://github.com/gsuquet/infra/issues).

## Additional documentation

* [`gsuquet/infra`](https://github.com/gsuquet/infra): the tenants, clusters and their Argo CD objects.
* [About tenants](https://github.com/gsuquet/infra/blob/main/docs/explanation/about-tenants.md): what isolates a
  tenant project.
* [About the architecture of Atrium](https://github.com/gsuquet/atrium/blob/main/docs/explanation/about-architecture.md):
  how it reads `platform.yaml` and `types/`, and reads and writes `people/` and `projects/`.
* [Argo CD](https://argo-cd.readthedocs.io/): how each cluster syncs its folders.

## How to get help

* [infra issues](https://github.com/gsuquet/infra/issues)

## Terms of use

gitops-tenants is licensed under the [LICENSE](LICENSE).
