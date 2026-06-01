#!/usr/bin/env node
import { createHash } from 'node:crypto';
import { mkdir, readdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';

const IGNORED_DIRS = new Set([
  '.git',
  '.hugo_build.lock',
  'node_modules',
  'public',
  'resources',
]);

const args = parseArgs(process.argv.slice(2));

if (!args.contentRoot || !args.outputSql) {
  usage();
  process.exit(2);
}

const contentRoot = path.resolve(args.contentRoot);
const outputSql = path.resolve(args.outputSql);
const now = new Date();
const pages = [];
const skipped = [];

for (const filePath of await findMarkdownFiles(contentRoot)) {
  const relativePath = path.relative(contentRoot, filePath).split(path.sep).join('/');
  const raw = await readFile(filePath, 'utf8');
  const parsed = parseDocument(raw);
  const frontMatter = parsed.frontMatter;
  const bodyText = normalizeBody(parsed.body);
  const date = parseDate(frontMatter.date);

  if (frontMatter.draft === true) {
    skipped.push({ relativePath, reason: 'draft' });
    continue;
  }

  if (!args.includeFuture && date && date > now) {
    skipped.push({ relativePath, reason: 'future' });
    continue;
  }

  if (wordCount(bodyText) < 5) {
    skipped.push({ relativePath, reason: 'short_body' });
    continue;
  }

  const title = stringValue(frontMatter.title) || titleFromPath(relativePath);
  const description = stringValue(frontMatter.description);
  const urlPath = deriveUrlPath(relativePath, frontMatter, args);
  const canonicalUrl = args.baseUrl ? joinUrl(args.baseUrl, urlPath) : null;
  const language = stringValue(frontMatter.lang) || languageFromPath(relativePath) || args.language || null;
  const tagsJson = JSON.stringify({
    tags: arrayValue(frontMatter.tags),
    categories: arrayValue(frontMatter.categories),
  });
  const pageHash = sha256(JSON.stringify({
    urlPath,
    title,
    description,
    language,
    date: date ? date.toISOString() : null,
    lastmod: parseDate(frontMatter.lastmod)?.toISOString() || null,
    tagsJson,
    bodyText,
  }));
  const chunks = chunkBody(bodyText);

  pages.push({
    relativePath,
    urlPath,
    canonicalUrl,
    title,
    description,
    language,
    publishedAt: date,
    updatedAt: parseDate(frontMatter.lastmod),
    tagsJson,
    bodyText,
    pageHash,
    chunks,
  });
}

const sql = generateSql({
  sourceLabel: args.sourceLabel || `hugo:${path.basename(contentRoot)}`,
  pages,
});

await mkdir(path.dirname(outputSql), { recursive: true });
await writeFile(outputSql, sql, 'utf8');

console.log(`[INFO] FILES_SCANNED=${pages.length + skipped.length}`);
console.log(`[INFO] PAGES_INCLUDED=${pages.length}`);
console.log(`[INFO] PAGES_SKIPPED=${skipped.length}`);
console.log(`[INFO] CHUNKS_CREATED=${pages.reduce((sum, page) => sum + page.chunks.length, 0)}`);
for (const item of skipped) {
  console.log(`[INFO] SKIP=${item.relativePath} REASON=${item.reason}`);
}

function usage() {
  console.error('Usage: node bin/index-hugo-content.mjs --content-root <path> --output-sql <file> [--source-label <label>] [--base-url <url>] [--language <code>] [--default-language <code>] [--default-language-in-subdir] [--include-future]');
}

function parseArgs(argv) {
  const result = {
    includeFuture: false,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    switch (arg) {
      case '--content-root':
        result.contentRoot = requireValue(argv, ++i, arg);
        break;
      case '--output-sql':
        result.outputSql = requireValue(argv, ++i, arg);
        break;
      case '--source-label':
        result.sourceLabel = requireValue(argv, ++i, arg);
        break;
      case '--base-url':
        result.baseUrl = requireValue(argv, ++i, arg).replace(/\/+$/, '');
        break;
      case '--language':
        result.language = requireValue(argv, ++i, arg);
        break;
      case '--default-language':
        result.defaultLanguage = requireValue(argv, ++i, arg);
        break;
      case '--default-language-in-subdir':
        result.defaultLanguageInSubdir = true;
        break;
      case '--include-future':
        result.includeFuture = true;
        break;
      default:
        throw new Error(`Unknown argument: ${arg}`);
    }
  }

  return result;
}

function requireValue(argv, index, name) {
  if (index >= argv.length || argv[index].startsWith('--')) {
    throw new Error(`Missing value for ${name}`);
  }
  return argv[index];
}

async function findMarkdownFiles(root) {
  const results = [];

  async function walk(dir) {
    const entries = await readdir(dir, { withFileTypes: true });
    for (const entry of entries) {
      const fullPath = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        if (!IGNORED_DIRS.has(entry.name) && !entry.name.startsWith('.')) {
          await walk(fullPath);
        }
      } else if (entry.isFile() && /\.(md|markdown)$/i.test(entry.name)) {
        results.push(fullPath);
      }
    }
  }

  await walk(root);
  return results.sort();
}

