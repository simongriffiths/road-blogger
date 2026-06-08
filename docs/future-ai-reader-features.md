# Future Feature: AI Reader Features

Status: Future feature candidate

Source: Captured from Simon's feature notes on 2026-06-02.

## Requirements, Concept And Implementation Architecture

## Background And Motivation

SimonGriffiths.io is a practitioner blog covering Oracle ecosystem, enterprise architecture, and AI/data topics, with a Friday Coffee category for reflective writing. The site is built on Hugo, with dynamic functions implemented in Oracle ADB/ORDS as part of the ROAD stack.

The site already has:

- Blog post content stored in ADB with a vector index
- Subscriber module
- Web analytics and search

The goal is to add AI-powered features that genuinely enhance the reader experience, rather than adding AI for its own sake.

## Design Principles

1. Keep readers on the page. Any click away is a potential exit. Wikipedia and external search are rabbit holes. Features must reduce exit risk, not create it.
2. No pre-read assessment. Offering a summary or relevance check before the reader starts has negative author value because it introduces doubt and creates exits with no positive outcome.
3. Post-consumption features at the natural decision point. Readers who finish a post are already at a "what next?" moment. That is the right place to offer deeper engagement.
4. Runtime where currency matters, build-time where it does not. Definitions are stable; related sources and archive content evolve. Architecture should reflect this distinction.
5. Reader experience over demo value. Where build-time static generation is architecturally superior, it is preferred even if it reduces the visible Oracle/ORDS layer.

## Competitive Landscape

AI reading assistance tools exist, including Anara, SciSpace, Elicit, and Semantic Scholar's Semantic Reader, but they are separate platforms that readers bring documents to. No personal or practitioner blog currently embeds AI reading assistance into the article at point of consumption.

The differentiator is bringing the tools to the content, not the content to the tools.

## Feature 1: Inline Term Explainer

Placement: Hover interaction inside the article body.

Problem solved: Flow interruption. Technical readers encounter unfamiliar TLAs and concepts mid-article. Leaving the page to look them up breaks concentration and risks non-return.

What it does:

- Key technical terms and acronyms in the post are identified and marked up.
- Hovering over a marked term displays a short inline explainer.
- The explainer includes a standard definition, current usage context, and, where relevant, how the term is used specifically in the post, grounded in Simon's archive.

What it does not do:

- It is not a generic dictionary wrapper.
- It does not open a new page or panel requiring navigation.
- It does not require the reader to identify terms themselves.

Implementation approach: Build-time static generation.

Rationale: Term definitions are stable between publish and read time. The definition of RAG or MCP does not change. Real-time lookup adds latency, cost, and runtime dependency with no benefit.

Build-time flow:

1. Post written, then Hugo build triggered.
2. Pre-build step submits post content to an LLM, either OpenAI via ORDS or direct.
3. LLM identifies key terms and generates structured JSON: `term`, `definition`, `usage_in_post`, and `archive_context`.
4. Archive context is optionally enriched via vector search over ADB to surface how Simon uses the term across his writing.
5. Hugo template injects hover markup with explainer text embedded directly in the page.
6. CSS and minimal JavaScript handle hover display with no network calls at read time.

Authoring workflow:

Term identification fits naturally into Simon's AI-assisted writing process. It can be a deliberate step at post finalisation rather than a fully automated pipeline, maintaining editorial awareness of what terms are being flagged.

## Feature 2: Critical Analysis

Placement: Button at the bottom of the post, after the reader has finished.

Problem solved: Readers who finish a post and want to interrogate the argument do not have a convenient way to do so without copy-pasting into a separate chat interface, which is high friction and often blocked by bot protection on URLs.

What it does:

- Generates a structured critical assessment of the post.
- Identifies the central claim, stated precisely.
- Describes the evidence and reasoning supporting it.
- Calls out assumptions made but not argued.
- Presents the strongest counterargument.
- States the practical implication if the reader accepts the argument.

What it is not:

- It is not a summary, because the reader has already read the post.
- It is not a flattering recap.
- It is not generic. The prompt should be domain-aware, covering Oracle, enterprise architecture, and AI positioning.

