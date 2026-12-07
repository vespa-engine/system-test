# Copyright Vespa.ai. All rights reserved.
"""OpenSearch index settings and query files, derived from the Elasticsearch ones.

  python3 os_port.py settings <app_es/index-settings.json> <faiss|lucene> <out.json>
  python3 os_port.py queries  <es_queries-*.json> <os_queries-*.json>
  python3 os_port.py check                                        # self-test of the translation

Settings: the Elasticsearch file with one change: the `embedding` dense_vector (dims, dot_product, hnsw m / ef_construction)
becomes a knn_vector with the same dimension and HNSW parameters, space innerproduct (= dot product), on the given engine, and
the index gets `index.knn: true`. Analyser, text fields, keyword, numeric fields, shards and replicas are copied as they are.

Queries: the fbench files alternate an endpoint line and a JSON request line. Each request is translated one to one:
  - lexical (`query` only): unchanged;
  - vector (Elasticsearch top-level `knn`): `query.knn.embedding` with the same vector, k = Elasticsearch k,
    method_parameters.ef_search = Elasticsearch num_candidates, and the same category term filter as an efficient k-NN filter;
  - hybrid (Elasticsearch `query` + `knn` in one request, which Elasticsearch scores as the sum of the two): bool should
    [the Elasticsearch query, the knn query], which OpenSearch also scores as the sum.
size, `fields` and `_source` are kept. One difference remains: OpenSearch's knn query keeps k results per segment, where
Elasticsearch's top-level knn keeps k overall, so a hybrid query on a multi-segment index can combine more vector candidates
before the top hits are taken.
"""
from __future__ import annotations

import copy
import json
import sys


def settings(es: dict, engine: str) -> dict:
    assert engine in ("faiss", "lucene"), engine
    d = copy.deepcopy(es)
    emb = d["mappings"]["properties"]["embedding"]
    assert emb["type"] == "dense_vector" and emb["similarity"] == "dot_product" and emb["index_options"]["type"] == "hnsw", emb
    opts = emb["index_options"]
    d["mappings"]["properties"]["embedding"] = {
        "type": "knn_vector",
        "dimension": emb["dims"],
        "method": {"name": "hnsw", "engine": engine, "space_type": "innerproduct",
                   "parameters": {"m": opts["m"], "ef_construction": opts["ef_construction"]}},
    }
    d["settings"]["index"] = {**d["settings"].get("index", {}), "knn": True}
    return d


def knn_clause(k: dict) -> dict:
    assert set(k) <= {"field", "query_vector", "k", "num_candidates", "filter"}, k
    body = {"vector": k["query_vector"], "k": k["k"], "method_parameters": {"ef_search": k["num_candidates"]}}
    if k.get("filter"):
        body["filter"] = {"bool": {"filter": k["filter"]}}
    return {"knn": {k["field"]: body}}


def request(es: dict) -> dict:
    q = dict(es)
    knn = q.pop("knn", None)
    if knn is None:
        return q
    kc = knn_clause(knn)
    q["query"] = {"bool": {"should": [q["query"], kc]}} if "query" in q else kc
    return q


def queries(src: str, dst: str) -> int:
    n = 0
    with open(src) as f, open(dst, "w") as out:
        while True:
            endpoint = f.readline()
            if not endpoint:
                break
            body = f.readline()
            assert endpoint.startswith("/product/_search"), endpoint
            out.write(endpoint)
            out.write(json.dumps(request(json.loads(body)), ensure_ascii=True) + "\n")
            n += 1
    return n


def check() -> None:
    v = [0.1, -0.2]
    lex = {"multi_match": {"query": "red shoe", "fields": ["title", "description"], "type": "best_fields"}}
    flt = [{"term": {"category": "Books"}}]
    es_knn = {"field": "embedding", "query_vector": v, "num_candidates": 100, "k": 100}
    assert request({"size": 10, "_source": False, "query": lex}) == {"size": 10, "_source": False, "query": lex}
    sem = request({"size": 10, "_source": False, "knn": {**es_knn, "filter": flt}})
    assert sem == {"size": 10, "_source": False, "query": {"knn": {"embedding": {
        "vector": v, "k": 100, "method_parameters": {"ef_search": 100}, "filter": {"bool": {"filter": flt}}}}}}, sem
    lexf = {"bool": {"must": lex, "filter": flt}}
    hyb = request({"size": 10, "_source": False, "query": lexf, "knn": {**es_knn, "filter": flt}})
    assert hyb["query"]["bool"]["should"][0] == lexf and hyb["query"]["bool"]["should"][1] == sem["query"], hyb
    hyb_u = request({"size": 10, "_source": False, "query": lex, "knn": es_knn})
    assert hyb_u["query"]["bool"]["should"][1]["knn"]["embedding"].get("filter") is None
    es = {"settings": {"number_of_shards": 1}, "mappings": {"properties": {"embedding": {
        "type": "dense_vector", "dims": 384, "index": True, "similarity": "dot_product",
        "index_options": {"type": "hnsw", "ef_construction": 200, "m": 16}}}}}
    s = settings(es, "faiss")
    assert s["settings"]["index"]["knn"] is True and s["mappings"]["properties"]["embedding"]["method"]["parameters"] == {"m": 16, "ef_construction": 200}
    print("ok")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "settings":
        with open(sys.argv[2]) as f, open(sys.argv[4], "w") as out:
            json.dump(settings(json.load(f), sys.argv[3]), out, indent=2)
            out.write("\n")
    elif cmd == "queries":
        print(queries(sys.argv[2], sys.argv[3]), "requests ->", sys.argv[3])
    elif cmd == "check":
        check()
    else:
        sys.exit(__doc__)
