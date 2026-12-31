# Dataprep

This folder contains the scripts to prepare the data for the hybrid search benchmark.
The data is based on the US products and queries from Amazon's Shopping Queries Dataset (ESCI): https://github.com/amazon-science/esci-data.
It is licensed under Apache-2.0, Copyright Amazon.com, Inc. or its affiliates.

The dataset preparation is done in two steps:

1. `download_and_prep.py`: Downloads the dataset, and creates one .parquet file with products and one with queries, including embeddings.
2. `generate_feed_query.py`: Generates feed, update and query files for Vespa and Elasticsearch from the .parquet files.

## Overview

### Products

1. Strip HTML, control characters and extra whitespace.
2. Use the bullet points as `description`, or the product description if there are no bullet points.
3. Drop products without title or description, and duplicates.
4. Sample 1M products.
5. Create embeddings.
   1. Using the 384-dimensional [snowflake-arctic-embed-xs](https://huggingface.co/Snowflake/snowflake-arctic-embed-xs) model.
   2. Make sure torch is installed with mps-accelerator support, see https://huggingface.co/docs/accelerate/en/usage_guides/mps
   3. Prompt: `Item: Title: {title} Description: {description}`
6. Assign a category to each product, as ESCI doesn't have any. See `categories.py` for how this works.
   The 10% with the least certain category get the category `other`.
7. Add a random price, which is only used by the update test.

### Queries

1. Use the queries in the test split. The train split is used when assigning categories.
2. Keep the queries with at least 3 exact matches among the products, where at least 75% of them have the same category.
   This category is used as filter.
3. Sample 10k queries. The query text is used as is.
4. Create embeddings, using the prompt `Represent this sentence for searching relevant passages: {query}`.

## Prepare the environment

First, install python dependencies.

It is recommended to use a virtual environment (i.e [pyenv](https://formulae.brew.sh/formula/pyenv))

Python 3.11 or later is required (pillow 13.x does not support Python 3.10).
Python 3.13 is recommended.

Run from this directory (`dataprep/`):

```bash
pip install .
```

## Running the scripts

### download_and_prep.py

Now you can run:

```bash
python download_and_prep.py
```

to download and prepare the data.
Note that this script will take a few hours to run, as it needs to generate embeddings for each product.
If it is interrupted, run it again to continue with the remaining embeddings.
On a Mac, GPU memory use grows with each chunk of 50k products, and the script can be killed (seen with 36 GB of memory).
If so, also run it again to continue. This can take several restarts for 1M products.
Use `--num_products` and `--num_queries` to create a smaller dataset.

Running the script will download and save the dataset (1.2 GB) and the embeddings to an `output-data` folder relative to this script.
The models will be downloaded and cached to `model_cache` folder relative to this script.
The final output will be saved to `output-data/products.parquet` and `output-data/queries.parquet`.

The versions of the dataset and the models are pinned and all sampling uses fixed seeds.
The embeddings can still differ slightly between machines, so the files used by the tests are the ones uploaded to
`https://data.vespa-cloud.com/tests/performance/ecommerce_hybrid_search_esci`.

### generate_feed_query.py

After the data is prepared, you can run:

```bash
python generate_feed_query.py --mode all
```

to generate the feed, update and query files for Vespa and Elasticsearch, with 1M products and 10k queries.

These modes are available:

- `all`: Generates feed, update and query files for Vespa and Elasticsearch.
- `feed`: Generates only the feed files for both Vespa and Elasticsearch.
- `update`: Generates only the update files for both Vespa and Elasticsearch.
- `query`: Generates only the query files for both Vespa and Elasticsearch.

## Output

After running `generate_feed_query.py`, the following files will be generated in a new folder `output-data/{%Y%m%d-%H%M%S}`.
The folder will contain the following files:

### Feed files

- `es_feed-{num_samples}.json.zst`: Elasticsearch feed file.
- `vespa_feed-{num_samples}.json.zst`: Vespa feed file.

### Update files

- `es_update-{num_samples}.json.zst`: Elasticsearch update file for the price field.
- `vespa_update-{num_samples}.json.zst`: Vespa update file for the price field.

### Query files

For each of the query modes `weak_and`, `semantic` and `hybrid`, the following files will be generated:

- `vespa_queries-{mode}-{num_queries}.json`: Vespa query file.
- `vespa_queries-{mode}-filter-{num_queries}.json`: Vespa query file using the category field as filter.
- `es_queries-{mode}-{num_queries}.json`: Elasticsearch query file.
- `es_queries-{mode}-filter-{num_queries}.json`: Elasticsearch query file using the category field as filter.

### Vespa feed format

Will be jsonl-formatted and compressed using `zstd` with compression level 1. 
Each line is a json object representing a document.

```json
{
    "put": "id:product:product::fashion0",
    "fields": {
        "id": 0,
        "title": "Dickies Girl Junior's Original 4 Pocket Skinny Leg Pant, Charcoal, 9",
        "category": "fashion",
        "description": "Midrise sits below the waist Form fitting and is tapered through the hip and thigh ...",
        "price": 983,
        "embedding": [
            0.04066024348139763,
            # ... 384 floats
            0.0030409386
        ]
    }
}
```

### Elasticsearch feed format

Will be newline-delimited JSON, compressed using `zstd` with compression level 1,
with alternating lines of action and data source, see [https://www.elastic.co/guide/en/elasticsearch/reference/current/docs-bulk.html](https://www.elastic.co/guide/en/elasticsearch/reference/current/docs-bulk.html).

```json
{"index": {"_index": "product", "_id": "0"}}
{"title": "Dickies Girl Junior's Original 4 Pocket Skinny Leg Pant, Charcoal, 9", "category": "fashion", "description": "Midrise sits below the waist ...", "price": 983, "embedding": [0.04066024348139763, ... 0.0030409386]}
```

## Comparing the results of Vespa and Elasticsearch

`../common/analyze_overlap.py` calculates how much the top 10 results of the engines overlap.
It reads the responses saved by `vespa-fbench`, which is part of the Vespa installation (`/opt/vespa/bin`).
Each query must be sent exactly once, by a single client, so the performance tests don't produce these files.

With the same data fed to both engines, run this in the folder with the query files.
Do it once for Vespa, and once for Elasticsearch with `engine=es port=9200`:

```bash
engine=vespa port=8080
for mode in weak_and weak_and-filter semantic semantic-filter hybrid hybrid-filter; do
  vespa-fbench -n 1 -c 0 -r 0 -s 1800 -P -q ${engine}_queries-$mode-10k.json -o fbench_output_${engine}_${mode/-/_}.txt localhost $port
done
```

Then compare them. This logs the results, and saves a histogram per query mode:

```bash
pip install -r ../../../common/requirements.txt
python ../../../common/analyze_overlap.py
```
