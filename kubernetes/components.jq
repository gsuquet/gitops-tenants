def named($kind): map(select(.kind == $kind) | {key: .metadata.name, value: .spec}) | from_entries;

def in_projects($folder):
  map((.path | split("/")) as $path | select($path[0] == "projects" and $path[2] == $folder)
    | {project: $path[1], name: .metadata.name} + .spec);

def policy_peer:
  {
    namespaceSelector: {matchLabels: {"kubernetes.io/metadata.name": .namespace}},
    podSelector: {matchLabels: {"app.kubernetes.io/name": .name}}
  };

def image:
  capture("^(?<repository>.+):(?<tag>[^:/@]+)@(?<digest>[^@]+)$") // error("\(.) needs a version and a digest");

8080 as $port
| named("Platform").platform.places as $places
| named("ComponentType") as $types
| named("Project") as $projects
| in_projects("endpoints") as $endpoints
| (in_projects("releases") | map({key: "\(.project)/\(.name)", value: .image}) | from_entries) as $images
| [
    in_projects("components")[]
    | {
        project,
        name,
        namespace: "\(.project)-\(.name)",
        cluster: ($places[.runs] // error("platform.yaml has no place \(.runs)")).cluster,
        image: $images["\(.project)/\(.name)"],
        owner: ($projects[.project] // error("projects/\(.project)/project.yaml is missing")).owner,
        answers: ($types[.type] // error("types/components/\(.type).yaml is missing")).answers,
        runs: (.retired == null and $projects[.project].retired == null)
      }
    | select(.cluster and .image)
    | . as $component
    | (if .runs then $endpoints | map(select(.project == $component.project and .to == $component.name)) else [] end) as $open
    | . + {
        addresses: ($open | map(select(IN(.openTo; "internet", "platform", "sign-in")) | .name)),
        for_projects: ($open | any(.openTo == "projects"))
      }
  ] as $components
| $components[]
| . as $component
| ($components | map(select(.runs and .cluster == $component.cluster and .owner == $component.owner and .namespace != $component.namespace))) as $others
| {
    folder: "clusters/\(.cluster)/\(.project)/\(.name)",
    name,
    namespace,
    values: (
      {
        image: (.image | image),
        replicas: (if .runs then 1 else 0 end),
        volumes: {tmp: {emptyDir: {}}},
        volumeMounts: [{name: "tmp", mountPath: "/tmp"}],
        networkPolicy: {
          ingress: (if .for_projects and $others != [] then [{from: ($others | map(policy_peer)), ports: [{port: $port}]}] else [] end),
          egress: ($others | map(select(.for_projects) | {to: [policy_peer], ports: [{port: $port}]}))
        }
      }
      + if .answers then {
          env: {PORT: "\($port)"},
          ports: {http: {containerPort: $port, servicePort: 80}},
          httpRoute: {
            enabled: (.addresses != []),
            hostnames: .addresses,
            parentRefs: [{name: "gateway", namespace: "gateway"}]
          }
        } else {
          probes: {startup: {enabled: false}, liveness: {enabled: false}, readiness: {enabled: false}}
        } end
    )
  }
