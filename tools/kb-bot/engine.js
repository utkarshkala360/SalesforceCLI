/*
 * KB Bot search engine. No LLM: BM25 keyword ranking over markdown sections,
 * plus synonyms, typo tolerance and product detection.
 * Shared by the browser page (window.KBEngine) and the Node CLI (require).
 */
(function (root) {
  "use strict";

  const STOP = new Set(
    (
      "a an and are as at be been but by can could do does did for from has have how i if in into is it its " +
      "me my no not of on or our so that the their them then there these they this to was we what when where " +
      "which who why will with you your should would any all about after before up out also just get got"
    ).split(" ")
  );

  // Small suffix stemmer: enough to match "recordings" with "recording" and "deployed" with "deploy".
  function stem(w) {
    if (w.length <= 3 || /\d/.test(w)) return w;
    if (w.endsWith("ies") && w.length > 4) return w.slice(0, -3) + "y";
    if (w.endsWith("ing") && w.length > 5) return w.slice(0, -3);
    if (w.endsWith("ed") && w.length > 4) return w.slice(0, -2);
    if (/(ses|xes|ches|shes)$/.test(w)) return w.slice(0, -2);
    if (w.endsWith("s") && !w.endsWith("ss") && !w.endsWith("us")) return w.slice(0, -1);
    return w;
  }

  // Salesforce API names (x360dc__Template__c) stay whole and are also split into parts.
  function tokenize(text) {
    const out = [];
    const words = String(text).toLowerCase().match(/[a-z0-9][a-z0-9_]*/g) || [];
    for (const w of words) {
      if (w.includes("_")) {
        out.push(w.replace(/_+$/, ""));
        for (const p of w.split("_")) if (p.length > 1 && !STOP.has(p)) out.push(stem(p));
      } else if (!STOP.has(w) && w.length > 1) {
        out.push(stem(w));
      }
    }
    return out;
  }

  function stripMarkdown(md) {
    return md
      .replace(/```[\s\S]*?```/g, (m) => m.replace(/```\w*/g, " "))
      .replace(/!\[[^\]]*\]\([^)]*\)/g, " ")
      .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
      .replace(/[#>*`|]/g, " ");
  }

  // Edit distance that also counts two swapped letters ("recrod") as one edit.
  // Returns Infinity as soon as the distance must exceed max.
  function editDistance(a, b, max) {
    if (Math.abs(a.length - b.length) > max) return Infinity;
    let prev2 = null;
    let prev = Array.from({ length: b.length + 1 }, (_, i) => i);
    for (let i = 1; i <= a.length; i++) {
      const cur = [i];
      let rowMin = i;
      for (let j = 1; j <= b.length; j++) {
        let v = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
        if (prev2 && i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) v = Math.min(v, prev2[j - 2] + 1);
        cur[j] = v;
        if (v < rowMin) rowMin = v;
      }
      if (rowMin > max) return Infinity;
      prev2 = prev;
      prev = cur;
    }
    return prev[b.length] <= max ? prev[b.length] : Infinity;
  }

  const FIELD_WEIGHT = { heading: 3, title: 2, body: 1 };
  const K1 = 1.2;
  const B = 0.75;

  function createIndex(data) {
    const chunks = data.chunks;
    const df = new Map();
    let totalLen = 0;

    for (const c of chunks) {
      const tf = new Map();
      const add = (tokens, w) => {
        for (const t of tokens) tf.set(t, (tf.get(t) || 0) + w);
      };
      add(tokenize(c.docTitle + " " + c.productName), FIELD_WEIGHT.title);
      add(tokenize(c.trail.join(" ")), FIELD_WEIGHT.heading);
      const bodyTokens = tokenize(stripMarkdown(c.text));
      add(bodyTokens, FIELD_WEIGHT.body);
      c._head = new Set(tokenize(c.docTitle + " " + c.trail.join(" ")));
      c._tf = tf;
      c._len = bodyTokens.length + 10;
      c._seq = " " + bodyTokens.join(" ") + " ";
      totalLen += c._len;
      for (const t of tf.keys()) df.set(t, (df.get(t) || 0) + 1);
    }

    const N = chunks.length;
    const avgLen = totalLen / Math.max(N, 1);
    const vocab = Array.from(df.keys());

    // Synonym groups: every phrase in a group stands for the others.
    const synGroups = (data.synonyms || []).map((g) => g.map((p) => tokenize(p).join(" ")).filter(Boolean));
    const productAliases = (data.products || []).map((p) => ({
      id: p.id,
      name: p.name,
      aliases: p.aliases.map((a) => tokenize(a).join(" ")).filter(Boolean)
    }));

    function idf(t) {
      const d = df.get(t) || 0;
      return Math.log(1 + (N - d + 0.5) / (d + 0.5));
    }

    // Words the KB doesn't contain are matched to near spellings and to longer words they start.
    // Each candidate gets a weight below 1, so exact matches still rank first.
    function fuzzyTerms(t) {
      if (/\d/.test(t) || t.length < 3) return [];
      const max = t.length >= 7 ? 2 : 1;
      const short = t.length === 3;
      const typos = [];
      const prefixes = [];
      for (const v of vocab) {
        if (v.length > t.length && v.startsWith(t)) {
          // Skip long API names unless the user typed one: "what" shouldn't expand to whatsapp_profile_name__c.
          if (!v.includes("_") || t.includes("_")) prefixes.push({ term: v, w: 0.6, df: df.get(v) });
          continue;
        }
        // Three-letter words only get typo fixes that keep the first letter ("tsk" -> "task").
        if (v.length < 3 || (short && v[0] !== t[0])) continue;
        const d = editDistance(t, v, max);
        if (d === Infinity) continue;
        // A wrong first letter is rarer than a later slip: rank those candidates lower.
        // For short words a dropped letter ("tsk" -> "task") is likelier than a wrong one ("tsk" -> "tsw").
        const cost = d + (v[0] === t[0] ? 0 : 0.5) + (short && v.length === t.length ? 0.25 : 0);
        typos.push({ term: v, w: d === 1 ? 0.75 : 0.55, cost, df: df.get(v) });
      }
      typos.sort((a, b) => a.cost - b.cost || b.df - a.df);
      prefixes.sort((a, b) => b.df - a.df);
      // A short word that starts real words is probably unfinished ("cal" -> "call"), not misspelled.
      if (short && prefixes.length) typos.length = 0;
      // Keep a second spelling only if the KB uses it nearly as often: drops typos in the KB itself.
      const best = typos[0];
      return [
        ...typos.filter((c) => c === best || (c.cost === best.cost && c.df >= best.df * 0.3)).slice(0, 2),
        ...prefixes.slice(0, 3)
      ];
    }

    function expand(query) {
      const base = Array.from(new Set(tokenize(query)));
      const terms = new Map(); // term -> {w, origin}
      const put = (t, w, origin) => {
        const prev = terms.get(t);
        if (!prev || prev.w < w) terms.set(t, { w, origin });
      };
      const typoFixes = [];
      const corrected = [];

      for (const t of base) {
        if (df.has(t)) {
          put(t, 1, t);
          corrected.push(t);
          continue;
        }
        const cands = fuzzyTerms(t);
        if (!cands.length) {
          put(t, 1, t);
          corrected.push(t);
          continue;
        }
        for (const c of cands) put(c.term, c.w, t);
        typoFixes.push([t, cands.map((c) => c.term)]);
        corrected.push(cands[0].term);
      }
      const qstr = " " + corrected.join(" ") + " ";
      for (const group of synGroups) {
        const hit = group.find((p) => qstr.includes(" " + p + " "));
        if (!hit) continue;
        for (const p of group) {
          if (p === hit) continue;
          for (const t of p.split(" ")) if (!terms.has(t)) put(t, 0.5, base[corrected.indexOf(hit.split(" ")[0])] || hit.split(" ")[0]);
        }
      }

      const products = productAliases
        .filter((p) => p.aliases.some((a) => qstr.includes(" " + a + " ")))
        .map((p) => p.id);

      return { base, terms, typoFixes, products };
    }

    function search(query, opts) {
      opts = opts || {};
      const limit = opts.limit || 5;
      const q = expand(query);
      if (!q.terms.size) return { results: [], query: q };

      const baseOrigins = new Set(q.base);
      const scored = [];
      for (const c of chunks) {
        if (opts.product && c.product !== opts.product) continue;
        let s = 0;
        const matchedOrigins = new Set();
        for (const [t, info] of q.terms) {
          const f = c._tf.get(t);
          if (!f) continue;
          s += info.w * idf(t) * ((f * (K1 + 1)) / (f + K1 * (1 - B + (B * c._len) / avgLen)));
          matchedOrigins.add(info.origin);
        }
        if (s <= 0) continue;

        let covered = 0;
        for (const o of baseOrigins) if (matchedOrigins.has(o)) covered++;
        const coverage = baseOrigins.size ? covered / baseOrigins.size : 0;

        // A question that matches the section's title or headings is usually about that section.
        let inHead = 0;
        for (const [t, info] of q.terms) if (info.w >= 0.7 && c._head.has(t)) inHead++;
        s *= 1 + (0.8 * inHead) / Math.max(baseOrigins.size, 1);

        // Reward sections where query words appear next to each other.
        for (let i = 0; i < q.base.length - 1; i++) {
          if (c._seq.includes(" " + q.base[i] + " " + q.base[i + 1] + " ")) s *= 1.15;
        }
        if (q.products.length && !opts.product) s *= q.products.includes(c.product) ? 1.6 : 0.8;

        scored.push({ chunk: c, score: s * (0.4 + 0.6 * coverage), coverage });
      }

      scored.sort((a, b) => b.score - a.score);

      // At most two sections from the same file, so results cover more ground.
      const perFile = new Map();
      const results = [];
      for (const r of scored) {
        const n = perFile.get(r.chunk.path) || 0;
        if (n >= 2) continue;
        perFile.set(r.chunk.path, n + 1);
        results.push(r);
        if (results.length >= limit) break;
      }
      for (const r of results) r.snippet = bestSentences(r.chunk, q.terms);
      return { results, query: q };
    }

    function bestSentences(chunk, terms) {
      const parts = chunk.text
        .replace(/```[\s\S]*?```/g, " ")
        .split(/\n+|(?<!\b(?:e\.g|i\.e|etc|vs)\.)(?<=[.!?])\s+(?=[A-Z`*])/)
        .map((s) => s.trim())
        .filter((s) => s.length > 20 && !/^\|?\s*-{3,}/.test(s));
      const scoredParts = parts.map((s, i) => {
        let sc = 0;
        for (const t of new Set(tokenize(stripMarkdown(s)))) {
          const info = terms.get(t);
          if (info) sc += info.w * idf(t);
        }
        return { s, i, sc };
      });
      const top = scoredParts
        .filter((p) => p.sc > 0)
        .sort((a, b) => b.sc - a.sc)
        .slice(0, 2)
        .sort((a, b) => a.i - b.i)
        .map((p) => p.s);
      return top.length ? top : parts.slice(0, 1);
    }

    return { search, tokenize, stats: { chunks: N, terms: vocab.length } };
  }

  const api = { createIndex, tokenize, stem };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.KBEngine = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
