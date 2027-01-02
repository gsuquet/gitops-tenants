<picture>
  <source srcset="assets/logo/gitops-tenants-dark.svg" media="(prefers-color-scheme: dark)">
  <img src="assets/logo/gitops-tenants-light.svg" alt="The gitops-tenants logo: a shared building with one window lit" width="96" height="96">
</picture>

# gitops-tenants

<https://github.com/gsuquet/gitops-tenants>, owned by [Gabriel Suquet](https://github.com/gsuquet).

## Project description

With gitops-tenants you can deploy the applications of a tenant project to a cluster through pull requests. Each
folder `clusters/<cluster>/<tenant>/<project>/` holds the manifests of one tenant project, and the cluster's Argo CD
syncs its `*.yaml` files into the namespace `<tenant>-<project>`, so a merge to `main` is a deployment.

`platform.yaml`, `types/`, `people/`, `projects/` and `repositories/` describe the platform and its projects. They say what is wanted, and no
tool's settings. The OpenTofu configuration in [`platform/`](platform/) reads them to make the Workers, the storage, the
addresses and the sign-in on Cloudflare, and the repositories on GitHub with the key that each one deploys with. The code
of a component comes from its own repository, which deploys itself. You can write these files by hand, or with
[`gsuquet/atrium`](https://github.com/gsuquet/atrium): the platform works without it. No cluster reads them, and Argo CD
only follows `clusters/`.

Unlike [`gsuquet/gitops-platform`](https://github.com/gsuquet/gitops-platform), whose manifests are rendered from
[`gsuquet/infra`](https://github.com/gsuquet/infra), the manifests here are written by hand by each tenant.

## Who this project is for

This project is intended for tenants who want to run their applications on a cluster of the platform without
cluster-wide access.

## Project dependencies

Before using gitops-tenants, ensure you have:

* write access to this repository;
* the [GitHub CLI](https://cli.github.com/);
* [mise](https://mise.jdx.dev/), to run the checks;
* a tenant onboarded on the cluster in [`gsuquet/infra`](https://github.com/gsuquet/infra): a file in `tenants/`
  and its name under `tenants` in the cluster's `cluster.yaml`.

## Instructions for using gitops-tenants

Get started with gitops-tenants by listing the tenant projects each cluster syncs:

```sh
find clusters -mindepth 3 -maxdepth 3 -type d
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

1. Each project folder holds one YAML file per resource:

    ```text
    clusters/<cluster>/<tenant>/<project>/
    └── *.yaml
    ```

2. infra decides what a project may hold: the AppProject of the tenant allows only workloads, Services,
   ConfigMaps, Secrets, ServiceAccounts, PersistentVolumeClaims, HorizontalPodAutoscalers, NetworkPolicies and
   HTTPRoutes, in the tenant's own project namespaces. The namespace enforces Pod Security `restricted`, a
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
    repositories/<repository>.yaml                  a repository that GitHub does not have yet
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
2. Squash merge once the checks pass. Argo CD syncs the folder from `main`, prunes the objects whose files were
   removed and reverts changes made by hand in the cluster.

### Put a component online on Cloudflare

1. Merge its files. When its code needs a new repository, add [the file of that repository](#repositories) in the same
   pull request. The job `cloudflare` makes the repository, the Workers, the storage, the sign-in, the address and the
   key of the deployment.
2. Merge its code in its own repository, with a workflow that deploys it. Its settings, secrets and bindings stay with
   that deployment.

If Cloudflare refuses the address because the Worker has no code yet, the job fails for that address alone. Start it again
after the first deployment, or wait for its next run. For the same reason, give an address that is already open to another component only once that
one is deployed: the address closes before it opens again. The summary of the job shows the identifiers of the storage that a
component binds, and the audience tag of each sign-in.

### Repositories

A component can use a repository that exists, alone or with the other components of its project. A repository that does not
exist yet gets a file, `repositories/<repository>.yaml`, and OpenTofu makes it:

```yaml
apiVersion: platform.gsuquet.com/v1alpha1
kind: Repository
metadata:
  name: blog
spec:
  description: What Sam writes.
  visibility: public
  checks:
    - test
```

It starts with a first commit. `main` takes only signed commits, through a pull request whose `checks` pass, and GitHub
Actions runs only actions pinned by commit. Without its file, the repository is archived: nothing deletes it. A repository
without a file keeps its settings, except its environment `production`, which follows the rules below.

Each repository of the GitHub account with a component that runs on Cloudflare gets this in its environment
`production`, which lets in `main` alone:

| Name | Kind | Value |
|---|---|---|
| `CLOUDFLARE_API_TOKEN` | Secret | A token that can change the Workers of its components, and make or delete none |
| `ACCESS_CLIENT_ID`, `ACCESS_CLIENT_SECRET` | Secret | A pass for the sign-in of its components, to look at them after a deployment |
| `CLOUDFLARE_ACCOUNT_ID` | Variable | The identifier of the account |

The repository uses them in a job with `environment: production`. A project cannot use the repository of another one, and no
component can use a repository of the platform. A repository elsewhere gets nothing: a person gives it its token.

The token names the Workers alone, but Cloudflare checks no right on the storage that a Worker binds. So the code on
`main` of any of these repositories can reach every database, bucket and cache of the account. A job finds it within the
hour or so: see [Who can reach which storage](#who-can-reach-which-storage).

On the free plan of GitHub, a private repository has no rules for `main` and no environment. The repository itself then holds
the secrets, and a workflow on any of its branches can read them. With a paid plan, set `private_rules` in
[`platform/variables.tf`](platform/variables.tf) to `true`. A private repository that has no file here needs that plan.
Its name shows here in either case.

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
a resource one of [this list](#storage-on-cloudflare).

While something of a type is at a place, even retired, the type keeps that place and what it `makes` there. The check
refuses anything else: OpenTofu would have to delete the thing, so it would stop, with every other change. To have new storage
kept elsewhere, name that place as `keeper` in the type.

### Releases

A release says which version of a component runs on a cluster, so that going back a version is one line to revert. No
cluster reads it yet: for now, the check only holds it against its component.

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

### Who can reach which storage

Cloudflare checks no right on the storage that a Worker binds, so the deployment of one component could bind the storage of
another one, or the bucket of a state. After each run of the job `cloudflare`, so each hour, the job `storage` compares every
Worker of the account with the files, and fails with the names of what they do not give:

* A component may bind the storage in its `uses`. It may call the components of its project, and those with an endpoint
  open to `projects` or `internet`. It may reach the Durable Objects and the workflows of its project.
* The Worker of its previews, and a Worker that no file names, may bind no storage and call no other Worker.
* A kind of binding that the job cannot compare counts as storage, such as `ai`, which also opens AI Search. Before a
  component needs one, teach [`checks/storage.mjs`](checks/storage.mjs) to compare it, and let
  [`platform/given.tf`](platform/given.tf) say which component may have it.

The job looks at the versions that run, those of the last 24 hours, those with an open address of their own, and the latest
deployment of each preview. It finds and does not prevent: a component had the storage until then. To solve a failure,
add the storage to `uses`, open an endpoint of the component that is called to `projects`, or deploy without the binding.
What a version of the last day could reach stays in the report for that day, and what a version with an open address reaches
stays until you close the address or delete the version. If you did not expect it, set
`CLOUDFLARE_CHANGES` to `false` first, because the next run would give the repository a new token. Then delete the token
`deploy <repository>` on Cloudflare, and assume that somebody read what the storage held. Set the variable back to `true`
once the repository is safe.

When the job `cloudflare` could not make everything, `storage` still runs, maybe with the files of an earlier run, and
says so. It cannot see:

* storage that a Worker reaches with a key of its own, kept as a secret;
* a version or a preview that was deleted before the job ran, or an earlier deployment of a preview;
* a Durable Object that a Worker took over from another one with the older setting `transferred_classes`.

GitHub stops the hourly runs of a public repository after 60 days without activity in it.

### Remove a component

Nothing here can delete a Worker, or storage that holds data, so a component goes in three steps, and a resource too:

1. Stop its deployments and previews in its own repository: a later one would make the Worker again, without a sign-in.
   Then mark it as `retired`, with the day until which it is kept. Its addresses close and nobody can sign in to it.
2. After that day, delete its file, its release and those of its endpoints, in one pull request. For a resource, take its name out of
   `uses` too. The check refuses this before that day.
3. The job `cloudflare` now fails, and changes nothing, until you delete the Worker and the one of its previews, or the
   storage, on Cloudflare. Then start it again. For `analytics`, delete the pipeline, the sink, the stream, the catalog
   and the bucket. For a database that runs elsewhere, delete its Hyperdrive connection. The job does not notice a
   `git-storage`, so remember to delete its namespace.

### Troubleshoot gitops-tenants

| Issue | Solution |
|---|---|
| The check `projects` says that a type now makes something else | Something already runs with what the type made before. Bring `makes` back, and give new things a type of their own. |
| The check `projects` names a file | Correct what it says. A mistake in one file would stop the changes on Cloudflare for every project. |
| OpenTofu cannot destroy a Worker, a database, a bucket, a queue or a cache | A component or a resource lost its file, or moved to another place, while it was still on Cloudflare. Bring the file back, or follow [Remove a component](#remove-a-component). |
| OpenTofu cannot destroy a Hyperdrive connection, a stream, a sink or a pipeline | Its password is no longer in `DATABASE_PASSWORDS`, or `BASIN_CATALOG_TOKEN` is empty. Put it back. |
| Somebody deleted a Worker that is still wanted | Start the job `cloudflare`, and deploy the component only once it passes: the new Worker has no sign-in before that. |
| The job `storage` names a Worker | It reaches storage that the files do not give it. [Who can reach which storage](#who-can-reach-which-storage) says what to do. |
| The job `storage` says that something may be missing | The job could not read everything. Start it again. If the message stays, look at the rights of `CLOUDFLARE_API_TOKEN`, or at a component with more than 100 recent or open versions. |
| The job `storage` says that the output `given` is not found | The job `cloudflare` has not passed yet. Solve that first. |
| The OpenTofu state is lost | The bucket keeps no older copy. Set `CLOUDFLARE_CHANGES` to `false`, and write an `import` block for everything that exists before the next run. |
| Cloudflare says that a Worker exists already | It was deployed before its file was merged, or somebody deleted and deployed it again. No sign-in of a Worker changes until this is solved. Add its name to the set in [`platform/imports.tf`](platform/imports.tf), and take it out after the next run that passes. |
| GitHub says that a repository exists already | It has no need of a file. Take the file out, or add an `import` block for it to [`platform/imports.tf`](platform/imports.tf). |
| GitHub says that the environment, its rule or its variable exists already | Somebody made it by hand. Delete it on GitHub, and start the job `cloudflare`. |
| A deployment cannot pass the sign-in any more | Its pass lasts one year. Replace `cloudflare_zero_trust_access_service_token.deployment["<repository>"]`. |
| infra made a shared policy again | Its identifier is new. Copy it from the output `zero_trust_access_policy_ids` of `accounts/cloudflare` to [`platform/policies.auto.tfvars.json`](platform/policies.auto.tfvars.json). |
| A file is not synced | Name it `*.yaml`: the Application includes only that pattern. |
| The sync refuses a resource | Use a kind the AppProject allows, and leave `metadata.namespace` out or set it to the project namespace. |
| A pod is rejected for its limits | Set explicit limits on a container whose requests exceed the LimitRange defaults (200m CPU, 256Mi memory, 2Gi ephemeral storage). |
| A failed sync does not retry | Sync it by hand, or push a commit that changes the manifests. |
| A new folder gets no Application | Onboard the tenant project in infra, then promote `tenants` and `argo-cd-apps` to the cluster through gitops-platform. |

## Contributing guidelines

[`ci.yml`](.github/workflows/ci.yml) and [`pr-title.yml`](.github/workflows/pr-title.yml) check every pull request:
title, secrets and typos always, and the workflow, shell, YAML, JSON, TOML, Renovate and mise lockfile checks when
their files change. Its check `projects` holds the project files and the types against `schemas/`, refuses a
change that loses a component or a resource, and tests the configuration and [`checks/`](checks/) with examples, without a key.
[`cloudflare.yml`](.github/workflows/cloudflare.yml) brings Cloudflare to what the files on `main` ask for: after each
merge, each hour, and when you start it by hand. It does so only while the repository variable `CLOUDFLARE_CHANGES` is
`true`. Without it, a start by hand shows the plan and changes nothing. The job needs the environment `cloudflare`,
limited to `main`, with these secrets:

| Secret | Value |
|---|---|
| `CLOUDFLARE_ACCOUNT_ID` | The identifier of the account |
| `CLOUDFLARE_API_TOKEN` | An account token with `Workers Scripts: Edit`, `D1: Edit`, `Access: Apps and Policies: Edit`, `Access: Service Tokens: Edit` and `Zone: Read`, and the rights of the other [storage](#storage-on-cloudflare) that is used |
| `CLOUDFLARE_TOKEN_MAKER` | An account token with `Account API Tokens: Edit` alone, which makes the token of each repository |
| `REPOSITORIES_APP_ID`, `REPOSITORIES_APP_INSTALLATION_ID`, `REPOSITORIES_APP_KEY` | A GitHub App, its installation and its private key, with read and write access to `Administration`, `Environments`, `Secrets` and `Variables` |
| `DATABASE_PASSWORDS`, `BASIN_CATALOG_TOKEN` | Only for the [storage](#storage-on-cloudflare) that needs them |
| `STATE_ACCESS_KEY_ID`, `STATE_SECRET_ACCESS_KEY`, `STATE_ENDPOINT_URL` | The S3 credentials of the bucket `terraform-state-tenants`, from the outputs of `accounts/cloudflare` in infra |
| `STATE_ENCRYPTION_KEY` | The key with which OpenTofu encrypts the state and the plan, from infra. Nobody can read the state without it, and the job stops when it is missing. |

Install the GitHub App on the repositories of the tenants only, never on `infra`, `gitops-platform`, `gitops-tenants` or
`helm-charts`. It gets access to each repository that it makes.

Only a person can create `CLOUDFLARE_TOKEN_MAKER`: Cloudflare refuses it to a token, so infra cannot make it. In the
dashboard, open **Manage account**, then **Account API tokens**, and create a token with `Account API Tokens: Edit` and no
other right. Then store it, and keep no copy:

```sh
gh secret set CLOUDFLARE_TOKEN_MAKER --repo gsuquet/gitops-tenants --env cloudflare
```

A token that can make tokens is worth the whole account, so whoever changes what this job runs has the account. To
replace it, roll it in the dashboard and store the new value.
The state holds the key of every repository, so it is encrypted.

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
