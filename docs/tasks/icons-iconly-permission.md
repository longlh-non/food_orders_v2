---
executor: task-executor
scopes: [docs]
workKinds: [planning, documentation]
blockedBy: []
---

# Icons: get permission to use Iconly v3 Free, or pick another set

First of three cards: this one, `icons-shared-list`, `icons-new-font`. The owner does the asking; an agent only records the answer.

**Until this card is done, no Iconly file goes into the repo,** in any branch, not even as a draft: the repo is public and git keeps old files.

## Why

Owner's request: "replace all the icons with similar icons in Iconly V3.0 Free for modern style icon".

The app is a real shop's site, the GitHub repo is public, and the icons would be converted to a font. What Iconly's pages said on 2026-12-31:

- [Licensing guide](https://iconly.pro/pages/licensing-guide): the Personal subscription "does not cover commercial use"; the Lifetime License is for commercial use (listed at $189); for free assets "a proper credit is appreciated"; "Selling or sharing the original files" is not allowed.
- [Terms](https://iconly.pro/pages/terms): "You may not copy, modify, or redistribute the icons without our express permission."

Neither page says clearly whether the **free** icons may be used commercially. The v3 Figma file may have its own licence, which only the owner can open. This is a plain reading of the pages, not legal advice.

## What the owner does

1. Get the free v3 set from `piqodesign.gumroad.com/l/iconly`. Read any licence page inside the Figma file, and save a copy of the text or a screenshot outside the repo. iconly.pro also offers free icons, but under v4/v5 branding, so they may not be v3.
2. Unless that licence clearly allows all four uses below, send this to Iconly support:

   > Hello. I would like to use about 25 icons from the free set of Iconly version 3 (from your Gumroad page) on the ordering website of my own small restaurant. I don't resell the icons. Could you please confirm in writing whether the free licence allows me to:
   >
   > 1. use them on this commercial website;
   > 2. convert them to a small icon font, which visitors' browsers download with the site;
   > 3. keep that font and the SVG files of those icons in a public GitHub repository;
   > 4. adjust an icon slightly, for example its line thickness.
   >
   > If any of these is not allowed, would the Lifetime License allow it, including the public repository? I will gladly credit Iconly. How should the credit read?

3. Choose the set (ICON1).

## Decision ICON1: which set

| Option | Cost | Good | Bad |
|---|---|---|---|
| **A. Iconly v3 Free** | free | What the owner asked for | Needs a clear yes to uses 1 to 3 |
| **B. Iconly Lifetime License** | $189 as listed | Commercial use is covered | Sharing files is still banned, so the repo must also become private, unless Iconly agrees in writing |
| **C. Phosphor** | free | Soft, rounded, modern; outline and filled versions; has food, bank and minus icons; believed to ship ready-made fonts | Not Iconly. MIT licence, from memory: **to be verified** |
| **D. Material "rounded"** | free | Already inside Flutter: all 24 current icons have a rounded version in the local SDK. No new font or licence, a change of 24 lines | A small visual change, not a new style |

Lucide (ISC licence, to be verified) and Material Symbols Rounded (Apache 2.0, to be verified) are also possible. Lucide has no filled versions, which two of our icons need.

**Recommendation:** send the question now, because asking is free. Choose A only with a clear written yes to uses 1 to 3. If the answer is no, unclear, or hasn't come after 7 days, choose C.

Keeping the font out of a public repo is not recommended: CI, the Docker build and every fresh copy of the project would fail without it. A private repo is the cleaner way, but first check what it changes for GitHub Actions minutes and deployment. It also doesn't take back anything already published.

## What the agent does

- Add one line to `docs/decisions.md`: the chosen set, why, the date, and where the owner keeps the proof. Quote only the sentence that gives permission, with no names, email addresses or order numbers.
- For C, Lucide or Material Symbols: read the licence at its official source and record the version, link and licence.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| ICON1 is answered. For A or B, there is written permission for the commercial site, the font and the repo as it will be (public or private) | owner |
| The decision line is in `docs/decisions.md`, with no personal details | independent review |
| No icon file was added to the repo | independent review of the diff |
