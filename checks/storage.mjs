import { readFile } from "node:fs/promises";
import { setTimeout } from "node:timers/promises";

const hours = 24;
const inTheLastHours = `in the last ${hours} hours`;
const most = 100;
const withoutStorage = new Set([
  "assets",
  "browser",
  "data_blob",
  "json",
  "media",
  "plain_text",
  "ratelimit",
  "secret_key",
  "secret_text",
  "send_email",
  "text_blob",
  "version_metadata",
  "wasm_module",
]);
const withoutDeployment = new Set([10025, 10222]);

const within = (name, place) => (place ? `${name} in ${place}` : name);
const reached = {
  artifacts: (binding) => binding.namespace,
  d1: (binding) => binding.database_id ?? binding.id,
  durable_object_namespace: (binding, worker, owners) => {
    const { script_name = worker, namespace_id, dispatch_namespace } = binding;
    return within(owners && namespace_id ? (owners.get(namespace_id) ?? namespace_id) : script_name, dispatch_namespace);
  },
  hyperdrive: (binding) => binding.id,
  kv_namespace: (binding) => binding.namespace_id,
  pipelines: (binding) => binding.stream ?? binding.pipeline,
  queue: (binding) => binding.queue_name,
  r2_bucket: ({ bucket_name, jurisdiction }) => within(bucket_name, jurisdiction === "default" ? undefined : jurisdiction),
  service: (binding) => binding.service,
  workflow: (binding, worker) => binding.script_name ?? worker,
};
const reachesItself = new Set(["durable_object_namespace", "service", "workflow"]);

const printable = (text) => String(text).replace(/[^\w.,:/ -]/g, "?");

export function cloudflare({ account, token, fetch, wait = () => setTimeout(5_000) }) {
  const send = async (path, query) => {
    const response = await fetch(`https://api.cloudflare.com/client/v4/accounts/${account}/${path}${query}`, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(30_000),
    });
    if (response.status === 429 || response.status >= 500) throw new Error(`Cloudflare failed with ${response.status}`);
    return { status: response.status, answer: await response.json() };
  };

  const ask = async (path, query = "") => {
    const { status, answer } = await send(path, query)
      .catch(() => wait().then(() => send(path, query)))
      .catch((error) => {
        throw new Error(`${path}: ${error.message}`);
      });
    if (answer.success === true) return answer;
    const codes = (answer.errors ?? []).map(({ code }) => code);
    throw Object.assign(new Error(`${path}: Cloudflare refused with ${[status, ...codes].join(", ")}`), { codes });
  };

  const one = async (path) => {
    const { result } = await ask(path);
    if (result === null || typeof result !== "object") throw new Error(`${path}: Cloudflare gave no answer`);
    return result;
  };

  const all = async (path, listed = (result) => result) => {
    const found = new Map();
    for (let page = 1; ; page++) {
      const { result, result_info } = await ask(path, `?per_page=100&page=${page}`);
      const items = listed(result);
      if (!Array.isArray(items) || items.some(({ id }) => !id)) throw new Error(`${path}: Cloudflare gave no list`);
      const before = found.size;
      for (const item of items) found.set(item.id, item);
      const total = result_info?.total_count ?? Infinity;
      if (found.size > before && found.size < total) continue;
      if (found.size < total && total !== Infinity) throw new Error(`${path}: Cloudflare gave ${found.size} of ${total}`);
      return [...found.values()];
    }
  };

  return { all, one };
}

const versionsOf = (deployments) => deployments.flatMap(({ versions }) => versions.map(({ version_id }) => version_id));

const movedHere = (exports) =>
  Object.values(exports ?? {})
    .filter(({ transfer_from }) => transfer_from)
    .map(({ transfer_from }) => ({ type: "durable_object_namespace", script_name: transfer_from }));

const isAfter = (since) => ({ created_on }) => Date.parse(created_on) >= since;

const readings = ({ one }, worker, versions, when) =>
  [...versions].map((version) => ({
    when,
    read: async () => {
      const { bindings, exports } = await one(`workers/workers/${worker}/versions/${version}`);
      return [...(bindings ?? []), ...movedHere(exports)];
    },
  }));

