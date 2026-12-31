# KB Bot

A support chatbot for the internal team that answers from the product KB in `products/`. It doesn't call an LLM, use an API or need a server: it finds the sections of the markdown docs that best match a question and quotes them, with a link to the source file.

## Use it

```bash
node tools/kb-bot/build-index.mjs     # run again whenever the KB changes
open tools/kb-bot/index.html          # or double-click the file
```

From the terminal:

```bash
node tools/kb-bot/ask.mjs "user can't see the WhatsApp report"
node tools/kb-bot/ask.mjs "transfer a call" --product cti
```

To share a question, add it to the page URL: `index.html?q=error 131049`.

## How it finds answers

1. **Indexing** (`build-index.mjs`): every `.md` file under the folders in `config.json` is split at its headings (`#` to `####`). Each section keeps its heading trail, for example "Call Anchor › Troubleshooting". Sections longer than about 2,200 characters are split at blank lines. The result is written to `kb-data.js` (generated, not in git).
2. **Ranking** (`engine.js`): BM25 keyword ranking. Words in a section's headings and document title count for more than words in its body. On top of that:
   - **Synonyms** from `config.json`: "permset" also finds "permission set", "issue" also finds "error" and "fail".
   - **Fuzzy matching**: a word that isn't in the KB is matched to near spellings and to words it starts:
     - typos, including swapped letters and a wrong first letter: "recrod" finds "record", "ecsign" finds "esign"
     - one wrong letter for 3–6 letter words, two for 7 or more: "utilty" finds "utility"
     - unfinished words: "dispo" finds "disposition", "cal" finds "call"
     Fuzzy matches count for less than exact ones, and the page says which words it searched for instead. Corrected words also trigger synonyms and product detection.
   - **Product detection**: naming a product or its namespace ("CTI", "x360dc", "tdc_tsw") ranks that product's sections higher. The menu at the top limits the search to one product.
   - **Salesforce API names** like `x360dc__Template__c` match whole and by their parts.
3. **Answer**: the top section's two best-matching sentences are shown as the answer, with the full section and up to five other sections below. If the best section matches fewer than half the question's words, the bot says it didn't find a clear answer and lists the closest sections instead.

## Tuning

Everything you are likely to change is in `config.json`:

- `include` / `exclude`: folders to index. The InstantDocs session logs are excluded because they are long transcripts that crowd out the KB pages.
- `products`: names and aliases used to detect a product in a question.
- `synonyms`: groups of words or phrases that mean the same thing. When the bot misses a question the team asks, add the team's wording here as a synonym of the words the KB uses. This fixes most misses.

Run `build-index.mjs` after any change.

## Limits

- It quotes the docs; it doesn't write new text or combine facts from several sections. If the answer isn't written down in `products/`, the bot can't give it.
- Matching is by words, not meaning. A question worded very differently from the docs needs a synonym entry.
- `customers/*/docs/` isn't indexed, because customer notes can hold customer-specific details. Add it to `include` only if everyone who uses the bot may see them.
