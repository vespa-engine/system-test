# Copyright Vespa.ai. All rights reserved.

import argparse
import hashlib
import html
import logging
import re
import shutil
import urllib.request
from pathlib import Path

import numpy as np
import pandas as pd
from sentence_transformers import SentenceTransformer

import categories

OUTPUT_DIR = Path("./output-data")
CACHE_PATH = "./model_cache"

# Dataset and models are pinned, to be able to recreate the data.
ESCI_REVISION = "7916cdf6ab75a462e77f20ab40428a10923998d5"
ESCI_URL = f"https://media.githubusercontent.com/media/amazon-science/esci-data/{ESCI_REVISION}/shopping_queries_dataset"
MODEL_NAME = "Snowflake/snowflake-arctic-embed-xs"
MODEL_REVISION = "d8c86521100d3556476a063fc2342036d45c106f"
# Only used to assign categories.
CATEGORY_MODEL_NAME = "BAAI/bge-small-en-v1.5"
CATEGORY_MODEL_REVISION = "5c38ec7c405ec4b44b94cc5a9bb96e735b38267a"

QUERY_PROMPT = "Represent this sentence for searching relevant passages: "
CHUNK_SIZE = 50_000
SEED = 42

MIN_EXACT_MATCHES = 3
MIN_CATEGORY_SHARE = 0.75

logging.basicConfig(level=logging.INFO, format="%(asctime)s - %(levelname)s - %(message)s")


def download_esci(name: str) -> Path:
    path = OUTPUT_DIR / f"shopping_queries_dataset_{name}.parquet"
    if not path.exists():
        logging.info(f"Downloading {path.name}")
        partial = path.with_suffix(".partial")
        with urllib.request.urlopen(f"{ESCI_URL}/{path.name}") as response, open(partial, "wb") as f:
            shutil.copyfileobj(response, f)
        partial.rename(path)
    return path


def clean_text(text) -> str:
    """Strips HTML, characters not allowed in Vespa strings, and extra whitespace."""
    if not isinstance(text, str):
        return ""
    text = re.sub(r"</?[a-zA-Z][^<>]*>|<!--.*?-->", " ", html.unescape(text), flags=re.DOTALL)
    return re.sub(r"[\s\x00-\x1f\x7f-\x9f\ufdd0-\ufdef\ufffe\uffff]+", " ", text).strip()


def has_words(text: pd.Series) -> pd.Series:
    return text.str.contains(r"[^\W_]", regex=True)


def prepare_products(raw: pd.DataFrame) -> tuple[pd.DataFrame, dict[str, str]]:
    """
    Returns unique products with a title and a description,
    and the ESCI id of the product that is kept for each ESCI id (including duplicates).
    """
    bullets = raw["product_bullet_point"].map(clean_text)
    products = pd.DataFrame({
        "esci_id": raw["product_id"],
        "title": raw["product_title"].map(clean_text),
        "description": bullets.where(has_words(bullets), raw["product_description"].map(clean_text)),
        "brand": raw["product_brand"].map(clean_text).str.lower(),
    })
    products = products[has_words(products["title"]) & has_words(products["description"])]
    kept_id = products.groupby(["title", "description"], sort=False)["esci_id"].transform("first")
    kept_ids = dict(zip(products["esci_id"], kept_id))
    return products[products["esci_id"] == kept_id].reset_index(drop=True), kept_ids


def exact_matches(judgments: pd.DataFrame, products: pd.DataFrame, kept_ids: dict[str, str]) -> pd.DataFrame:
    """Returns the distinct (query_id, id) pairs where the product is an exact match for the query."""
    ids = dict(zip(products["esci_id"], products["id"]))
    exact = judgments[judgments["esci_label"] == "E"]
    exact = exact.assign(id=exact["product_id"].map(kept_ids).map(ids)).dropna(subset=["id"])
    return exact.astype({"id": int}).drop_duplicates(["query_id", "id"])


def select_queries(exact: pd.DataFrame, products: pd.DataFrame, num_queries: int) -> pd.DataFrame:
    """Selects queries where most of the exact matches share a category. This category is used as filter for the query."""
    exact = exact.assign(category=products["category"].to_numpy()[exact["id"]])
    num_matches = exact.groupby("query_id").size()
    counts = exact[exact["category"] != categories.OTHER].groupby(["query_id", "category"]).size()
    top = counts.reset_index(name="count").sort_values(["query_id", "count"], ascending=[True, False]).drop_duplicates("query_id")
    top["matches"] = top["query_id"].map(num_matches)
    top = top[(top["matches"] >= MIN_EXACT_MATCHES) & (top["count"] >= MIN_CATEGORY_SHARE * top["matches"])]
    logging.info(f"{len(top)} of {len(num_matches)} queries with exact matches can be used")
    if len(top) < num_queries:
        raise ValueError(f"Only {len(top)} queries can be used, but {num_queries} were requested")
    queries = top.merge(exact[["query_id", "query"]].drop_duplicates("query_id"), on="query_id")
    return queries[["query_id", "query", "category"]].sample(num_queries, random_state=SEED).reset_index(drop=True)


