#!/usr/bin/env node
// Builds kb-data.js for the KB Bot: splits every markdown file under the
// configured folders into sections at their headings.
// Usage: node tools/kb-bot/build-index.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, "../..");
const config = JSON.parse(fs.readFileSync(path.join(HERE, "config.json"), "utf8"));

const MAX_CHARS = 2200; // longer sections are split at blank lines
const TARGET_CHARS = 1400;
const MIN_CHARS = 40;

const excluded = (rel) => config.exclude.some((e) => rel === e || rel.startsWith(e + "/"));

function walk(dir, out) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const abs = path.join(dir, entry.name);
    const rel = path.relative(REPO, abs).split(path.sep).join("/");
    if (excluded(rel) || entry.name.startsWith(".")) continue;
    if (entry.isDirectory()) walk(abs, out);
    else if (entry.name.endsWith(".md")) out.push(rel);
  }
  return out;
}

const slug = (s) =>
  s
    .toLowerCase()
    .replace(/[`*_]/g, "")
    .replace(/[^a-z0-9\s-]/g, "")
    .trim()
    .replace(/\s+/g, "-");

const productNames = Object.fromEntries(config.products.map((p) => [p.id, p.name]));

function splitLong(text) {
  if (text.length <= MAX_CHARS) return [text];
  const blocks = [];
  let cur = [];
  let inFence = false;
  for (const line of text.split("\n")) {
    if (/^\s*```/.test(line)) inFence = !inFence;
    cur.push(line);
    if (!inFence && line.trim() === "" && cur.join("\n").length >= TARGET_CHARS) {
      blocks.push(cur.join("\n").trim());
      cur = [];
    }
  }
  if (cur.join("\n").trim()) blocks.push(cur.join("\n").trim());
  return blocks;
}

function chunkFile(rel) {
  const md = fs.readFileSync(path.join(REPO, rel), "utf8");
  const parts = rel.split("/");
  const product = parts[0] === "products" ? parts[1] : parts[0];
  const h1 = md.match(/^#\s+(.+)$/m);
  const docTitle = h1 ? h1[1].trim() : path.basename(rel, ".md");

  const chunks = [];
  const stack = []; // [{level, text}]
  let body = [];
  let inFence = false;

  const flush = () => {
    const text = body.join("\n").trim();
    body = [];
    if (text.replace(/\s/g, "").length < MIN_CHARS) return;
    const trail = stack.map((h) => h.text);
    const anchor = stack.length ? slug(stack[stack.length - 1].text) : "";
    const pieces = splitLong(text);
    pieces.forEach((piece, i) => {
      chunks.push({
        path: rel,
        product,
        productName: productNames[product] || product,
        docTitle,
        trail: i ? [...trail, `(part ${i + 1})`] : trail,
        anchor,
        text: piece
      });
    });
  };

  for (const line of md.split("\n")) {
    if (/^\s*```/.test(line)) inFence = !inFence;
    const h = !inFence && line.match(/^(#{1,4})\s+(.+?)\s*#*\s*$/);
    if (h) {
      flush();
      const level = h[1].length;
      while (stack.length && stack[stack.length - 1].level >= level) stack.pop();
      stack.push({ level, text: h[2].replace(/`/g, "").replace(/\\(.)/g, "$1") });
    } else {
      body.push(line);
    }
  }
  flush();
  return chunks;
}

const files = config.include.flatMap((d) => walk(path.join(REPO, d), []));
const chunks = files.flatMap(chunkFile).map((c, i) => ({ id: i, ...c }));

const data = {
  builtAt: new Date().toISOString(),
  files: files.length,
  products: config.products,
  synonyms: config.synonyms,
  chunks
};

const outFile = path.join(HERE, "kb-data.js");
fs.writeFileSync(outFile, "window.KB_DATA = " + JSON.stringify(data) + ";\n");
const kb = (fs.statSync(outFile).size / 1024).toFixed(0);
console.log(`KB Bot index: ${files.length} files, ${chunks.length} sections, ${kb} KB -> ${path.relative(REPO, outFile)}`);