function parseDocument(raw) {
  if (raw.startsWith('---\n') || raw.startsWith('---\r\n')) {
    return parseDelimitedFrontMatter(raw, '---', parseYamlFrontMatter);
  }

  if (raw.startsWith('+++\n') || raw.startsWith('+++\r\n')) {
    return parseDelimitedFrontMatter(raw, '+++', parseTomlFrontMatter);
  }

  if (raw.startsWith('{\n') || raw.startsWith('{\r\n')) {
    const endIndex = raw.indexOf('\n}\n');
    if (endIndex > -1) {
      const jsonText = raw.slice(0, endIndex + 3).trim();
      try {
        return {
          frontMatter: JSON.parse(jsonText),
          body: raw.slice(endIndex + 3),
        };
      } catch {
        return { frontMatter: {}, body: raw };
      }
    }
  }

  return { frontMatter: {}, body: raw };
}

function parseDelimitedFrontMatter(raw, delimiter, parser) {
  const newline = raw.includes('\r\n') ? '\r\n' : '\n';
  const start = delimiter.length + newline.length;
  const endMarker = `${newline}${delimiter}${newline}`;
  const end = raw.indexOf(endMarker, start);

  if (end === -1) {
    return { frontMatter: {}, body: raw };
  }

  const frontMatterText = raw.slice(start, end);
  const body = raw.slice(end + endMarker.length);
  return {
    frontMatter: parser(frontMatterText),
    body,
  };
}

function parseYamlFrontMatter(text) {
  const result = {};
  const lines = text.split(/\r?\n/);

  for (const line of lines) {
    if (!line.trim() || line.trim().startsWith('#')) {
      continue;
    }

    const match = line.match(/^([A-Za-z0-9_-]+):\s*(.*)$/);
    if (!match) {
      continue;
    }

    result[match[1]] = parseScalarOrArray(match[2]);
  }

  return result;
}

function parseTomlFrontMatter(text) {
  const result = {};
  const lines = text.split(/\r?\n/);

  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) {
      continue;
    }

    const match = trimmed.match(/^([A-Za-z0-9_-]+)\s*=\s*(.*)$/);
    if (!match) {
      continue;
    }

    result[match[1]] = parseScalarOrArray(match[2]);
  }

  return result;
}

function parseScalarOrArray(value) {
  const trimmed = value.trim();

  if (/^(true|false)$/i.test(trimmed)) {
    return trimmed.toLowerCase() === 'true';
  }

  if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
    return splitArray(trimmed.slice(1, -1)).map((item) => unquote(item.trim())).filter(Boolean);
  }

  return unquote(trimmed);
}

function splitArray(value) {
  const items = [];
  let current = '';
  let quote = null;

  for (const char of value) {
    if ((char === '"' || char === "'") && quote === null) {
      quote = char;
      current += char;
    } else if (char === quote) {
      quote = null;
      current += char;
    } else if (char === ',' && quote === null) {
      items.push(current);
      current = '';
    } else {
      current += char;
    }
  }

  if (current.trim()) {
    items.push(current);
  }

  return items;
}

