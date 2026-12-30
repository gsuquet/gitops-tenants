import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { checkStorage, cloudflare } from "./storage.mjs";

const now = Date.parse("2026-12-30T12:00:00Z");
const today = "2026-12-30T01:00:00.000000Z";
const before = "2026-12-02T00:00:00.000000Z";
const longBefore = "2026-12-01T00:00:00.000000Z";

const given = {
  ids: { d1: { orders: "id-of-orders", pages: "id-of-pages" }, kv_namespace: {} },
  workers: {
    shop: { d1: ["id-of-orders"], r2_bucket: ["photos"], queue: ["mail"], service: ["shop"], durable_object_namespace: ["shop"] },
    diary: { d1: ["id-of-pages"] },
  },
};

const example = () => ({
  "workers/durable_objects/namespaces": [
    { id: "rooms-of-shop", script: "shop", class: "Room" },
    { id: "rooms-of-diary", script: "diary", class: "Room" },
  ],
  "workers/workers": [
    { id: "1", name: "shop", deployed_on: before, references: { queues: [{ queue_name: "mail" }] } },
    { id: "2", name: "shop-previews", deployed_on: null, references: { queues: [] } },
    { id: "4", name: "diary", deployed_on: null, references: { queues: [] } },
  ],
  "workers/workers/4/versions": [],
  "workers/workers/4/previews": [],
  "workers/workers/1/versions": [
    { id: "new", created_on: today },
    { id: "running", created_on: before },
    { id: "old", created_on: before },
  ],
  "workers/workers/1/versions/new": { id: "new" },
  "workers/workers/1/versions/running": {
    id: "running",
    bindings: [
      { type: "d1", database_id: "id-of-orders" },
      { type: "r2_bucket", bucket_name: "photos" },
      { type: "queue", queue_name: "mail" },
      { type: "service", service: "shop" },
      { type: "durable_object_namespace", class_name: "Room", namespace_id: "rooms-of-shop" },
      { type: "plain_text", text: "a value" },
      { type: "secret_text" },
    ],
  },
  "workers/scripts/shop/deployments": {
    deployments: [
      { id: "d2", created_on: before, versions: [{ version_id: "running" }] },
      { id: "d1", created_on: longBefore, versions: [{ version_id: "old" }] },
    ],
  },
  "workers/workers/1/previews": [],
  "workers/workers/2/versions": [],
  "workers/workers/2/previews": [
    { id: "p1", name: "pr-1" },
    { id: "p2", name: "pr-2" },
    { id: "p3", name: "pr-3" },
  ],
  "workers/workers/2/previews/p1/deployments/latest": { env: { VERSION: { type: "version_metadata" } } },
});

const refusal = (code) => ({ status: 400, answer: { success: false, errors: [{ code, message: "a value" }], result: null } });
const refusals = {
  "workers/workers/2/previews/p2/deployments/latest": refusal(10222),
  "workers/workers/2/previews/p3/deployments/latest": refusal(10025),
};

const list = (items, page) => ({ result: items.slice(page - 1, page), result_info: { total_count: items.length } });

const answering = (answers) => async (address, { headers }) => {
  assert.equal(headers.Authorization, "Bearer a-key");
  const { pathname, searchParams } = new URL(address);
  const path = pathname.replace("/client/v4/accounts/an-account/", "");
  const found = answers[path];
  const { status, answer } = found
    ? { status: 200, answer: { success: true, ...(Array.isArray(found) ? list(found, Number(searchParams.get("page"))) : { result: found }) } }
    : (refusals[path] ?? refusal(10000));
  return Response.json(answer, { status });
};

const check = async (answers) => {
  const lines = [];
  const api = cloudflare({ account: "an-account", token: "a-key", fetch: answering(answers) });
  const isClean = await checkStorage({ given, api, now, say: (line) => lines.push(line) });
  assert.equal(isClean, lines.every((line) => !line.startsWith("::error")));
  const under = (title) => lines.filter((line) => line.startsWith(`::error title=${title}::`)).map((line) => line.replace(/^::.*?::/, ""));
  return { findings: under("Storage that the files do not give"), unanswered: under("Something may be missing here") };
};

const withBinding = (binding) => {
  const answers = example();
  answers["workers/workers/1/versions/running"].bindings.push(binding);
  return answers;
};

test("it accepts what the files give", async () => {
  assert.deepEqual(await check(example()), { findings: [], unanswered: [] });
});

