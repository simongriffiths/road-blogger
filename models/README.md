# Embedding Model Manifests

ROAD Blogger treats embedding models as explicit database bootstrap artifacts.

The ONNX model binary is not committed to this repository. The MVP path is to load an Oracle-compatible augmented ONNX model into each site schema with `DBMS_VECTOR.LOAD_ONNX_MODEL_CLOUD`.

Current MVP model:

```text
source model: Oracle prebuilt all_MiniLM_L12_v2 augmented ONNX
schema model: ALL_MINILM_L12_V2
dimension: 384
distance: COSINE
provider: database
```

The raw Hugging Face `sentence-transformers/all-MiniLM-L6-v2` ONNX export was tested and rejected for the in-database model path because Oracle AI Database could fetch it but could not load it as an embedding model. Use an augmented ONNX model that accepts text input and returns the embedding vector directly.

Required schema bootstrap privileges:

```sql
grant create mining model to <site_schema>;
grant execute on C##CLOUD$SERVICE.DBMS_CLOUD$PDBCS_260515_0 to <site_schema>;
```

The `DBMS_CLOUD` grant is ADB-specific and was required on the Free ADB dev environment for `DBMS_VECTOR.LOAD_ONNX_MODEL_CLOUD` to access `DBMS_CLOUD.GET_OBJECT`.

Treat model changes as search-index migrations. A new model or source revision means existing page chunks should be re-embedded and the vector index rebuilt.

The installer script should be updated to wrap the validated `LOAD_ONNX_MODEL_CLOUD` path before routine use:

```bash
bin/install-embedding-model.sh --env dev
```