function unquote(value) {
  const trimmed = value.trim();
  if ((trimmed.startsWith('"') && trimmed.endsWith('"')) || (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
    return trimmed.slice(1, -1);
  }
  return trimmed;
}

function normalizeBody(body) {
  return body
    .replace(/```[\s\S]*?```/g, (match) => match.replace(/```[A-Za-z0-9_-]*\n?/g, '').replace(/```/g, ''))
    .replace(/\{\{<[\s\S]*?>\}\}/g, ' ')
    .replace(/\{\{%[\s\S]*?%\}\}/g, ' ')
    .replace(/!\[[^\]]*]\([^)]*\)/g, ' ')
    .replace(/\[([^\]]+)]\([^)]*\)/g, '$1')
    .split(/\r?\n/)
    .map((line) => line.replace(/[`*_>~-]/g, ' ').replace(/[ \t]+/g, ' ').trim())
    .join('\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function deriveUrlPath(relativePath, frontMatter, options) {
  const explicitUrl = stringValue(frontMatter.url);
  if (explicitUrl) {
    return normalizeUrlPath(explicitUrl);
  }

  const parsed = path.posix.parse(relativePath);
  const dirParts = parsed.dir.split('/').filter(Boolean);
  const defaultLanguage = stringValue(options.defaultLanguage);

  if (
    defaultLanguage &&
    !options.defaultLanguageInSubdir &&
    dirParts[0] === defaultLanguage
  ) {
    dirParts.shift();
  }

  const baseName = parsed.name === 'index' ? '' : parsed.name;
  const slug = stringValue(frontMatter.slug) || baseName;
  const parts = [...dirParts, slug].filter(Boolean);
  return normalizeUrlPath(`/${parts.join('/')}/`);
}

function normalizeUrlPath(value) {
  let urlPath = value.trim();
  if (!urlPath.startsWith('/')) {
    urlPath = `/${urlPath}`;
  }
  if (!urlPath.endsWith('/')) {
    urlPath = `${urlPath}/`;
  }
  return urlPath.replace(/\/+/g, '/');
}

function joinUrl(baseUrl, urlPath) {
  return `${baseUrl.replace(/\/+$/, '')}${urlPath}`;
}

function titleFromPath(relativePath) {
  const parsed = path.posix.parse(relativePath);
  const name = parsed.name === 'index' ? path.posix.basename(parsed.dir) : parsed.name;
  return name
    .replace(/[-_]+/g, ' ')
    .replace(/\b\w/g, (char) => char.toUpperCase());
}

function parseDate(value) {
  if (!value) {
    return null;
  }

  const parsed = new Date(String(value));
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

function stringValue(value) {
  if (value === undefined || value === null) {
    return null;
  }
  const text = String(value).trim();
  return text || null;
}

function arrayValue(value) {
  if (Array.isArray(value)) {
    return value.map(String);
  }
  if (value === undefined || value === null || value === '') {
    return [];
  }
  return [String(value)];
}

function languageFromPath(relativePath) {
  const firstPart = relativePath.split('/').filter(Boolean)[0] || '';
  return /^[a-z]{2}(-[A-Za-z]{2})?$/.test(firstPart) ? firstPart : null;
}

function wordCount(text) {
  if (!text) {
    return 0;
  }
  return text.split(/\s+/).filter(Boolean).length;
}

function sha256(value) {
  return createHash('sha256').update(value, 'utf8').digest('hex');
}

function chunkBody(bodyText) {
  const paragraphs = bodyText.split(/\n{2,}/).map((item) => item.trim()).filter(Boolean);
  const source = paragraphs.length > 0 ? paragraphs : [bodyText];
  const chunks = [];
  let current = [];
  let currentWords = 0;
  let heading = null;

  for (const paragraph of source) {
    const words = paragraph.split(/\s+/).filter(Boolean);
    if (words.length === 0) {
      continue;
    }

    const headingMatch = paragraph.match(/^#{1,6}\s+(.+)$/);
    if (headingMatch) {
      heading = headingMatch[1].trim();
      continue;
    }

    if (currentWords > 0 && currentWords + words.length > 240) {
      chunks.push(makeChunk(current.join('\n\n'), heading));
      current = [];
      currentWords = 0;
    }

    if (words.length > 300) {
      for (let i = 0; i < words.length; i += 240) {
        const slice = words.slice(i, i + 280).join(' ');
        chunks.push(makeChunk(slice, heading));
      }
      continue;
    }

    current.push(paragraph);
    currentWords += words.length;
  }

  if (currentWords > 0) {
    chunks.push(makeChunk(current.join('\n\n'), heading));
  }

  return chunks.filter((chunk) => wordCount(chunk.text) >= 5);
}

function makeChunk(text, heading) {
  const normalized = text.replace(/\s+/g, ' ').trim();
  return {
    text: normalized,
    heading,
    hash: sha256(JSON.stringify({ heading, text: normalized })),
  };
}

function generateSql({ sourceLabel, pages }) {
  const lines = [
    'whenever oserror exit failure rollback',
    'whenever sqlerror exit sql.sqlcode rollback',
    'set define off',
    'set serveroutput on size unlimited',
    'alter session disable parallel dml;',
    'alter session disable parallel query;',
    '',
    'variable import_run_id number',
    '',
    'begin',
    `  :import_run_id := site_search_api.begin_import(${sqlValue(sourceLabel)});`,
    "  dbms_output.put_line('IMPORT_RUN_ID=' || :import_run_id);",
    'end;',
    '/',
    '',
  ];

  for (const page of pages) {
    lines.push(...pageSql(page));
  }

  lines.push(
    'begin',
    '  site_search_api.complete_import(:import_run_id);',
    '  commit;',
    "  dbms_output.put_line('IMPORT_COMPLETE=' || :import_run_id);",
    'end;',
    '/',
    '',
  );

  return `${lines.join('\n')}\n`;
}

function pageSql(page) {
  const lines = [
    'declare',
    '  l_page_id number;',
    '  l_body clob;',
    '  l_tags clob;',
    '  l_chunk clob;',
    'begin',
    '  dbms_lob.createtemporary(l_body, true);',
    ...appendClob('l_body', page.bodyText),
    '  dbms_lob.createtemporary(l_tags, true);',
    ...appendClob('l_tags', page.tagsJson),
    '  l_page_id := site_search_api.upsert_page(',
    '    p_import_run_id => :import_run_id,',
    `    p_url_path => ${sqlValue(page.urlPath)},`,
    `    p_title => ${sqlValue(page.title)},`,
    `    p_content_hash => ${sqlValue(page.pageHash)},`,
    `    p_canonical_url => ${sqlValue(page.canonicalUrl)},`,
    `    p_source_path => ${sqlValue(page.relativePath)},`,
    `    p_description => ${sqlValue(page.description)},`,
    `    p_language => ${sqlValue(page.language)},`,
    `    p_published_at => ${timestampValue(page.publishedAt)},`,
    `    p_updated_at => ${timestampValue(page.updatedAt)},`,
    '    p_tags_json => l_tags,',
    '    p_body_text => l_body',
    '  );',
    '  site_search_api.clear_page_chunks(l_page_id);',
  ];

  page.chunks.forEach((chunk, index) => {
    lines.push(
      '  dbms_lob.createtemporary(l_chunk, true);',
      ...appendClob('l_chunk', chunk.text, '  '),
      '  declare',
      '    l_chunk_id number;',
      '  begin',
      '    l_chunk_id := site_search_api.upsert_chunk(',
      '      p_page_id => l_page_id,',
      `      p_chunk_seq => ${index + 1},`,
      '      p_chunk_text => l_chunk,',
      `      p_content_hash => ${sqlValue(chunk.hash)},`,
      `      p_heading => ${sqlValue(chunk.heading)}`,
      '    );',
      '  end;',
      '  dbms_lob.freetemporary(l_chunk);',
    );
  });

  lines.push(
    '  dbms_lob.freetemporary(l_body);',
    '  dbms_lob.freetemporary(l_tags);',
    'end;',
    '/',
    '',
  );

  return lines;
}

function appendClob(variableName, value, indent = '  ') {
  const chunks = splitString(value || '', 3000);
  if (chunks.length === 0) {
    return [];
  }
  return chunks.map((chunk) => `${indent}dbms_lob.append(${variableName}, to_clob(${sqlValue(chunk)}));`);
}

function splitString(value, size) {
  const chunks = [];
  for (let i = 0; i < value.length; i += size) {
    chunks.push(value.slice(i, i + size));
  }
  return chunks;
}

function sqlValue(value) {
  if (value === null || value === undefined || value === '') {
    return 'null';
  }

  const text = String(value);
  for (const delimiter of ['~', '!', '^', '#', '$', '|']) {
    if (!text.includes(`${delimiter}'`) && !text.includes(delimiter)) {
      return `q'${delimiter}${text}${delimiter}'`;
    }
  }

  return `'${text.replace(/'/g, "''")}'`;
}

function timestampValue(value) {
  if (!value) {
    return 'null';
  }
  return `to_timestamp_tz(${sqlValue(value.toISOString())}, 'YYYY-MM-DD"T"HH24:MI:SS.FF3"Z"')`;
}