for (const [binding, finding] of [
  [{ type: "r2_bucket", bucket_name: "terraform-state" }, "r2_bucket terraform-state"],
  [{ type: "r2_bucket", bucket_name: "photos", jurisdiction: "eu" }, "r2_bucket photos in eu"],
  [{ type: "d1", database_id: "id-of-pages" }, "d1 pages"],
  [{ type: "d1", id: "id-of-nothing" }, "d1 id-of-nothing"],
  [{ type: "kv_namespace", namespace_id: "id-of-cache" }, "kv_namespace id-of-cache"],
  [{ type: "queue", queue_name: "letters" }, "queue letters"],
  [{ type: "hyperdrive", id: "id-of-ledger" }, "hyperdrive id-of-ledger"],
  [{ type: "pipelines", pipeline: "id-of-visits" }, "pipelines id-of-visits"],
  [{ type: "artifacts", namespace: "drafts" }, "artifacts drafts"],
  [{ type: "service", service: "diary" }, "service diary"],
  [{ type: "workflow", workflow_name: "send", script_name: "diary" }, "workflow diary"],
  [{ type: "durable_object_namespace", script_name: "diary" }, "durable_object_namespace diary"],
  [{ type: "durable_object_namespace", class_name: "Room", namespace_id: "rooms-of-diary" }, "durable_object_namespace diary"],
  [{ type: "durable_object_namespace", namespace_id: "rooms-of-nobody" }, "durable_object_namespace rooms-of-nobody"],
  [{ type: "durable_object_namespace", script_name: "shop", dispatch_namespace: "all" }, "durable_object_namespace shop in all"],
  [{ type: "pipelines", stream: "id-of-visits" }, "pipelines id-of-visits"],
  [{ type: "ai" }, "ai, which this check cannot compare"],
  [{ type: "analytics_engine", dataset: "visits" }, "analytics_engine, which this check cannot compare"],
  [{ type: "images" }, "images, which this check cannot compare"],
  [{ type: "inherit" }, "inherit, which this check cannot compare"],
  [{ type: "k2", stream: "events" }, "k2, which this check cannot compare"],
  [{ type: "dispatch_namespace", namespace: "all" }, "dispatch_namespace, which this check cannot compare"],
  [{ type: "ai_search", instance_name: "words" }, "ai_search, which this check cannot compare"],
  [{ type: "secrets_store_secret", secret_name: "key" }, "secrets_store_secret, which this check cannot compare"],
  [{ type: "worker_loader" }, "worker_loader, which this check cannot compare"],
  [{ type: "vectorize", index_name: "words" }, "vectorize, which this check cannot compare"],
  [{ type: "constructor" }, "constructor, which this check cannot compare"],
  [{ type: "queue", queue_name: "a\n::warning::b" }, "queue a?::warning::b"],
]) {
  test(`it names ${finding}`, async () => {
    assert.deepEqual((await check(withBinding(binding))).findings, [`shop reaches ${finding}, now`]);
  });
}

test("it accepts a bucket of the usual jurisdiction", async () => {
  const { findings } = await check(withBinding({ type: "r2_bucket", bucket_name: "photos", jurisdiction: "default" }));
  assert.deepEqual(findings, []);
});

test("it names what a version of today reaches, though it never ran", async () => {
  const answers = example();
  answers["workers/workers/1/versions/new"].bindings = [{ type: "d1", database_id: "id-of-pages" }];
  assert.deepEqual((await check(answers)).findings, ["shop reaches d1 pages, in the last 24 hours"]);
});

const oldVersionReachesPages = () => {
  const answers = example();
  answers["workers/workers/1/versions/old"] = { id: "old", bindings: [{ type: "d1", database_id: "id-of-pages" }] };
  return answers;
};

test("it leaves an old version alone, that no longer runs", async () => {
  assert.deepEqual(await check(oldVersionReachesPages()), { findings: [], unanswered: [] });
});

test("it names what an old version reached when it was deployed again today", async () => {
  const answers = oldVersionReachesPages();
  const { deployments } = answers["workers/scripts/shop/deployments"];
  deployments.push({ id: "d3", created_on: "2026-12-30T02:00:00Z", versions: [{ version_id: "old" }] });
  deployments.push({ id: "d4", created_on: "2026-12-30T03:00:00Z", versions: [{ version_id: "running" }] });
  assert.deepEqual((await check(answers)).findings, ["shop reaches d1 pages, in the last 24 hours"]);
});

