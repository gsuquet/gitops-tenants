import { readFile } from "node:fs/promises";
import { setTimeout } from "node:timers/promises";

const hours = 24;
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

const inDispatch = ({ dispatch_namespace }, name) => (dispatch_namespace ? `${name} in ${dispatch_namespace}` : name);
const reached = {
  artifacts: (binding) => binding.namespace,
  d1: (binding) => binding.database_id ?? binding.id,
  durable_object_namespace: (binding, worker) => inDispatch(binding, binding.script_name ?? worker),
  hyperdrive: (binding) => binding.id,
  kv_namespace: (binding) => binding.namespace_id,
  pipelines: (binding) => binding.stream ?? binding.pipeline,
  queue: (binding) => binding.queue_name,
  r2_bucket: ({ bucket_name, jurisdiction }) =>
    (jurisdiction ?? "default") === "default" ? bucket_name : `${bucket_name} in ${jurisdiction}`,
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
      if (found.size >= total || (total === Infinity && found.size === before)) return [...found.values()];
      if (found.size === before) throw new Error(`${path}: Cloudflare gave ${found.size} of ${total}`);
    }
  };

  return { all, one };
}

const versionsOf = (deployments) => deployments.flatMap(({ versions }) => versions.map(({ version_id }) => version_id));

const movedHere = (exports = {}) =>
  Object.values(exports)
    .filter(({ transfer_from }) => transfer_from)
    .map(({ transfer_from }) => ({ type: "durable_object_namespace", script_name: transfer_from }));

async function versions({ all, one }, { id, name, deployed_on, subdomain }, since) {
  const isRecent = ({ created_on }) => Date.parse(created_on) >= since;
  const made = await all(`workers/workers/${id}/versions`);
  const deployments = deployed_on ? await all(`workers/scripts/${name}/deployments`, (result) => result?.deployments) : [];
  if (deployed_on && deployments.length === 0) throw new Error("Cloudflare names no deployment");

  const newestFirst = deployments.toSorted((a, b) => Date.parse(b.created_on) - Date.parse(a.created_on));
  const lastBefore = newestFirst.filter((deployment) => !isRecent(deployment)).slice(0, 1);
  const whens = new Map();
  const look = (ids, when) => ids.filter((version) => !whens.has(version)).forEach((version) => whens.set(version, when));
  look(versionsOf(newestFirst.slice(0, 1)), "now");
  look(versionsOf([...newestFirst.filter(isRecent), ...lastBefore]), `in the last ${hours} hours`);
  look(made.filter(isRecent).map(({ id }) => id), `in the last ${hours} hours`);
  look(made.filter(({ urls }) => subdomain?.previews_enabled && urls?.length > 0).map(({ id }) => id), "at the address of a version");

  return [...whens].map(([version, when]) => ({
    when,
    read: async () => {
      const { bindings = [], exports } = await one(`workers/workers/${id}/versions/${version}`);
      return [...bindings, ...movedHere(exports)];
    },
  }));
}

async function previews({ all, one }, { id }) {
  const made = await all(`workers/workers/${id}/previews`);
  return made.map((preview) => ({
    when: `in the preview ${preview.name}`,
    read: async () => {
      try {
        const { env = {}, exports } = await one(`workers/workers/${id}/previews/${preview.id}/deployments/latest`);
        return [...Object.values(env), ...movedHere(exports)];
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
  const names = new Map(Object.values(given.ids).flatMap((ids) => Object.entries(ids).map(([name, id]) => [id, name])));
  const notGiven = (worker, binding) => {
    const { type } = binding;
    if (withoutStorage.has(type)) return [];
    if (!Object.hasOwn(reached, type)) return [`${type}, which this check cannot compare`];
    const target = reached[type](binding, worker);
    const allowed = [...(given.workers[worker]?.[type] ?? []), ...(reachesItself.has(type) ? [worker] : [])];
    return allowed.includes(target) ? [] : [`${type} ${names.get(target) ?? target}`];
  };

  const said = new Set();
  const report = (title, text) => {
    const line = `::error title=${title}::${printable(text)}`;
    if (!said.has(line)) say(line);
    said.add(line);
  };

  for (const worker of await api.all("workers/workers")) {
    const missing = ({ message }) => report("Something may be missing here", `${worker.name}: ${message}`);
    for (const places of [consumers, versions, previews]) {
      const found = (await places(api, worker, now - hours * 60 * 60 * 1000).catch(missing)) ?? [];
      if (found.length > most) missing(new Error(`only ${most} of ${found.length} ${places.name} were read`));
      for (const { when, read } of found.slice(0, most)) {
        const bindings = (await read().catch(missing)) ?? [];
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
