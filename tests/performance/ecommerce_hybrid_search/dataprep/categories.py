# Copyright Vespa.ai. All rights reserved.

"""
Assigns a category to each product, as the ESCI dataset doesn't have any.

Each category is described by some phrases. A product gets the category with the phrases most similar to its text,
helped by the scores of related products: The ones that are exact matches for the same queries, and the ones from the same brand.
"""

import numpy as np

OTHER = "other"
# Share of products, the ones with the least certain category, that get the category "other".
OTHER_SHARE = 0.1
BRAND_WEIGHT = 0.5

PHRASES = {
    "fashion": [
        "women's clothing dress top", "men's clothing shirt pants", "shoes boots sneakers sandals",
        "jewelry necklace ring earrings watch", "handbag backpack wallet luggage", "socks underwear bra swimsuit",
        "hat scarf belt sunglasses", "kids clothing",
    ],
    "books": [
        "a novel book", "nonfiction book by an author", "textbook study guide", "children's picture book",
        "comic book manga", "cookbook", "biography history book", "paperback edition",
    ],
    "movies_music": ["movie DVD Blu-ray", "music album CD vinyl", "song mp3", "TV series season"],
    "toys_games": [
        "toy for kids", "board game card game", "jigsaw puzzle", "action figure collectible",
        "doll plush stuffed animal", "building set model kit", "video game",
    ],
    "baby": [
        "baby stroller car seat", "baby bottle feeding", "diapers", "baby blanket swaddle nursery",
        "newborn infant bodysuit",
    ],
    "health_beauty": [
        "makeup lipstick", "skin care cream", "shampoo hair care brush wig", "vitamins dietary supplement",
        "medicine first aid", "medical supplies brace", "massager", "shaving, oral care, personal hygiene",
    ],
    "grocery": ["snack food candy", "coffee tea drink", "sauce spice cooking ingredients", "breakfast cereal bars"],
    "pets": [
        "dog food treats toy collar", "cat litter food tree", "aquarium fish tank", "horse bird small animal supplies",
    ],
    "kitchen": [
        "cookware pan pot", "coffee mug cup drinkware", "kitchen utensils knife", "kitchen appliance blender",
        "dinner plates bowls", "food storage containers water bottle", "bakeware",
    ],
    "home": [
        "furniture sofa chair table desk", "bed sheets comforter pillow mattress", "wall art poster decor",
        "rug curtains", "bathroom towels shower curtain", "lamp ceiling light", "storage organizer shelf",
        "cleaning supplies laundry trash", "candle vase figurine",
    ],
    "tools": [
        "power tool drill", "hand tools", "hardware screws hinges lock", "plumbing faucet toilet",
        "electrical wire outlet switch", "industrial supplies", "safety equipment work gloves", "paint adhesive tape",
    ],
    "garden": [
        "garden plants seeds planter", "lawn mower hose irrigation", "patio umbrella shade outdoor furniture",
        "insect pest control", "fertilizer soil",
    ],
    "sports": [
        "fitness exercise equipment weights", "camping hiking gear", "fishing hunting gear", "bicycle cycling",
        "ball sports equipment", "swimming water sports", "golf darts billiards",
    ],
    "automotive": [
        "car replacement part", "truck accessories", "motorcycle ATV parts", "car wash and care",
        "car light bar decal", "boat trailer parts",
    ],
    "electronics": [
        "cell phone case screen protector", "charger cable adapter", "headphones speaker", "computer laptop monitor",
        "printer ink keyboard mouse", "camera tripod", "television projector", "memory card hard drive",
    ],
    "office_crafts": [
        "pens paper notebook folder", "office supplies labels", "school supplies", "craft supplies paint markers",
        "sewing fabric yarn", "scrapbook stickers stencil",
    ],
    "party_costumes": ["party decorations balloons", "halloween costume cosplay", "christmas ornaments", "wedding supplies favors"],
    "musical_instruments": [
        "guitar strings pedal", "keyboard piano drum", "microphone audio interface", "musical instrument case stand",
    ],
}


def all_phrases() -> list[str]:
    return [phrase for phrases in PHRASES.values() for phrase in phrases]


def text_scores(embeddings: list[tuple[np.ndarray, np.ndarray]]) -> np.ndarray:
    """
    Returns a (product, category) score matrix, as the average over the given (product embeddings, phrase embeddings) pairs.
    The score for a category is the average similarity with its two most similar phrases.
    """
    scores = 0
    for product_embeddings, phrase_embeddings in embeddings:
        similarities = product_embeddings @ phrase_embeddings.T
        columns, start = [], 0
        for phrases in PHRASES.values():
            columns.append(np.sort(similarities[:, start:start + len(phrases)], axis=1)[:, -2:].mean(axis=1))
            start += len(phrases)
        score = np.stack(columns, axis=1)
        score -= score.mean(axis=1, keepdims=True)
        scores = scores + score / score.std() / len(embeddings)
    return scores


def related_scores(scores: np.ndarray, groups: np.ndarray, products: np.ndarray) -> np.ndarray:
    """
    Returns the average score of the other products in the same groups, or zero for products without any.
    Group groups[i] contains product products[i].
    """
    _, groups = np.unique(groups, return_inverse=True)
    sizes = np.bincount(groups)
    group_sums = np.zeros((len(sizes), scores.shape[1]))
    np.add.at(group_sums, groups, scores[products])
    result = np.zeros_like(scores, dtype=float)
    counts = np.zeros(len(scores))
    np.add.at(result, products, group_sums[groups] - scores[products])
    np.add.at(counts, products, sizes[groups] - 1)
    return result / np.maximum(counts, 1)[:, None]


def assign(scores: np.ndarray, query_ids, query_products, brands) -> np.ndarray:
    """Product query_products[i] is an exact match for query query_ids[i]. An empty brand is ignored."""
    brands = np.asarray(brands, dtype=str)
    with_brand = np.flatnonzero(brands != "")
    scores = (scores
              + related_scores(scores, np.asarray(query_ids), np.asarray(query_products))
              + BRAND_WEIGHT * related_scores(scores, brands[with_brand], with_brand))
    top = np.sort(scores, axis=1)
    certainty = top[:, -1] - top[:, -2]
    names = np.array(list(PHRASES) + [OTHER])
    return names[np.where(certainty > np.quantile(certainty, OTHER_SHARE), scores.argmax(axis=1), len(PHRASES))]


if __name__ == "__main__":
    # Self-check: Product 0 and 1 share a query, 2 and 3 share a brand, and 4 is alone.
    s = np.array([[1.0, 0.0], [0.0, 0.5], [3.0, 1.0], [5.0, 1.0], [7.0, 7.0]])
    assert (related_scores(s, np.array(["q", "q"]), np.array([0, 1])) == [[0, 0.5], [1, 0], [0, 0], [0, 0], [0, 0]]).all()
    assert (related_scores(s, np.array(["b", "b", "c"]), np.array([2, 3, 4])) == [[0, 0], [0, 0], [5, 1], [3, 1], [0, 0]]).all()
    print("OK")