test("it names what a version reached until another one took its place today", async () => {
  const answers = oldVersionReachesPages();
  const { deployments } = answers["workers/scripts/shop/deployments"];
  deployments[0].created_on = today;
  assert.deepEqual((await check(answers)).findings, ["shop reaches d1 pages, in the last 24 hours"]);
});

test("it names what an old version reaches at its own address", async () => {
  const answers = oldVersionReachesPages();
  answers["workers/workers/1/versions"][2].urls = ["https://old-shop.example.com"];
  answers["workers/workers"][0].subdomain = { previews_enabled: false };
  assert.deepEqual((await check(answers)).findings, []);
  answers["workers/workers"][0].subdomain = { previews_enabled: true };
  assert.deepEqual((await check(answers)).findings, ["shop reaches d1 pages, at the address of a version"]);
  delete answers["workers/workers"][0].subdomain;
  assert.deepEqual((await check(answers)).findings, ["shop reaches d1 pages, at the address of a version"]);
});

test("it names the Durable Objects that a Worker takes over", async () => {
  const answers = example();
  answers["workers/workers/1/versions/running"].exports = { Room: { type: "durable-object", state: "expecting-transfer", transfer_from: "diary" } };
  answers["workers/workers/2/previews/p1/deployments/latest"].exports = { Room: { transfer_from: "shop" } };
  assert.deepEqual((await check(answers)).findings, [
    "shop reaches durable_object_namespace diary, now",
    "shop-previews reaches durable_object_namespace shop, in the preview pr-1",
  ]);
});

test("it names what runs, though Cloudflare does not say that it was deployed", async () => {
  const answers = withBinding({ type: "queue", queue_name: "letters" });
  delete answers["workers/workers"][0].deployed_on;
  assert.deepEqual((await check(answers)).findings, ["shop reaches queue letters, now"]);
});

test("it names a queue whose messages a Worker gets", async () => {
  const answers = example();
  answers["workers/workers"][0].references.queues.push({ queue_name: "letters" });
  assert.deepEqual((await check(answers)).findings, ["shop reaches queue letters, now"]);
});

test("it names all storage of a preview", async () => {
  const answers = example();
  answers["workers/workers/2/previews/p1/deployments/latest"].env.DB = { type: "d1", database_id: "id-of-orders" };
  assert.deepEqual((await check(answers)).findings, ["shop-previews reaches d1 orders, in the preview pr-1"]);
});

test("it names all storage of a Worker without a file, except its own", async () => {
  const answers = example();
  answers["workers/workers"].push({ id: "3", name: "stranger", deployed_on: null, references: { queues: [{ queue_name: "mail" }] } });
  answers["workers/workers/3/versions"] = [{ id: "v", created_on: today }];
  answers["workers/workers/3/previews"] = [];
  answers["workers/workers/3/versions/v"] = {
    bindings: [
      { type: "d1", database_id: "id-of-orders" },
      { type: "durable_object_namespace", class_name: "Room" },
      { type: "workflow", workflow_name: "send" },
      { type: "service", service: "stranger" },
    ],
  };
  assert.deepEqual(await check(answers), {
    findings: ["stranger reaches queue mail, now", "stranger reaches d1 orders, in the last 24 hours"],
    unanswered: [],
  });
});

test("it still names what runs when another version is gone", async () => {
  const answers = withBinding({ type: "queue", queue_name: "letters" });
  delete answers["workers/workers/1/versions/new"];
  const { findings, unanswered } = await check(answers);
  assert.deepEqual(findings, ["shop reaches queue letters, now"]);
  assert.equal(unanswered.length, 1);
});

test("it reads what runs first, and says when it leaves out versions", async () => {
  const answers = withBinding({ type: "queue", queue_name: "letters" });
  const many = Array.from({ length: 101 }, (_, index) => `n${index}`);
  answers["workers/workers/1/versions"] = many.map((id) => ({ id, created_on: today }));
  for (const id of many) answers[`workers/workers/1/versions/${id}`] = { id };
  assert.deepEqual(await check(answers), {
    findings: ["shop reaches queue letters, now"],
    unanswered: ["shop: only 100 of 101 versions were read"],
  });
});

const ownerOf = (path) =>
  [["durable_objects", "Durable Objects"], ["/2/", "shop-previews"], ["/4/", "diary"]].find(([part]) => path.includes(part))?.[1] ?? "shop";

