# Hugo Content Indexing

## Purpose

This document defines how ROAD Blogger indexes Hugo Markdown content for semantic search.

The indexer reads Markdown files directly. It does not scrape built HTML and does not crawl the live website.

## Inputs

Required:

```text
--content-root <path>
```

Optional future inputs:

```text
--include-section <section>
--exclude-section <section>
```

Implemented command:

```bash
bin/index-hugo-content.sh --env dev --content-root ../site/content
```

Useful validation mode:

```bash
bin/index-hugo-content.sh \
  --env dev \
  --content-root test/fixtures/hugo-content \
  --output-sql /tmp/index_hugo_content.sql \
  --dry-run
```

Implemented optional inputs:

```text
--base-url <url>
--language <code>
--default-language <code>
--default-language-in-subdir
--source-label <label>
--include-future
--output-sql <file>
--dry-run
```

For multilingual Hugo sites, set `--default-language` to the site's `defaultContentLanguage`.
When Hugo uses `defaultContentLanguageInSubdir: false`, the indexer strips that default language folder from generated URL paths so stored search URLs match the published site. Use `--default-language-in-subdir` when the default language is published under its own URL prefix.

## Supported Front Matter

The indexer should support TOML, YAML, and JSON front matter if practical. MVP can start with the format used by the target Hugo site.

Recognised fields:

| Field | Purpose |
|---|---|
| `title` | Search result title |
| `description` | Search result metadata |
| `date` | Published date |
| `lastmod` | Updated date |
| `draft` | Exclude drafts when true |
| `slug` | URL derivation |
| `url` | Explicit URL path |
| `aliases` | Future redirects/aliases |
| `tags` | Search/filter metadata |
| `categories` | Search/filter metadata |
| `lang` | Language override |

## Publication Rules

Exclude:

- `draft: true`
- future-dated content unless explicitly configured
- files under ignored directories
- files without enough body text to search

Include:

- published posts
- published pages
- selected sections configured for indexing

## URL Derivation

Preferred order:

1. Explicit `url` front matter.
2. Hugo permalink rules if available to the indexer.
3. Section/path/slug convention.

The derived URL must be stable and should start with `/`.

Examples:

```text
content/posts/my-post.md -> /posts/my-post/
content/about.md         -> /about/
```

## Text Normalisation

The indexer should:

- remove front matter from body text
- strip shortcode markup where possible
- preserve meaningful headings
- keep code blocks as searchable text where useful
- collapse excessive whitespace
- avoid indexing navigation/chrome because it reads Markdown, not built HTML

## Hashing

Compute a stable page hash from:

- canonical URL path
- title
- description
- publication metadata
- normalized body text

The hash determines whether a page needs rechunking and re-embedding.

## Upload Contract

The indexer should call database package APIs through generated SQL and `bin/run-sql.sh`.

Package-level operations:

```sql
site_search_api.begin_import(...);
site_search_api.upsert_page(...);
site_search_api.clear_page_chunks(...);
site_search_api.upsert_chunk(...);
site_search_api.complete_import(...);
site_search_api.fail_import(...);
```

`site_search_api.complete_import` marks previously published pages as `STALE` when they are not present in the current import run.

## Chunking

Initial rules:

- chunk by words or paragraphs
- keep heading context where possible
- target roughly 150 to 300 words per chunk
- use small overlap between chunks
- avoid creating chunks from very short boilerplate

The MVP chunker runs in the indexer before upload. It preserves simple heading context, chunks by paragraph/word count, and lets the database generate embeddings as chunks are upserted.

## Deletions And Stale Pages

At the end of an import run, pages not seen in the current run should be marked:

```text
STALE
```

Deletion policy can be added later. Marking stale first is safer than immediate purge.

Search should exclude stale/deleted pages.

## Embeddings

Preferred:

- database generates embeddings after upload
- embeddings stored in `SITE_PAGE_CHUNKS.embedding`

Fallback:

- indexer generates embeddings and uploads vector values

The fallback should not be implemented unless ADB/provider setup blocks database-generated embeddings.

## Validation

The indexer should report:

- files scanned
- pages included
- pages skipped
- pages changed
- pages unchanged
- pages marked stale
- chunks created
- errors

Exit non-zero on parse/upload failure.

Fixture test:

```bash
test/indexer/index-hugo-content.sh
```