Implementation approach: Runtime.

Rationale: Current context adds value. A critical assessment may benefit from awareness of how the landscape has shifted since publication.

Runtime flow:

1. Reader clicks the button.
2. Browser sends a `POST` to an ORDS endpoint with the post identifier.
3. ORDS retrieves full post content from ADB.
4. ORDS calls OpenAI with a structured critical analysis prompt and the post content.
5. Response streams back via SSE.
6. The result is displayed inline below the post.

## Feature 3: Dig Deeper

Placement: Button at the bottom of the post, after the reader has finished.

Problem solved: Readers who want to go further have no good way to discover non-obvious related content, either within Simon's archive or externally. Tag or keyword related posts are standard and shallow. Semantic similarity across a growing archive is genuinely hard to replicate manually.

What it does:

- Runs semantic vector search over the archive to surface related posts by conceptual similarity, not keyword match.
- Provides a synthesised explanation of the connection, for example that another post approaches the same problem from a data architecture angle.
- Uses external source search via OpenAI web search to return three or four annotated external links relevant to the post's themes.
- Presents results as a structured panel with internal links, context, external links, and annotations.

What it is not:

- It is not a list of same-tag posts.
- It is not raw links without explanation.
- It is not a search interface the reader has to operate.

Implementation approach: Runtime.

Rationale: The archive grows after a post is published. A 2023 post on AI Lakehouse should surface Simon's 2025 writing on the same topic. External sources evolve. Build-time generation would be stale.

Runtime flow:

1. Reader clicks the button.
2. Browser sends a `POST` to an ORDS endpoint with the post identifier.
3. ORDS retrieves post content and runs vector similarity search against archive content, returning ranked related posts with chunks.
4. ORDS calls OpenAI with the post content and archive results to generate synthesised internal recommendations.
5. ORDS calls OpenAI with web search enabled to generate annotated external sources.
6. Combined response is returned and displayed in a structured panel below the post.

## Architecture Summary

| Feature | Trigger | Generation | LLM | Oracle Layer | Rationale |
|---|---|---|---|---|---|
| Term Explainer | Hover | Build-time, static | OpenAI once at publish | ADB vector search for archive context | Definitions stable; latency unacceptable mid-flow |
| Critical Analysis | Post-read button | Runtime | OpenAI via ORDS | ADB post content | Current context adds value |
| Dig Deeper | Post-read button | Runtime | OpenAI via ORDS and web search | ADB vector search over archive | Archive and external sources evolve post-publication |

## Technology Stack

| Layer | Technology |
|---|---|
| Site | Hugo, GitHub Pages |
| Database | Oracle ADB Free, 23ai, Cardiff region |
| API | ORDS, no middleware |
| Vector search | ADB vector index over post content |
| LLM inference | OpenAI |
| Streaming | SSE via ORDS |
| Frontend | Vanilla JS and CSS for hover; minimal React or vanilla JavaScript for result panels |

Note on OCI GenAI: The Cardiff ADB region does not have OCI GenAI available. OpenAI is used as the LLM provider, called as an external service via ORDS. This maintains the Oracle-as-platform story: ADB handles data, retrieval, and API; OpenAI provides inference as a swappable external capability. Cross-region OCI GenAI in Frankfurt remains an option for future migration.

## Open Items

1. Term explainer Hugo integration: decide whether term markup requires a Hugo second-pass render after LLM processing or client-side injection on page load.
2. Term explainer authoring model: confirm whether this is a deliberate authoring step or a fully automated pipeline.
3. Critical analysis prompt: define the detailed domain-aware prompt.
4. Rate limiting: OpenAI API calls from reader-triggered buttons need ORDS-layer rate limiting to control cost and prevent abuse.
5. OCI GenAI migration: if a Frankfurt ADB instance is provisioned later, runtime features can migrate to OCI GenAI with minimal ORDS changes.

## Potential Next Step

Create an implementation specification for the runtime ORDS endpoints supporting Critical Analysis and Dig Deeper.
