# AGENTS.md

## Build Commands

```sh
make build    # prebuild (KaTeX) + zola build → public/
make serve    # prebuild + zola serve (live reload at http://127.0.0.1:1111)
              #   also watches src/ via watchexec and re-runs prebuild on
              #   changes, so editing src/ is reflected without restarting
make clean    # rm -rf public content
make prebuild # just the Rust KaTeX prebuild step
make favicons # regenerate favicon.ico and apple-touch-icon.png from
              #   static/favicon.svg (the one icon source); run after editing it
```

All commands run through `nix develop --command` for reproducibility.
`make serve` is the only supported dev entry point — running `zola serve`
directly bypasses the prebuild and yields a stale/empty site (zola watches
`content/`, not `src/`, and cannot run the prebuild itself).

## Build Pipeline

```
src/           → content/          → public/
(markdown)       (prebuild)           (zola build)
```

1. **Prebuild** (`scripts/prebuild/src/main.rs`): Rust script that reads `src/*.md`, renders LaTeX math to KaTeX HTML at build time (no client-side JS), and writes to `content/`. Non-markdown files are copied as-is. Writes are incremental — a file is rewritten only when its rendered output changed, so `make serve` triggers one zola rebuild per edit instead of a storm. Math regions are located with `pulldown-cmark`'s `ENABLE_MATH` option (`Event::InlineMath` / `Event::DisplayMath`), which is the single source of truth for where math is. The parser never emits math events inside code, so code exclusion is automatic. Only `$...$` and `$$...$$` are recognized as math delimiters; `\(...\)` and `\[...\]` are not supported (use `\$` for literal dollars). CRLF line endings are normalized to LF on read. Markdown-significant characters (`*`, `_`, `\`, `-`, …) in the text between KaTeX's tags are emitted as numeric character references, because Zola still parses that text as markdown (otherwise two `^*` in one paragraph pair into `<em>` and corrupt the math). Orphans (deleted src files) are pruned from `content/`. Tests: `cargo test --manifest-path scripts/prebuild/Cargo.toml`. Before committing changes to `scripts/prebuild/`, run `cargo fmt --manifest-path scripts/prebuild/Cargo.toml` and `cargo clippy --manifest-path scripts/prebuild/Cargo.toml --all-targets` (lint config, including the `pedantic`/`nursery` groups, lives in `scripts/prebuild/Cargo.toml`'s `[lints.clippy]`) — both must be clean.
2. **Zola build**: Reads `content/`, applies templates from `templates/`, compiles `sass/style.scss`, copies `static/`, outputs to `public/`.

Both `content/` and `public/` are gitignored. Only `src/` is edited by hand.

## Adding Content

### Blog post
1. Create `src/blog/YYYY-MM-DD-slug.md`
2. Frontmatter:
   ```toml
   +++
   title = "Post Title"
   date = YYYY-MM-DD
   taxonomies = { tags = ["tag1", "tag2"] }
   +++
   ```
3. Tags must be lowercase (e.g., `til`, `cpp`, `cryptography`).
4. Math: use `$...$` for inline, `$$...$$` for display. The prebuild renders these to KaTeX HTML. Use `\$` for a literal dollar sign in prose. `\(...\)` and `\[...\]` are not supported. **No blank lines inside `$$...$$` blocks** — pulldown-cmark treats blank lines as paragraph breaks, which terminates the math block.
5. Custom KaTeX macros: add `[extra]` section with `katex_macros = { "\\macro" = "\\definition" }`.

### Publication
Publications are listed on the homepage (its other sections, such as Teaching and Honors, are `[[extra.sections]]` in the same file). Edit `src/_index.md` and add an entry to its `[[extra.publications]]` array (newest first):
```toml
[[extra.publications]]
title = "Paper Title"
authors = "Author1, <strong>Yuxiang Qiu</strong>"
venue = "Full Conference Name (ABBR)"
short = "ABBR"   # left-column label, shown as "<short> <year>"
year = 2024
links = [
  { name = "Paper", url = "/pdf/papers/<yyyy>-<slug>/<slug>-<venue><yy>.pdf" },
]
```

Paper assets are vendored into `static/pdf/papers/<yyyy>-<slug>/` (one directory per publication) and linked by absolute path rather than to external hosts. Filenames are self-describing, because browsers save a PDF under its URL's last segment: `<slug>-<venue><yy>.pdf`, with a suffix for extras (e.g. `2023-truelearn/truelearn-orsum23.pdf`, `truelearn-orsum23-slides.pdf`). PDFs linked from blog posts follow the same scheme under `static/pdf/writings/`, using the four-digit year in place of the venue (e.g. `2025-dlbf/dlbf-2025.pdf`).

## Template Architecture

- `base.html` — master template (nav, footer, head, skip-link). Nav links come from `zola.toml` `[extra] nav` array. Head emits a canonical link and OG/Twitter meta tags with site-wide defaults; child templates override them via the `title`, `description`, `og_type`, `og_title`, `og_description` blocks (Tera blocks don't share scope across each other or with top-level `{% set %}`, so each block must recompute its own value rather than reusing a variable).
- `partials/macros.html` — Tera macros. Currently exports `page_header(title, desc="", meta="", tags=[])`, the unified page title header used by all page templates via `{% import "partials/macros.html" as m %}`.
- `partials/social-links.html` / `partials/home-links.html` — two deliberately different link lists, not a shared partial: `social-links.html` (GitHub, LinkedIn, Keybase, RSS) is included by `base.html`'s footer; `home-links.html` (CV, Scholar, GitHub, LinkedIn, Email) is included by `index.html`'s homepage link row. Some links (Keybase, RSS) are intentionally footer-only and others (CV, Scholar, Email) intentionally homepage-only — this is a curated split per page, not drift to fix by merging them into one list.
- `index.html` — homepage: name, tagline and links, with a 3:4 portrait floated right of them and the top of the bio; bio; Publications (from `src/_index.md`'s `extra.publications`); then one section per `extra.sections` entry (`heading`, and `items` of `{ when, title, detail? }`, each one line). Section rows are `.label-row`s: a short label (venue and year, dates) in the same left column as the blog list's dates. Blog posts are deliberately not listed on the homepage.
- `section.html` — blog listing, grouped by year.
- `blog-page.html` — individual blog post.
- `page.html` — generic page (Misc page).
- `404.html` — error page.
- `tags/list.html`, `tags/single.html` — tag index and tag detail.

## CSS Architecture

`sass/style.scss` — single file, ~1300 lines, organized in numbered sections:

1. **Design tokens** (`:root`) — colors, fonts, type scale, spacing, layout. All values flow through semantic mappings (`--text`, `--accent`, `--border`, etc.). Heading sizes, and the space around headings in prose (see Prose flow), come from one modular scale: `--s-3`…`--s3` = body × `--ratio`^n (h1–h3 = s3–s1, h4 = body × √ratio). Change `--ratio` to retune them all; page chrome (`.page-title`, `.list__year`) keeps its own `--sp-*` margins.
2. **Mixins** — `link-reset`, `last-child-flush`, `callout-base` for repeated patterns, and `dot-separated`, the one rule for middot-separated rows (homepage tagline, links, each publication's venue · links, and each one-line row's title · aside): items wrap as whole units, no line starts or ends with a dot, wrapped lines sit as close as lines of text, the dots are hidden from screen readers, and a focused first item keeps its whole focus ring.
3. **Reset & base** — universal reset, body defaults.
4. **Layout** — `.container` (680px reading width), `.container--wide` (820px).
5. **Navigation** — sticky header, BEM-named `.site-nav__*`.
6. **Footer** — `.site-footer__*`.
7. **Typography elements** — headings, code, blockquotes, tables, footnotes, images.
8. **Page-specific** — `.page-header`/`.page-title` (unified), `.label-row` (a faint label in a fixed left column with content beside it, stacked on phones; shared by the homepage sections, the blog list and the tag pages), `.home__*`, `.post__*`, `.list__*`.
9. **GitHub alert styles** — `.markdown-alert-{note,tip,important,warning,caution}`, proof-end, sidenote.
10. **KaTeX adjustments** — display-math overflow, colors. `base.html` loads `katex.min.css` before `style.css`, so the site's rules win ties with KaTeX's.
11. **Travel map** — SVG world map styling.
12. **Utility** — `.sr-only`.
13. **Reduced motion** — `prefers-reduced-motion` overrides.
14. **Prose flow** — all vertical spacing in rendered markdown (`.post__content`, `.home__bio`, `.page-desc`). Element rules (p, lists, pre, blockquote, hr, img, figure, table, alerts) set no vertical margins; instead each flow context — the prose roots and every `blockquote`/`ul`/`ol`/`li`/`figure` inside them — puts a gap above each block child that has content before it, read from that child's `--flow-space` (body size by default; scale steps around headings; list, figure-caption and footnote gaps set in this section). Only block elements (`$flow-blocks`) get gaps, since a tight list item's inline `<code>`/math are children too. Known limit: CSS can't see bare text nodes, so a block after only plain text in a tight list item gets no gap. Must stay last so it wins ties with element margins (e.g. `.page-meta`).

### Kami Design Constraints

The site follows the [Kami](https://github.com/tw93/Kami) design system:

- **Parchment background** `#f5f4ed`, never pure white
- **Single accent**: ink blue `#1B365D`, ≤5% of page area
- **All grays warm-toned** (yellow-brown undertone), no cool blue-gray
- **Serif weight locked at 500**, no bold, with two exceptions at 600: publication titles, and `strong`/`b` emphasis (the homepage bio's key phrases, the owner's name in author lists)
- **Line heights**: headlines 1.1–1.3, dense 1.4–1.45, reading 1.5–1.55. Never 1.6+
- **No italics** anywhere
- **Depth via ring/whisper shadow**, not hard drop shadows
- **Tag backgrounds**: solid hex, no rgba

### Font-loading strategy (intentional, not a bug)

`--font-serif`/`--font-sans`/`--font-mono` name "Source Serif 4", "Inter", and "JetBrains Mono" first, but no `@font-face`/webfont is shipped anywhere — this is deliberate, not an oversight. Visitors who already have those fonts installed locally get them; everyone else gets the fallback stack (Charter/Georgia/Times New Roman, system-ui, SF Mono/Cascadia Code), which the design already accounts for. Do not add a font CDN link or self-hosted `@font-face` to "fix" this.

## Configuration

`zola.toml` contains:
- Site metadata (title, description, base_url)
- Build settings (sass compilation, feeds, sitemap)
- Taxonomies (tags)
- Markdown rendering options
- `[extra]` section: author, tagline (array of topics, shown as a " · "-separated row that wraps between topics), social links, CV path, and `nav` array for navigation links