for (const path of Object.keys(example()).filter((path) => path !== "workers/workers")) {
  test(`it says when Cloudflare refuses ${path}, and still names the rest`, async () => {
    const answers = example();
    answers["workers/workers"][1].references.queues.push({ queue_name: "letters" });
    delete answers[path];
    assert.deepEqual(await check(answers), {
      findings: ["shop-previews reaches queue letters, now"],
      unanswered: [`${ownerOf(path)}: ${path}: Cloudflare refused with 400, 10000`],
    });
  });
}

test("it fails when Cloudflare refuses the list of the Workers", async () => {
  await assert.rejects(check({ "workers/durable_objects/namespaces": [] }), /workers\/workers: Cloudflare refused/);
});

const replying = (...replies) =>
  cloudflare({
    account: "an-account",
    token: "a-key",
    wait: async () => {},
    fetch: async () => {
      const { status = 200, ...answer } = replies.shift();
      return Response.json({ success: true, ...answer }, { status });
    },
  });

test("it reads each page, with a total or without", async () => {
  const [one, two] = [{ id: "1" }, { id: "2" }];
  const result_info = { total_count: 2 };
  assert.deepEqual(await replying({ result: [one], result_info }, { result: [two], result_info }).all("x"), [one, two]);
  assert.deepEqual(await replying({ result: [one] }, { result: [two] }, { result: [] }).all("x"), [one, two]);
  assert.deepEqual(await replying({ result: [one] }, { result: [one] }).all("x"), [one]);
  await assert.rejects(replying({ result: [one], result_info }, { result: [], result_info }).all("x"), /gave 1 of 2/);
  await assert.rejects(replying({ result: { items: [] } }).all("x"), /gave no list/);
});

test("it says when Cloudflare gives nothing", async () => {
  await assert.rejects(replying({ result: null }).one("x"), /gave no answer/);
});

test("it says when a Worker runs without a deployment", async () => {
  const answers = example();
  answers["workers/scripts/shop/deployments"].deployments = [];
  assert.deepEqual((await check(answers)).unanswered, ["shop: Cloudflare names no deployment"]);
});

test("it asks again when Cloudflare fails once, and no more", async () => {
  assert.deepEqual(await replying({ status: 503 }, { result: { id: "1" } }).one("x"), { id: "1" });
  await assert.rejects(replying({ status: 503 }, { status: 429 }).one("x"), /x: Cloudflare failed with 429/);
});

test("it says when Cloudflare leaves out a Worker of the files", async () => {
  const answers = example();
  answers["workers/workers"].pop();
  assert.deepEqual((await check(answers)).unanswered, ["diary: Cloudflare does not list this Worker"]);
});

test("it still names what runs when a list is refused, or a field is null", async () => {
  const answers = withBinding({ type: "queue", queue_name: "letters" });
  answers["workers/workers/1/versions/running"].exports = null;
  delete answers["workers/workers/1/versions"];
  assert.deepEqual((await check(answers)).findings, ["shop reaches queue letters, now"]);
});

test("the program fails when it names something, and passes when it does not", async () => {
  const folder = await mkdtemp(join(tmpdir(), "storage-"));
  try {
    const run = async (queues) => {
      const answers = {
        "workers/durable_objects/namespaces": [],
        "workers/workers": [{ id: "1", name: "shop", deployed_on: null, references: { queues } }],
        "workers/workers/1/versions": [],
        "workers/workers/1/previews": [],
      };
      await writeFile(join(folder, "given.json"), JSON.stringify({ ids: {}, workers: { shop: {} } }));
      await writeFile(
        join(folder, "fetch.mjs"),
        `const answers = ${JSON.stringify(answers)};
        globalThis.fetch = async (address) => {
          const result = answers[new URL(address).pathname.replace("/client/v4/accounts/an-account/", "")];
          return Response.json({ success: true, result, result_info: { total_count: result.length } });
        };`,
      );
      return spawnSync(
        process.execPath,
        ["--import", join(folder, "fetch.mjs"), join(import.meta.dirname, "storage.mjs"), join(folder, "given.json")],
        { encoding: "utf8", env: { CLOUDFLARE_ACCOUNT_ID: "an-account", CLOUDFLARE_API_TOKEN: "a-key" } },
      );
    };
    const clean = await run([]);
    assert.deepEqual([clean.status, clean.stdout], [0, "Each Worker reaches only what the files give it\n"]);
    const found = await run([{ queue_name: "mail" }]);
    assert.deepEqual([found.status, found.stdout], [1, "::error title=Storage that the files do not give::shop reaches queue mail, now\n"]);
  } finally {
    await rm(folder, { recursive: true });
  }
});
