# Copyright Vespa.ai. All rights reserved.

"""
Analyzes how much the top 10 results from Vespa and Elasticsearch overlap, based on result files from vespa-fbench.

The result files must be created with a single client that sends each query exactly once:
Result i in both files must be for query i, as the result files don't contain the queries.
"""

import argparse
import json
import logging
import os
from typing import Dict, List, Optional

import matplotlib.pyplot as plt
import seaborn as sns

FBENCH_DELIMITER = "\n[--xxyyzz--FBENCH_MAGIC_DELIMITER--zzyyxx--]\n"


def parse_response(response: str) -> Optional[Dict[int, float]]:
    """
    Returns the score per product id for a response from Vespa or Elasticsearch, or None if the query failed.
    Note: The "URL FETCH FAILED" text from vespa-fbench cannot be used, as it is written for all Elasticsearch responses.
    """
    body = next((line for line in response.split("\n") if line.startswith("{")), None)
    try:
        result = json.loads(body) if body else {}
    except json.JSONDecodeError:
        return None
    if "root" in result:
        root = result["root"]
        if "errors" in root or not root["coverage"]["full"]:
            return None
        return {hit["fields"]["id"]: hit["relevance"] for hit in root.get("children", [])}
    if "hits" in result:
        if result["timed_out"] or result["_shards"]["failed"] > 0:
            return None
        return {int(hit["_id"]): hit["_score"] for hit in result["hits"]["hits"]}
    return None


def read_results(path: str, num_queries: int) -> List[Optional[Dict[int, float]]]:
    with open(path, "r") as file:
        responses = file.read().split(FBENCH_DELIMITER)[:-1]
    if len(responses) != num_queries:
        raise ValueError(f"Expected {num_queries} responses in {path}, but found {len(responses)}")
    results = [parse_response(response) for response in responses]
    for i, result in enumerate(results):
        if result is None:
            logging.warning(f"Query {i + 1} failed in {path}")
    return results


def analyze(vespa_results: List[Optional[Dict[int, float]]], es_results: List[Optional[Dict[int, float]]]) -> dict:
    """Queries that failed for one of the engines, or that have no hits from both, are not part of the overlap."""
    pairs = [(v, e) for v, e in zip(vespa_results, es_results) if v is not None and e is not None]
    overlaps = [len(v.keys() & e.keys()) / max(len(v), len(e)) for v, e in pairs if v or e]
    score_diffs = [abs(v[id] - e[id]) / abs(e[id]) for v, e in pairs for id in v.keys() & e.keys()]
    return {
        "overlaps": overlaps,
        "avg_overlap": sum(overlaps) / len(overlaps) if overlaps else 0.0,
        "avg_score_diff": sum(score_diffs) / len(score_diffs) if score_diffs else 0.0,
        "failed_vespa": sum(v is None for v in vespa_results),
        "failed_es": sum(e is None for e in es_results),
        "no_hits_vespa": sum(not v for v, _ in pairs),
        "no_hits_es": sum(not e for _, e in pairs),
        "no_hits_both": sum(not v and not e for v, e in pairs),
        "under_10_hits_vespa": sum(len(v) < 10 for v, _ in pairs),
        "under_10_hits_es": sum(len(e) < 10 for _, e in pairs),
    }


def plot_overlap(overlaps: List[float], avg_overlap: float, output_path: str, query_mode: str):
    sns.histplot(overlaps, bins=[x / 10 for x in range(11)])
    plt.title(f"Overlap in the top 10 results for {query_mode}")
    plt.legend([f"Evaluated queries: {len(overlaps)}"])
    plt.text(
        0.5,
        0.5,
        f"Average overlap: {avg_overlap:.2f}",
        horizontalalignment="center",
        verticalalignment="center",
        transform=plt.gca().transAxes,
    )
    plt.savefig(os.path.join(output_path, "overlap_histogram_" + query_mode + ".png"))
    # Clear the plot for the next iteration
    plt.clf()


def self_check():
    vespa = 'URL: /search/\n\n{"root":{"coverage":{"full":true},"children":[{"relevance":2.0,"fields":{"id":1}},{"relevance":1.0,"fields":{"id":2}}]}}\nTIME USED: 0.1 s\n'
    es = 'URL: /product/_search/\n\n{"timed_out":false,"_shards":{"failed":0},"hits":{"hits":[%s]}}\nFBENCH: URL FETCH FAILED!\n'
    hits = lambda ids: es % ",".join(f'{{"_id":"{id}","_score":2.0}}' for id in ids)
    assert parse_response(vespa) == {1: 2.0, 2: 1.0}
    assert parse_response(hits([1, 3])) == {1: 2.0, 3: 2.0}
    assert parse_response('{"root":{"errors":[{"code":17}]}}') is None
    assert parse_response(vespa.replace('"full":true', '"full":false')) is None  # Partial result, e.g. after a timeout
    assert parse_response('{"error":{},"status":400}') is None
    assert parse_response("\nFBENCH: URL FETCH FAILED!\n") is None
    result = analyze([{1: 2.0, 2: 1.0}, None, {}, {}], [dict.fromkeys(range(1, 11), 2.0), {1: 1.0}, {}, {1: 1.0}])
    assert result["overlaps"] == [0.2, 0.0]
    assert result["avg_score_diff"] == 0.25
    assert (result["failed_vespa"], result["failed_es"], result["no_hits_both"]) == (1, 0, 1)
    print("OK")


def main():
    parser = argparse.ArgumentParser(description="Analyze overlap.")
    parser.add_argument(
        "--querymodes",
        nargs="+",
        default=["weak_and", "weak_and_filter", "semantic", "semantic_filter", "hybrid", "hybrid_filter"],
        help="Query modes to analyze. The query mode is added to the name of the result files: result.txt -> result_weak_and.txt",
    )
    parser.add_argument("--vespa_fbench_output_path", default="fbench_output_vespa.txt")
    parser.add_argument("--es_fbench_output_path", default="fbench_output_es.txt")
    parser.add_argument("--num_queries", type=int, default=10_000, help="Expected number of responses in each result file")
    parser.add_argument("--output_path", default=".")
    parser.add_argument("--self_check", action="store_true", help="Only test this script")
    args = parser.parse_args()
    if args.self_check:
        self_check()
        return

    logging.basicConfig(level=logging.INFO)
    os.makedirs(args.output_path, exist_ok=True)
    for query_mode in args.querymodes:
        vespa_results, es_results = (
            read_results(path.replace(".txt", f"_{query_mode}.txt"), args.num_queries)
            for path in (args.vespa_fbench_output_path, args.es_fbench_output_path)
        )
        result = analyze(vespa_results, es_results)
        overlaps = result.pop("overlaps")
        logging.info(f"{query_mode}: {json.dumps(result)}")
        plot_overlap(overlaps, result["avg_overlap"], args.output_path, query_mode)


if __name__ == "__main__":
    main()
