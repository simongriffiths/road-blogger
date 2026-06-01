create vector index idx_site_page_chunks_embedding_hnsw
  on site_page_chunks (embedding)
  organization inmemory neighbor graph
  distance cosine;