async function deployments(api, { id, name, deployed_on }, since) {
  if (deployed_on === null) return [];
  const listed = await api.all(`workers/scripts/${name}/deployments`, (result) => result?.deployments);
  if (listed.length === 0) throw new Error("Cloudflare names no deployment");

  const newestFirst = listed.toSorted((a, b) => Date.parse(b.created_on) - Date.parse(a.created_on));
  const recent = newestFirst.filter(isAfter(since));
  const now = new Set(versionsOf(newestFirst.slice(0, 1)));
  const earlier = new Set(versionsOf(newestFirst.slice(0, recent.length + 1))).difference(now);
  return [...readings(api, id, now, "now"), ...readings(api, id, earlier, inTheLastHours)];
}

async function versions(api, { id, subdomain }, since) {
  const made = await api.all(`workers/workers/${id}/versions`);
  const recent = new Set(made.filter(isAfter(since)).map(({ id }) => id));
  const open = new Set(made.filter(({ urls }) => subdomain?.previews_enabled !== false && urls?.length > 0).map(({ id }) => id));
  return [...readings(api, id, recent, inTheLastHours), ...readings(api, id, open.difference(recent), "at the address of a version")];
}

async function previews({ all, one }, { id }) {
  const made = await all(`workers/workers/${id}/previews`);
  return made.map((preview) => ({
    when: `in the preview ${preview.name}`,
    read: async () => {
      try {
        const { env, exports } = await one(`workers/workers/${id}/previews/${preview.id}/deployments/latest`);
        return [...Object.values(env ?? {}), ...movedHere(exports)];
      } catch (error) {
        if (error.codes?.some((code) => withoutDeployment.has(code))) return [];
        throw error;
      }
    },
  }));
}

async function consumers(_, { references }) {
  return [{ when: "now", read: async () => references.queues.map(({ queue_name }) => ({ type: "queue", queue_name })) }];
}

export async function checkStorage({ given, api, now, say }) {
  const said = new Set();
  const report = (title, text) => {
    const line = `::error title=${title}::${printable(text)}`;
    if (!said.has(line)) say(line);
    said.add(line);
  };
  const missing = (what, message) => report("Something may be missing here", `${what}: ${message}`);
  const attempt = async (what, action) => {
    try {
      return await action();
    } catch ({ message }) {
      missing(what, message);
    }
  };

  const since = now - hours * 60 * 60 * 1000;
  const workers = await api.all("workers/workers");
  const namespaces = await attempt("Durable Objects", () => api.all("workers/durable_objects/namespaces"));
  const owners = namespaces && new Map(namespaces.map(({ id, script }) => [id, script]));
  const names = new Map(Object.values(given.ids).flatMap((ids) => Object.entries(ids).map(([name, id]) => [id, name])));

  const notGiven = (worker, binding) => {
    const { type } = binding;
    if (withoutStorage.has(type)) return [];
    if (!Object.hasOwn(reached, type)) return [`${type}, which this check cannot compare`];
    const target = reached[type](binding, worker, owners);
    const allowed = [...(given.workers[worker]?.[type] ?? []), ...(reachesItself.has(type) ? [worker] : [])];
    return allowed.includes(target) ? [] : [`${type} ${names.get(target) ?? target}`];
  };

  const listed = new Set(workers.map(({ name }) => name));
  for (const name of new Set(Object.keys(given.workers)).difference(listed)) missing(name, "Cloudflare does not list this Worker");

  for (const worker of workers) {
    for (const places of [consumers, deployments, versions, previews]) {
      const found = (await attempt(worker.name, () => places(api, worker, since))) ?? [];
      if (found.length > most) missing(worker.name, `only ${most} of ${found.length} ${places.name} were read`);
      for (const { when, read } of found.slice(0, most)) {
        const bindings = (await attempt(worker.name, read)) ?? [];
        for (const what of bindings.flatMap((binding) => notGiven(worker.name, binding))) {
          report("Storage that the files do not give", `${worker.name} reaches ${what}, ${when}`);
        }
      }
    }
  }
  if (said.size === 0) say("Each Worker reaches only what the files give it");
  return said.size === 0;
}

if (import.meta.main) {
  const { CLOUDFLARE_ACCOUNT_ID: account, CLOUDFLARE_API_TOKEN: token } = process.env;
  const given = JSON.parse(await readFile(process.argv[2], "utf8"));
  const isClean = await checkStorage({ given, api: cloudflare({ account, token, fetch }), now: Date.now(), say: console.log });
  process.exitCode = isClean ? 0 : 1;
}
