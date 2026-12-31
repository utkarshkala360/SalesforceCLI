#!/usr/bin/env node
// Ask the KB Bot from the terminal.
// Usage: node tools/kb-bot/ask.mjs "how do recordings get attached?" [--product callanchor]
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const { createIndex } = require("./engine.js");

const args = process.argv.slice(2);
const pi = args.indexOf("--product");
const product = pi >= 0 ? args.splice(pi, 2)[1] : undefined;
const question = args.join(" ");
if (!question) {
  console.error('Usage: node tools/kb-bot/ask.mjs "question" [--product <id>]');
  process.exit(1);
}

const dataFile = path.join(HERE, "kb-data.js");
if (!fs.existsSync(dataFile)) {
  console.error("No index yet. Run: node tools/kb-bot/build-index.mjs");
  process.exit(1);
}
const raw = fs.readFileSync(dataFile, "utf8");
const data = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1));
const index = createIndex(data);
const { results, query } = index.search(question, { product });

for (const [from, to] of query.typoFixes) console.log(`(searching ${to.map((t) => `"${t}"`).join(" / ")} for "${from}")`);
if (!results.length) {
  console.log("Nothing in the KB matches that.");
  process.exit(0);
}
results.forEach((r, i) => {
  const c = r.chunk;
  console.log(`\n${i + 1}. [${c.productName}] ${c.trail.join(" › ") || c.docTitle}`);
  console.log(`   ${c.path}${c.anchor ? "#" + c.anchor : ""}   score ${r.score.toFixed(1)}, ${Math.round(r.coverage * 100)}% of words`);
  for (const s of r.snippet) console.log("   > " + s.slice(0, 240));
});
