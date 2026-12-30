# AGENTS.md

Read [`README.md`](README.md) before structural changes.

## Rules for agents

* No comments: a comment that seems needed means the design is wrong. Only `# vX.Y.Z` pin comments and tool
  directives (`#MISE`, `#USAGE`, `# shellcheck`, `# yaml-language-server`, shebangs) stay.
* Read-only toward clusters: never run `kubectl`, `argocd` or anything that reads or changes a cluster. A merge to
  `main` is the deployment.
* Tenant manifests live in `clusters/<cluster>/<tenant>/<project>/*.yaml`, one resource per file, with only the
  kinds the tenant's AppProject allows. Onboarding a tenant or a project happens in
  [`gsuquet/infra`](https://github.com/gsuquet/infra), not here.
* `platform.yaml`, `types/`, `people/`, `projects/` and `repositories/` are in the format of `schemas/`, one
  file per thing. [`gsuquet/atrium`](https://github.com/gsuquet/atrium) reads and writes them too, except
  `repositories/`. They describe only what exists or is
  wanted, never the settings of a tool, except what only one provider needs, under `provider`, and what a type
  `makes`. A type is plain data, never a template. A project is a domain, named after its purpose and never after a
  repository.
* Terraform is read-only for agents: only `mise run lint:terraform`, `mise run lint:projects` and
  `mise run test:projects`, which need no key.
  Never `apply`, `destroy`, `import`, `state` or anything that reads remote state or calls Cloudflare or GitHub.
  `cloudflare/` has no Kubernetes or Helm provider: a cluster fetches its state from Git.
* Never commit a Secret with real data: the repository is public.
* Public repository: never write employer or client names, nor words that label a context as work or
  personal. Before each commit, check `git grep` for them.
* Pin every tool in mise (with lockfile) and every GitHub Action and pre-commit hook by commit SHA with a version
  comment.
* Conventional commits; pre-commit hooks must pass, never `--no-verify`.
* Work is tracked as [infra issues](https://github.com/gsuquet/infra/issues).