def embed(name: str, texts: list[str], model_name: str, revision: str, max_seq_length: int = 512) -> np.ndarray:
    """Embeds the texts in chunks. Each chunk is saved to disk, such that an interrupted run can be continued."""
    key = hashlib.sha256(f"{model_name} {revision} {max_seq_length}".encode())
    for text in texts:
        key.update(b"\0" + text.encode())
    chunk_dir = OUTPUT_DIR / "embeddings" / f"{name}-{key.hexdigest()[:16]}"
    chunk_dir.mkdir(parents=True, exist_ok=True)
    model = None
    for start in range(0, len(texts), CHUNK_SIZE):
        path = chunk_dir / f"{start:08}.npy"
        if path.exists():
            continue
        if model is None:
            model = SentenceTransformer(model_name, revision=revision, cache_folder=CACHE_PATH)
            model.max_seq_length = max_seq_length
        logging.info(f"Embedding {name}: {start} of {len(texts)}")
        embeddings = model.encode(texts[start:start + CHUNK_SIZE], batch_size=128, normalize_embeddings=True)
        partial = path.with_suffix(".partial")
        with open(partial, "wb") as f:
            np.save(f, embeddings.astype(np.float32))
        partial.rename(path)
    return np.concatenate([np.load(path) for path in sorted(chunk_dir.glob("*.npy"))])


def assign_categories(products: pd.DataFrame, embeddings: np.ndarray, train_exact: pd.DataFrame) -> pd.Series:
    title_embeddings = embed("titles", products["title"].tolist(), CATEGORY_MODEL_NAME, CATEGORY_MODEL_REVISION, 64)
    phrases = categories.all_phrases()
    model = SentenceTransformer(MODEL_NAME, revision=MODEL_REVISION, cache_folder=CACHE_PATH)
    category_model = SentenceTransformer(CATEGORY_MODEL_NAME, revision=CATEGORY_MODEL_REVISION, cache_folder=CACHE_PATH)
    scores = categories.text_scores([
        (embeddings, model.encode([f"Item: Title: {p}" for p in phrases], normalize_embeddings=True)),
        (title_embeddings, category_model.encode(phrases, normalize_embeddings=True)),
    ])
    return pd.Series(categories.assign(scores, train_exact["query_id"], train_exact["id"], products["brand"]))


def prepare(raw_products: pd.DataFrame, judgments: pd.DataFrame, num_products: int, num_queries: int) -> tuple[pd.DataFrame, pd.DataFrame]:
    products, kept_ids = prepare_products(raw_products)
    logging.info(f"{len(products)} unique products with title and description")
    products = products.sample(num_products, random_state=SEED).reset_index(drop=True)
    products["id"] = products.index
    # The price is only used by the update test.
    products["price"] = np.random.default_rng(SEED).integers(100, 10_000, len(products))

    documents = "Item: Title: " + products["title"] + " Description: " + products["description"]
    embeddings = embed("products", documents.tolist(), MODEL_NAME, MODEL_REVISION)
    # The queries are taken from the test split, so only the train split is used to assign categories.
    train = judgments[judgments["split"] == "train"]
    products["category"] = assign_categories(products, embeddings, exact_matches(train, products, kept_ids))
    products["embedding"] = list(embeddings)

    test = judgments[judgments["split"] == "test"]
    queries = select_queries(exact_matches(test, products, kept_ids), products, num_queries)
    model = SentenceTransformer(MODEL_NAME, revision=MODEL_REVISION, cache_folder=CACHE_PATH)
    queries["embedding"] = list(model.encode([QUERY_PROMPT + q for q in queries["query"]], normalize_embeddings=True))
    return products, queries


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--num_products", type=int, default=1_000_000, help="Number of products to sample")
    parser.add_argument("--num_queries", type=int, default=10_000, help="Number of queries to sample")
    args = parser.parse_args()

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    us_only = [("product_locale", "==", "us")]
    products, queries = prepare(
        pd.read_parquet(download_esci("products"), filters=us_only),
        pd.read_parquet(download_esci("examples"), filters=us_only),
        args.num_products,
        args.num_queries,
    )
    products.to_parquet(OUTPUT_DIR / "products.parquet")
    queries.to_parquet(OUTPUT_DIR / "queries.parquet")
    logging.info(f"Saved {len(products)} products and {len(queries)} queries to {OUTPUT_DIR}")
    logging.info(f"Share of products per category:\n{products['category'].value_counts(normalize=True)}")
    logging.info(f"Share of queries per category:\n{queries['category'].value_counts(normalize=True)}")


if __name__ == "__main__":
    main()
