# Semantic Site Search

## Purpose

ROAD Blogger search indexes published Hugo content in Oracle ADB and exposes a lightweight public search endpoint for the static site.

This is semantic site search, not generated-answer RAG.

## Source Of Truth

The source of searchable content is the Hugo Markdown content tree.

The indexer should read Markdown files and front matter directly. It should not scrape built HTML and should not crawl the live website.

This keeps indexing deterministic and tied to the repository state.

## Upload Mechanism

Use the existing ROAD deployment pattern:

```text
trusted script
  -> generate SQL script
  -> bin/run-sql.sh
  -> SQLcl saved connection
  -> PL/SQL package API
  -> tables
```

Do not use SQL*Loader. SQL*Loader would add thick client and operational dependencies that ROAD Blogger does not need.

The current `bin/deploy-react.sh` proves this pattern for file assets by generating SQL and calling package APIs through SQLcl. Search indexing should use the same style but write to search-specific tables/packages.

## Markdown Handling

The indexer should:

- read Markdown files from configured Hugo content directories
- parse front matter
- skip `draft: true`
- skip pages with unpublished future dates unless explicitly configured otherwise
- derive canonical URL paths from front matter or Hugo path conventions
- preserve title, description, date, tags, categories, language, and source path where available
- compute a content hash from normalized metadata and body text

## Data Model

Core tables:

```text
SITE_PAGES
SITE_PAGE_CHUNKS
SITE_SEARCH_IMPORT_RUNS
```

`SITE_PAGES` stores one row per published page.

`SITE_PAGE_CHUNKS` stores chunk text and embeddings.

`SITE_SEARCH_IMPORT_RUNS` records indexer runs and gives admin/status views something clear to report.

## Embeddings

Decision:

- use in-database embeddings through `DBMS_VECTOR`
- load an Oracle-compatible augmented ONNX embedding model in the site schema
- use Oracle's prebuilt `all_MiniLM_L12_v2` model for the MVP, registered as `ALL_MINILM_L12_V2`
- store embeddings in native `VECTOR(384, FLOAT32)` columns
- use cosine distance
- use an HNSW vector index on `SITE_PAGE_CHUNKS.embedding`

Important constraint: do not use the raw Hugging Face `sentence-transformers/all-MiniLM-L6-v2` ONNX export for the database model. The raw transformer export does not include the string-input/tokenisation pipeline shape expected by Oracle AI Database in-database embedding generation. The validated path is an augmented ONNX model that accepts text input and returns the embedding vector directly.

Fallback:

- generate embeddings in the indexing script and upload vector values

The fallback should remain a later option, not the first implementation path.

## Embedding Model Build Step

The ONNX model is a schema-local prerequisite, not part of the normal destructive app deploy.

Rationale:

- model files are larger binary artifacts and should not be embedded in ordinary SQL deploy scripts
- model loading is slower and should not run every drop/create cycle
- production upgrades should not drop or reload the model unless the model version changes
- each site schema can own its own model, keeping the one-schema-per-site model simple

Target bootstrap flow:

```text
grant CREATE MINING MODEL to the site schema
  -> grant EXECUTE on the ADB DBMS_CLOUD implementation package where required
  -> use a non-redirecting Object Storage URL for the augmented ONNX file
  -> DBMS_VECTOR.LOAD_ONNX_MODEL_CLOUD
  -> seed APP_CONFIG with model metadata
```

Validated dev model:

```text
schema model: ALL_MINILM_L12_V2
source model: Oracle prebuilt all_MiniLM_L12_v2 augmented ONNX
dimensions: 384
distance: COSINE
provider: database
```

Required privileges for model bootstrap:

```sql
grant create mining model to <site_schema>;
grant execute on C##CLOUD$SERVICE.DBMS_CLOUD$PDBCS_260515_0 to <site_schema>;
```

The second grant is an ADB-specific workaround observed on the Free ADB dev environment. `DBMS_VECTOR.LOAD_ONNX_MODEL_CLOUD` calls `DBMS_CLOUD.GET_OBJECT` internally, and the site schema must be able to execute the concrete ADB `DBMS_CLOUD` implementation package for that call to succeed.

Model loading is explicit bootstrap work, not part of normal drop/create deploys. Once loaded, the model appears in `USER_MINING_MODELS` and can be used through `DBMS_VECTOR.UTL_TO_EMBEDDING`.

Validated load shape:

```sql
begin
  dbms_vector.load_onnx_model_cloud(
    model_name => 'ALL_MINILM_L12_V2',
    credential => null,
    uri        => '<direct-object-storage-onnx-url>'
  );
end;
/
```

`bin/install-embedding-model.sh` should become a wrapper for this cloud-loader path before it is used for the MVP search build.

Recommended config keys:

```text
EMBEDDING_PROVIDER=database
EMBEDDING_MODEL=ALL_MINILM_L12_V2
EMBEDDING_DIMENSIONS=384
EMBEDDING_DISTANCE=COSINE
```

The normal app deploy should validate that the configured model exists before search indexing runs, but should not load the model itself.

Vector index:

```sql
create vector index idx_site_page_chunks_embedding_hnsw
  on site_page_chunks (embedding)
  organization inmemory neighbor graph
  distance cosine;
```

## Chunking

Initial chunking can be simple:

- chunk by words or paragraphs
- preserve heading context where possible
- keep chunks small enough for embedding model limits
- use overlap to avoid losing context across boundaries

The package should rechunk only changed pages.

## Query Endpoint

Preferred public endpoint:

```text
GET /search?query=<query>
```

Preferred internal ORDS endpoint:

```text
GET /ords/<site>/search?query=<query>
```

The endpoint returns page-level results, not raw chunks.

## Static Site Integration

The static site uses a reusable Hugo partial and browser-side JavaScript to call the search endpoint only when the reader searches. Public pages still render without ADB.

Files:

```text
integrations/hugo/layouts/partials/search.html
integrations/hugo/layouts/shortcodes/search.html
integrations/hugo/static/js/search.js
integrations/hugo/content/search.md
```

The partial sets:

```text
window.ROAD_BLOGGER_SEARCH_ENDPOINT
window.ROAD_BLOGGER_SEARCH_LIMIT
```

The JavaScript:

- listens for search form submit and input changes
- debounces input searches
- calls `/search?query=...&limit=...`
- renders returned page links and snippets
- handles loading, empty, and error states
- avoids cookies and browser storage

## Response

```json
{
  "items": [
    {
      "title": "Example page",
      "url": "/posts/example/",
      "snippet": "A short excerpt...",
      "score": 0.82
    }
  ]
}
```

## Future Enhancements

- Hybrid Oracle Text plus vector ranking
- Tag/category filters
- Date filters
- Search analytics
- Admin reindex controls
- Cross-site reporting views
- Generated answers over retrieved chunks
