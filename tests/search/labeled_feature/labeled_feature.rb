# Copyright Vespa.ai. All rights reserved.
require 'indexed_streaming_search_test'
require 'json'

# Tests the 'labeled' rank feature: labeled(bm25|item, ...) gives a sparse tensor with scores for the
# query terms carrying query item labels, with dimensions chosen by the named arguments
# (label / label.N, fields, elements), optionally restricted to one field, with a given cell type.
#
# The expected tensors are calculated from a model of the documents below, which are also what is fed.
class LabeledFeatureTest < IndexedStreamingSearchTest

  # The documents, with the list of elements of each field (one element for a single-value field)
  DOCS = [
    { 'content' => ['a a a b c d e'], 'contenta' => ['a a a1 b c d e', 'a a2 a2 b2 c2 d2 e2'], 'tags' => ['red', 'blue'],
      'coordinates' => [1.0, 0.0, 0.0], 'categories' => { 'sports' => 2.0, 'news' => 1.0 },
      'interests' => { 'a' => 2, 'b' => 3 }, 'latitude' => 63.1, 'manual_zcurve' => ['5'],
      'persons' => [['john', 1980], ['jane', 1990]], 'attributes' => { 'color' => 'red', 'size' => 'large' } },
    { 'content' => ['a a b'],         'contenta' => ['a1 a1 b1', 'a a b'],                      'tags' => ['red'],
      'coordinates' => [0.0, 1.0, 0.0], 'categories' => { 'news' => 3.0 },
      'interests' => { 'b' => 1 }, 'latitude' => 63.2, 'manual_zcurve' => ['7'],
      'persons' => [['jane', 1985], ['john', 1980], ['john', 1990]], 'attributes' => { 'color' => 'blue', 'shade' => 'red' } },
    { 'content' => ['a d'],           'contenta' => ['a d1', 'a2 d'],                           'tags' => ['green'],
      'coordinates' => [0.0, 0.0, 5.0], 'categories' => { 'music' => 1.0 },
      'interests' => { 'c' => 4 }, 'latitude' => 63.5, 'manual_zcurve' => ['5'],
      'persons' => [['bob', 1980]], 'attributes' => { 'color' => 'red', 'size' => 'small' } }
  ]
  # The query vector for nearestNeighbor: the euclidean distances to the documents are 1, 1 and sqrt(27)
  QUERY_VECTOR = [1.0, 1.0, 0.0]
  # The query tensor for sparseTensorWand: the dot products with the documents are 2.5, 1.5 and 0
  QUERY_CATEGORIES = { 'sports' => 1.0, 'news' => 0.5 }
  # All locations have this longitude, so that the distance is the difference in latitude
  LONGITUDE = 10.4
  # From searchlib/src/vespa/searchlib/common/locationiterators.cpp
  MICRODEGREES_TO_KM = 1.0e-6 * (Math::PI / 180.0) * 6371.0088
  INDEX_FIELDS = ['content', 'contenta']
  # These must match the rank-properties in test.sd
  AVG_FIELD_LENGTH = { 'content' => 4.0, 'contenta' => 8.0 }
  AVG_ELEMENT_LENGTH = { 'content' => 4.0, 'contenta' => 4.0 }
  DEFAULT_BM25 = { 'k1' => 1.2, 'b' => 0.75 }
  TUNED_BM25 = { 'k1' => 1.5, 'b' => 0.3 }
  # The labels of the nearestNeighbor and sparseTensorWand items, with itemRawScore(<label>) match features
  RAW_SCORE_LABELS = ['nn', 'near', 'stw', 'cats', 'dp', 'w', 'sdp', 'geo']
  CLAUSE_WEIGHTS = { 'c1' => 2.0, 'c2' => 0.5 }
  EPS = 1e-5 # most cells are float

  # A query term searching a single field, carrying a label unless _label_ is nil
  Term = Struct.new(:field, :word, :label)
  # persons contains sameElement(name contains _name_, year = _year_), matching the elements with both
  SameElement = Struct.new(:name, :year, :label) do
    def field
      'persons'
    end
  end
  # An item matching the entries of the map field attributes with both _key_ and _value_, sent to the backend as
  # a sameElement over the map field. The _kind_ is how it is written in YQL:
  #   :map_match     attributes contains mapMatch(key contains _key_, value contains _value_)
  #   :map_access    attributes{_key_} contains _value_
  #   :same_element  attributes contains sameElement(key contains _key_, value contains _value_)
  # Only :same_element can carry a label: mapMatch and map access take no annotations.
  MapEntry = Struct.new(:kind, :key, :value, :label) do
    def field
      'attributes'
    end
  end
  # A labeled() query item wrapper, giving _score_ to _label_ when _child_ matches
  Wrapper = Struct.new(:child, :label, :score)
  # A nearestNeighbor query item searching field coordinates with query(q), carrying _label_. With
  # targetHits above the number of documents, it matches the documents within _threshold_ (if given)
  # in both indexed and streaming search.
  NearestNeighbor = Struct.new(:label, :threshold) do
    def field
      'coordinates'
    end
  end
  # A sparseTensorWand query item searching field categories with query(qc), carrying _label_. With
  # targetHits above the number of documents, it matches the documents with a dot product above
  # _threshold_ (default 0) in both indexed and streaming search.
  SparseTensorWand = Struct.new(:label, :threshold) do
    def field
      'categories'
    end
  end
  # Other query operators giving a raw score, carrying _label_ and searching the field given by _kind_:
  #   :dot_product         dotProduct(interests, {a:10, b:1})       raw score: the dot product (23, 1, -)
  #   :wand                wand(interests, {b:5, c:2})              raw score: the dot product (15, 5, 8)
  #   :sparse_dot_product  sparseTensorDotProduct(categories, ...)  raw score: the dot product (2, 6, 0.5)
  #   :geo                 geoLocation(location, 63.0, 10.4, 40 km) raw score: 1 / (1 + distance in km)
  RawScoreOperator = Struct.new(:kind, :label) do
    def field
      { dot_product: 'interests', wand: 'interests', sparse_dot_product: 'categories', geo: 'location' }.fetch(kind)
    end
  end
  DOT_PRODUCT_WEIGHTS = { 'a' => 10, 'b' => 1 }
  WAND_WEIGHTS = { 'b' => 5, 'c' => 2 }
  SPARSE_DOT_PRODUCT_WEIGHTS = { 'news' => 2.0, 'music' => 0.5 }
  GEO_LATITUDE = 63.0
  GEO_RADIUS_KM = 40

  # A labeled() rank feature, with the named arguments in the order given in the schema
  class Feature
    attr_reader :variant, :args

    def initialize(variant, args)
      @variant = variant
      @args = args
    end

    # The feature name as normalized by the config model
    def name
      "labeled(#{variant}," + args.map { |n, v| "\"#{n}:#{v}\"" }.join(',') + ')'
    end

    # The dimensions given by label.1, label.2, ..., or nil when the whole label is used
    def label_part_dims
      dims = args.keys.grep(/^label\.\d$/).sort.map { |n| args[n] }
      dims.empty? ? nil : dims
    end

    def dims
      args.select { |n, v| n == 'fields' || n == 'elements' || n.start_with?('label') }.values.sort
    end

    def type
      cell_type = args.fetch('celltype', 'float')
      dim_list = dims.map { |d| "#{d}{}" }.join(',')
      cell_type == 'double' ? "tensor(#{dim_list})" : "tensor<#{cell_type}>(#{dim_list})"
    end
  end

  def self.final_test_methods
    ['test_labeled_feature_validation']
  end

  def setup
    set_owner('arnej')
  end

  # The match-features of the default rank profile in test.sd
  def default_features
    [Feature.new('item', 'label' => 'l'),
     Feature.new('item', 'label' => 'l', 'celltype' => 'double'),
     Feature.new('item', 'label' => 'l', 'fields' => 'f'),
     Feature.new('item', 'label' => 'l', 'field' => 'content'),
     Feature.new('item', 'label' => 'l', 'field' => 'contenta', 'elements' => 'e'),
     Feature.new('item', 'label' => 'l', 'field' => 'location', 'fields' => 'f'),
     Feature.new('item', 'label' => 'l', 'field' => 'manual', 'fields' => 'f'),
     Feature.new('item', 'label.1' => 'clause'),
     Feature.new('item', 'field' => '-', 'label' => 'l'),
     Feature.new('bm25', 'label' => 'l'),
     Feature.new('bm25', 'label' => 'l', 'fields' => 'f'),
     Feature.new('bm25', 'label' => 'l', 'field' => 'contenta', 'celltype' => 'double'),
     Feature.new('bm25', 'label' => 'l', 'field' => 'contenta', 'elements' => 'e'),
     Feature.new('bm25', 'label' => 'l', 'fields' => 'f', 'elements' => 'e'),
     Feature.new('bm25', 'label.1' => 'clause', 'label.2' => 'variant'),
     Feature.new('bm25', 'fields' => 'f', 'label.1' => 'clause', 'label.2' => 'variant')]
  end

  def test_labeled_feature
    set_description('Test the labeled rank feature, with its variants and arguments, in match features and ranking expressions')
    deploy_app(SearchApp.new.sd(selfdir + 'test.sd'))
    start
    feed_docs

    assert_queries
    unless is_streaming
      # Same results from the disk index
      vespa.search['search'].first.trigger_flush
      assert_queries
    end
  end

  def test_labeled_feature_validation
    @params = { :search_type => 'INDEXED' }
    set_description('Test that invalid arguments to the labeled rank feature fail deployment')
    # Checked by the config model when resolving the ranking expression types
    assert_deploy_failure('label_and_parts', /Arguments 'label' and 'label\.N' of labeled\(.*\) cannot be combined/)
    assert_deploy_failure('missing_part', /Argument 'label\.2' of labeled\(.*\) requires 'label\.1'/)
    assert_deploy_failure('bm25_wrappers', /The 'bm25' variant of labeled\(.*\) has no scores for field '-'/)
    # Only checked by the backend when verifying the rank setup
    assert_deploy_failure('attribute_field', /Field 'tags' is not an index field/)
  end

  def assert_deploy_failure(name, error)
    exception = assert_raise(ExecuteError) do
      deploy_app(SearchApp.new.sd(selfdir + "invalid/#{name}/test.sd"))
    end
    assert_match(error, exception.output)
  end

  def feed_docs
    docs = DOCS.each_with_index.map do |fields, doc|
      { 'put' => doc_id(doc),
        'fields' => { 'content' => fields['content'][0], 'contenta' => fields['contenta'], 'tags' => fields['tags'],
                      'coordinates' => { 'values' => fields['coordinates'] },
                      'categories' => { 'cells' => fields['categories'].map { |c, v| { 'address' => { 'category' => c }, 'value' => v } } },
                      'interests' => fields['interests'],
                      'manual_zcurve' => fields['manual_zcurve'][0].to_i,
                      'persons' => fields['persons'].map { |name, year| { 'name' => name, 'year' => year } },
                      'attributes' => fields['attributes'],
                      'location' => { 'lat' => fields['latitude'], 'lng' => LONGITUDE } } }
    end
    file = dirs.tmpdir + 'docs.json'
    File.write(file, JSON.pretty_generate(docs))
    feed_and_wait_for_docs('test', DOCS.size, :file => file)
  end

  def doc_id(doc)
    "id:test:test::#{doc}"
  end

  def assert_queries
    no_labels = [Term.new('content', 'a', nil)]
    assert_default_profile(no_labels)

    # Labels on terms in both index fields: x is carried by two terms in content and one in contenta,
    # y by a term matching only some documents, and one term has no label
    labeled_terms = [Term.new('content', 'a', 'x'),
                     Term.new('content', 'b', 'x'),
                     Term.new('contenta', 'a', 'x'),
                     Term.new('content', 'd', 'y'),
                     Term.new('contenta', 'b', nil)]
    assert_default_profile(labeled_terms)
    assert_tuned_profile(labeled_terms)

    # Labels split on ',' for label.N, with whitespace removed. A label with more parts than used is
    # truncated, and one with fewer parts is disregarded (here 'single' gives no cell for label.2)
    split_labels = [Term.new('content', 'a', 'c1, v1'),
                    Term.new('contenta', 'd', 'c1,v2'),
                    Term.new('content', 'b', 'c2,v1,extra'),
                    Term.new('contenta', 'a', 'single')]
    assert_default_profile(split_labels)
    assert_weighted_profile(split_labels)

    # sameElement searching an array of struct: the item variant has the matching elements (with
    # elements: as element ids), the bm25 variant nothing. The one with label se2 matches no element.
    labeled_same_elements = [SameElement.new('john', 1980, 'se'), SameElement.new('jane', 1985, 'se'),
                             SameElement.new('bob', 1990, 'se2'), Term.new('content', 'd', 'x')]
    assert_default_profile(labeled_same_elements)
    # An unlabeled sameElement only counts in elementwise(matches(persons))
    assert_default_profile([SameElement.new('john', 1980, 'se'), SameElement.new('jane', 1990, nil)])

    # mapMatch and map access are sent to the backend as a sameElement over the map field, and carry no label:
    # like an unlabeled sameElement, they only count in elementwise(matches(attributes)). Document 1 has key
    # color and value red, but in different entries, so mapMatch(color, red) does not match it. A labeled
    # sameElement over the map field has the matching entries.
    assert_default_profile([MapEntry.new(:map_match, 'color', 'red', nil)])
    assert_default_profile([MapEntry.new(:map_match, 'color', 'red', nil), MapEntry.new(:map_access, 'size', 'large', nil),
                            MapEntry.new(:same_element, 'shade', 'red', 'me'), Term.new('content', 'd', 'x')])

    # A labeled term searching an attribute: the item variant has it, the bm25 variant does not
    attribute = [Term.new('tags', 'red', 't'),
                 Term.new('content', 'e', 'x')]
    assert_default_profile(attribute)

    # An ordinary field whose name ends like the zcurve attribute of a position field keeps its name, also
    # together with a geoLocation (whose position field is named without the suffix)
    manual = Term.new('manual_zcurve', '5', 'm')
    assert_default_profile([manual])
    assert_default_profile([manual, RawScoreOperator.new(:geo, 'geo')])

    # A labeled nearestNeighbor searching a tensor attribute: the item variant gives its raw score (the
    # closeness) in field coordinates, the bm25 variant nothing. With a distance threshold it only matches
    # documents 0 and 1.
    nn_params = [['input.query(q)', '[' + QUERY_VECTOR.join(',') + ']']]
    assert_default_profile([NearestNeighbor.new('nn', nil)], [], nn_params)
    assert_default_profile([NearestNeighbor.new('near', 2.0), Term.new('content', 'd', 'x')], [], nn_params)

    # A labeled sparseTensorWand searching a sparse tensor attribute: the item variant gives its raw
    # score (the dot product) in field categories, the bm25 variant nothing. With a score threshold it
    # only matches document 0.
    stw_params = [['input.query(qc)', '{' + QUERY_CATEGORIES.map { |c, v| "#{c}:#{v}" }.join(',') + '}']]
    assert_default_profile([SparseTensorWand.new('stw', nil)], [], stw_params)
    assert_default_profile([SparseTensorWand.new('cats', 2.0), Term.new('content', 'b', 'x')], [], stw_params)

    # The other operators giving a raw score, alone and together with a plain term
    operators = [RawScoreOperator.new(:dot_product, 'dp'), RawScoreOperator.new(:wand, 'w'),
                 RawScoreOperator.new(:sparse_dot_product, 'sdp'), RawScoreOperator.new(:geo, 'geo')]
    operators.each { |operator| assert_default_profile([operator]) }
    assert_default_profile(operators + [Term.new('content', 'e', 'x')])

    # labeled() wrappers in rank(): they give their score when the wrapped item matches, are in field "-"
    # and element "0", and are disregarded by the bm25 variant and when a field other than "-" is given.
    # The one with label x shares its cell with the term labeled x when there is no fields dimension: 1 + 0.5
    recall = [Term.new('content', 'b', 'x')]
    wrappers = [Wrapper.new(Term.new('contenta', 'd', nil), 'boost', 2.5),
                Wrapper.new(Term.new('content', 'zzz', nil), 'miss', 3.0),
                Wrapper.new(Term.new('content', 'a', nil), 'x', 0.5)]
    assert_default_profile(recall, wrappers)
    assert_boost_profile(recall, wrappers)
  end

  # Checks all the match features of the default profile, and the first phase score summing the bm25 scores
  def assert_default_profile(recall, rank_items = [], params = [])
    items = recall + rank_items
    sum_feature = Feature.new('bm25', 'label' => 'l')
    run_query(recall, rank_items, 'default', params).each do |doc, hit|
      mf = hit.field['matchfeatures']
      default_features.each do |feature|
        assert_tensor_feature(expected_cells(feature, items, doc), mf, feature.name, feature.type, feature.dims, doc)
      end
      RAW_SCORE_LABELS.each do |label|
        assert_features({ "itemRawScore(#{label})" => expected_raw_score(label, items, doc) }, mf, EPS)
      end
      assert_equal(default_features.size + RAW_SCORE_LABELS.size, mf.size, "Unexpected match features: #{mf.keys}")
      assert_relevancy_of(expected_cells(sum_feature, items, doc).values.sum, hit, doc)
    end
    assert_legacy_profile(recall, rank_items, params)
  end

  # Compares labeled() with the older features it can emulate: bm25_for_labels(F) and elementwise(bm25(F)).
  # Both are checked against the model, and when every term searching F carries a label, the elementwise
  # feature is also compared directly with its emulation (a reduce over the labels).
  def assert_legacy_profile(recall, rank_items = [], params = [])
    items = recall + rank_items
    run_query(recall, rank_items, 'legacy', params).each do |doc, hit|
      mf = hit.field['matchfeatures']
      INDEX_FIELDS.each do |field|
        for_labels = Feature.new('bm25', 'field' => field, 'label' => 'label')
        exp_cells = expected_cells(for_labels, items, doc)
        assert_tensor_feature(exp_cells, mf, "bm25_for_labels(#{field})", for_labels.type, ['label'], doc)
        assert_tensor_feature(exp_cells, mf, for_labels.name, for_labels.type, ['label'], doc)

        per_element = Feature.new('bm25', 'field' => field, 'elements' => 'x', 'label' => 'l')
        emulated = sum_over_labels(expected_cells(per_element, items, doc))
        assert_tensor_feature(emulated, mf, "labeled_elementwise_#{field}", 'tensor<float>(x{})', ['x'], doc)
        # elementwise(bm25(F)) scores all the terms searching F, as if they all had the same label
        all_terms = searched_terms(items).map { |term| Term.new(term.field, term.word, 'all') }
        exp_elementwise = sum_over_labels(expected_cells(per_element, all_terms, doc))
        elementwise = "elementwise(bm25(#{field}),x,float)"
        assert_tensor_feature(exp_elementwise, mf, elementwise, 'tensor<float>(x{})', ['x'], doc)
        if searched_terms(items).select { |term| term.field == field }.all? { |term| !term.label.nil? }
          assert_same_cells(mf, elementwise, "labeled_elementwise_#{field}", doc)
        end
      end

      # matches_for_labels(F) has a cell (with value 1) for each label of the matching items searching F, and
      # matches_for_labels for those searching any field (also labeled() wrappers, which search no field):
      # the same cells as labeled(item, ...), whose values may be other than 1, so only the cells are compared
      [nil, 'content', 'contenta', 'tags', 'persons', 'attributes'].each do |field|
        args = field.nil? ? { 'label' => 'label' } : { 'field' => field, 'label' => 'label' }
        labeled = Feature.new('item', args)
        exp_cells = expected_cells(labeled, items, doc)
        assert_tensor_feature(exp_cells, mf, labeled.name, labeled.type, ['label'], doc)
        for_labels = field.nil? ? 'matches_for_labels' : "matches_for_labels(#{field})"
        assert_tensor_feature(exp_cells.transform_values { 1.0 }, mf, for_labels, 'tensor<float>(label{})', ['label'], doc)
        assert_same_cells(mf, for_labels, labeled.name, doc, false)
      end

      # elementwise(matches(F)) has a cell (with value 1) for each element matched by a sameElement searching F
      # (also a mapMatch or map access, which are sent as one), as if they all had the same label
      ['persons', 'attributes'].each do |field|
        per_element = Feature.new('item', 'field' => field, 'elements' => 'x', 'label' => 'l')
        same_elements = items.select { |item| element_occurrences(item, doc) && item.field == field }
        all_same_elements = same_elements.map { |item| item.dup.tap { |copy| copy.label = 'all' } }
        exp_elementwise = sum_over_labels(expected_cells(per_element, all_same_elements, doc)).transform_values { 1.0 }
        elementwise = "elementwise(matches(#{field}),x,float)"
        assert_tensor_feature(exp_elementwise, mf, elementwise, 'tensor<float>(x{})', ['x'], doc)
        emulated = max_over_labels(expected_cells(per_element, items, doc))
        labeled_elementwise = "labeled_elementwise_matches_#{field}"
        assert_tensor_feature(emulated, mf, labeled_elementwise, 'tensor<float>(x{})', ['x'], doc)
        if same_elements.all? { |item| !item.label.nil? }
          assert_same_cells(mf, elementwise, labeled_elementwise, doc, false)
        end
      end
    end
  end

  # The cells of a tensor with an 'l' dimension, with the max over the labels in it
  def max_over_labels(cells)
    result = {}
    cells.each do |address, value|
      key = address.reject { |dim, _| dim == 'l' }
      result[key] = [result.fetch(key, value), value].max
    end
    result
  end

  # Asserts that the features _name_ and _other_name_ (both tensors with a single mapped dimension) have
  # the same cells, also with the same values unless _compare_values_ is false
  def assert_same_cells(features, name, other_name, doc, compare_values = true)
    cells = features[name]['cells']
    other_cells = features[other_name]['cells']
    puts "assert_same_cells (document #{doc}): #{name}: #{cells}, #{other_name}: #{other_cells}"
    assert_equal(cells.keys.sort, other_cells.keys.sort, "Cells of #{name} and #{other_name} for document #{doc}")
    return unless compare_values
    cells.each do |label, value|
      assert_approx(value, other_cells[label], EPS,
                    "Cell #{label} of #{name} and #{other_name} for document #{doc}: #{value} vs #{other_cells[label]}")
    end
  end

  # The terms (also those in labeled() wrappers) among the query _items_
  def searched_terms(items)
    items.flat_map do |item|
      if item.is_a?(Wrapper)
        searched_terms([item.child])
      else
        item.is_a?(Term) ? [item] : []
      end
    end
  end

  # The cells of a tensor with an 'l' dimension, summed over the labels in it
  def sum_over_labels(cells)
    result = Hash.new(0.0)
    cells.each { |address, value| result[address.reject { |dim, _| dim == 'l' }] += value }
    result
  end

  # The bm25 scores with the k1 and b of bm25(content)
  def assert_tuned_profile(recall)
    feature = Feature.new('bm25', 'label' => 'l', 'field' => 'content')
    run_query(recall, [], 'tuned').each do |doc, hit|
      exp_cells = expected_cells(feature, recall, doc, TUNED_BM25)
      assert_tensor_feature(exp_cells, hit.field['matchfeatures'], feature.name, feature.type, feature.dims, doc)
      assert_relevancy_of(exp_cells.values.sum, hit, doc)
    end
  end

  # A function reducing over the label.2 dimension, multiplied with a query tensor in the first phase
  def assert_weighted_profile(recall)
    feature = Feature.new('bm25', 'label.1' => 'clause', 'label.2' => 'variant')
    weights = '{' + CLAUSE_WEIGHTS.map { |c, w| "#{c}:#{w}" }.join(',') + '}'
    run_query(recall, [], 'weighted', [['input.query(clause_weight)', weights]]).each do |doc, hit|
      clause_scores = Hash.new(0.0)
      expected_cells(feature, recall, doc).each do |address, score|
        clause_scores[{ 'clause' => address['clause'] }] += score
      end
      assert_tensor_feature(clause_scores, hit.field['matchfeatures'], 'clause_scores', 'tensor<float>(clause{})', ['clause'], doc)
      exp_score = clause_scores.sum { |address, score| CLAUSE_WEIGHTS.fetch(address['clause'], 0.0) * score }
      assert_relevancy_of(exp_score, hit, doc)
    end
  end

  # The first phase score is the cell of the 'boost' label
  def assert_boost_profile(recall, rank_items)
    feature = Feature.new('item', 'label' => 'l', 'celltype' => 'double')
    run_query(recall, rank_items, 'boost').each do |doc, hit|
      exp_score = expected_cells(feature, recall + rank_items, doc).fetch({ 'l' => 'boost' }, 0.0)
      assert_relevancy_of(exp_score, hit, doc)
    end
  end

  # Runs a query matching the documents matched by any of the _recall_ items, with the _rank_items_ only
  # used for ranking. Returns the hits by document number.
  def run_query(recall, rank_items, ranking, params = [])
    where = recall.map { |item| yql(item) }.join(' or ')
    where = "rank(#{where}, #{rank_items.map { |item| yql(item) }.join(', ')})" unless rank_items.empty?
    query = "select * from sources * where #{where}"
    puts "Query (ranking #{ranking}): #{query}"
    result = search(URI.encode_www_form([['yql', query], ['ranking', ranking], ['hits', '10']] + params))
    assert_nil(result.errorlist, "Query returned errors: #{result.errorlist}")
    exp_docs = DOCS.size.times.select { |doc| recall.any? { |item| matches?(item, doc) } }
    assert_hitcount(result, exp_docs.size)
    hits = result.hit.map { |hit| [hit.field['documentid'].split(':')[4].to_i, hit] }.to_h
    assert_equal(exp_docs, hits.keys.sort)
    hits.each { |doc, hit| record_map_order(doc, hit.field['attributes']) }
    hits
  end

  # The entries of a map field are kept in a hash map when fed, so their order in the backend, which gives the
  # element ids, is not that of DOCS. It is the order in the summary, which is recorded here for the model.
  def record_map_order(doc, summary)
    keys = summary.is_a?(Hash) ? summary.keys : summary.map { |entry| entry['key'] }
    assert_equal(DOCS[doc]['attributes'].keys.sort, keys.sort, "Keys of attributes in document #{doc}")
    @map_order ||= {}
    @map_order[doc] = keys
  end

  # Annotated operator calls are put in parentheses, as YQL needs them after 'or'
  def yql(item)
    return "labeled(#{yql(item.child)}, \"#{item.label}\", #{item.score})" if item.is_a?(Wrapper)
    if item.is_a?(NearestNeighbor)
      annotations = ["label: \"#{item.label}\"", "targetHits: #{DOCS.size + 7}"]
      annotations.push("distanceThreshold: #{item.threshold}") unless item.threshold.nil?
      return "({#{annotations.join(', ')}}nearestNeighbor(#{item.field}, q))"
    end
    if item.is_a?(RawScoreOperator)
      annotations = ["label: \"#{item.label}\""]
      annotations.push("targetHits: #{DOCS.size + 7}") if item.kind == :wand
      operator = case item.kind
                 when :dot_product then "dotProduct(#{item.field}, #{yql_weights(DOT_PRODUCT_WEIGHTS)})"
                 when :wand then "wand(#{item.field}, #{yql_weights(WAND_WEIGHTS)})"
                 when :sparse_dot_product then "sparseTensorDotProduct(#{item.field}, #{yql_weights(SPARSE_DOT_PRODUCT_WEIGHTS)})"
                 when :geo then "geoLocation(#{item.field}, #{GEO_LATITUDE}, #{LONGITUDE}, \"#{GEO_RADIUS_KM} km\")"
                 end
      return "({#{annotations.join(', ')}}#{operator})"
    end
    if item.is_a?(SameElement)
      same_element = "sameElement(name contains \"#{item.name}\", year = #{item.year})"
      same_element = "({label: \"#{item.label}\"}#{same_element})" unless item.label.nil?
      return "#{item.field} contains #{same_element}"
    end
    if item.is_a?(MapEntry)
      key = "key contains \"#{item.key}\""
      value = "value contains \"#{item.value}\""
      case item.kind
      when :map_match then return "#{item.field} contains mapMatch(#{key}, #{value})"
      when :map_access then return "#{item.field}{\"#{item.key}\"} contains \"#{item.value}\""
      end
      same_element = "sameElement(#{key}, #{value})"
      same_element = "({label: \"#{item.label}\"}#{same_element})" unless item.label.nil?
      return "#{item.field} contains #{same_element}"
    end
    if item.is_a?(SparseTensorWand)
      annotations = ["label: \"#{item.label}\"", "targetHits: #{DOCS.size + 7}"]
      annotations.push("scoreThreshold: #{item.threshold}") unless item.threshold.nil?
      return "({#{annotations.join(', ')}}sparseTensorWand(#{item.field}, qc))"
    end
    annotations = []
    annotations.push("label: \"#{item.label}\"") unless item.label.nil?
    if INDEX_FIELDS.include?(item.field)
      # Gives the same idf in indexed and streaming search
      annotations.push("documentFrequency: {frequency: #{[document_frequency(item), 1].max}, count: #{DOCS.size}}")
    end
    annotation = annotations.empty? ? '' : "{#{annotations.join(', ')}}"
    "#{item.field} contains (#{annotation}\"#{item.word}\")"
  end

  def assert_relevancy_of(exp_score, hit, doc)
    score = hit.field['relevancy'].to_f
    assert_approx(exp_score, score, EPS, "Expected relevancy #{exp_score} for document #{doc}, but was #{score}")
  end

  # Asserts that the tensor feature _name_ has type _type_ and exactly the cells in _exp_cells_ (address => value)
  def assert_tensor_feature(exp_cells, features, name, type, dims, doc)
    puts "assert_tensor_feature (document #{doc}): #{name}: #{exp_cells}"
    assert(features.has_key?(name), "Missing feature '#{name}' for document #{doc}")
    feature = features[name]
    assert_equal(type, feature['type'], "Type of feature '#{name}' for document #{doc}")
    cells = feature['cells']
    act_cells = if cells.is_a?(Hash)
                  # short form of a tensor with a single mapped dimension
                  cells.map { |label, value| [{ dims[0] => label }, value] }.to_h
                else
                  cells.map { |cell| [cell['address'], cell['value']] }.to_h
                end
    exp = exp_cells.map { |address, value| [address_string(address), value] }.to_h
    act = act_cells.map { |address, value| [address_string(address), value] }.to_h
    assert_equal(exp.keys.sort, act.keys.sort, "Cells of feature '#{name}' for document #{doc}: #{act}")
    exp.each do |address, value|
      assert_approx(value, act[address], EPS,
                    "Feature '#{name}' for document #{doc}, cell #{address}: expected #{value}, was #{act[address]}")
    end
  end

  def address_string(address)
    '{' + address.sort.map { |dim, label| "#{dim}:#{label}" }.join(',') + '}'
  end

  # The model of the documents and the feature

  # Per element of persons: 1 if _same_element_ matches it, otherwise 0
  def same_element_occurrences(same_element, doc)
    DOCS[doc]['persons'].map { |name, year| (name == same_element.name && year == same_element.year) ? 1 : 0 }
  end

  # Per entry of attributes, in the order of the backend (see record_map_order): 1 if _entry_ matches it, otherwise 0
  def map_entry_occurrences(entry, doc)
    entries = DOCS[doc]['attributes']
    keys = (@map_order || {}).fetch(doc, entries.keys)
    keys.map { |key| (key == entry.key && entries[key] == entry.value) ? 1 : 0 }
  end

  # Per element: 1 if the sameElement-like _item_ matches it, otherwise 0; nil for other items
  def element_occurrences(item, doc)
    return same_element_occurrences(item, doc) if item.is_a?(SameElement)
    return map_entry_occurrences(item, doc) if item.is_a?(MapEntry)
    nil
  end

  def occurrences(doc, field, word)
    DOCS[doc][field].map { |element| element.split.count(word) }
  end

  def element_lengths(doc, field)
    DOCS[doc][field].map { |element| element.split.size }
  end

  def matches?(item, doc)
    return matches?(item.child, doc) if item.is_a?(Wrapper)
    return item.threshold.nil? || distance(doc) <= item.threshold if item.is_a?(NearestNeighbor)
    return dot_product(doc) > (item.threshold || 0.0) if item.is_a?(SparseTensorWand)
    return !operator_raw_score(item, doc).nil? if item.is_a?(RawScoreOperator)
    return element_occurrences(item, doc).sum > 0 if item.is_a?(SameElement) || item.is_a?(MapEntry)
    if INDEX_FIELDS.include?(item.field)
      occurrences(doc, item.field, item.word).sum > 0
    else
      DOCS[doc][item.field].include?(item.word)
    end
  end

  def distance(doc)
    Math.sqrt(DOCS[doc]['coordinates'].zip(QUERY_VECTOR).sum { |x, y| (x - y) ** 2 })
  end

  # itemRawScore(_label_): the closeness of a matching nearestNeighbor item (euclidean distance), and the dot
  # product of a matching sparseTensorWand item; 0 when the item with the label does not match.
  def expected_raw_score(label, items, doc)
    items.select { |item| item.label == label && matches?(item, doc) }.sum do |item|
      case item
      when NearestNeighbor then 1.0 / (1.0 + distance(doc))
      when SparseTensorWand then dot_product(doc)
      when RawScoreOperator then operator_raw_score(item, doc)
      else raise "No raw score expected for #{item}"
      end
    end
  end

  # The raw score of _operator_ for _doc_, or nil if it does not match
  def operator_raw_score(operator, doc)
    weights = DOCS[doc]['interests']
    case operator.kind
    when :dot_product, :wand
      query = (operator.kind == :dot_product) ? DOT_PRODUCT_WEIGHTS : WAND_WEIGHTS
      common = query.keys & weights.keys
      common.empty? ? nil : common.sum { |token| query[token] * weights[token] }.to_f
    when :sparse_dot_product
      common = SPARSE_DOT_PRODUCT_WEIGHTS.keys & DOCS[doc]['categories'].keys
      common.empty? ? nil : common.sum { |c| SPARSE_DOT_PRODUCT_WEIGHTS[c] * DOCS[doc]['categories'][c] }
    when :geo
      km = ((DOCS[doc]['latitude'] - GEO_LATITUDE) * 1e6).round.abs * MICRODEGREES_TO_KM
      km <= GEO_RADIUS_KM ? 1.0 / (1.0 + km) : nil
    end
  end

  # Whether matching _item_ sets a raw score (instead of positions)
  def raw_score?(item)
    item.is_a?(NearestNeighbor) || item.is_a?(SparseTensorWand) || item.is_a?(RawScoreOperator)
  end

  def yql_weights(weights)
    '{' + weights.map { |key, weight| "\"#{key}\": #{weight}" }.join(', ') + '}'
  end

  def dot_product(doc)
    DOCS[doc]['categories'].sum { |category, value| value * QUERY_CATEGORIES.fetch(category, 0.0) }
  end

  def document_frequency(term)
    DOCS.size.times.count { |doc| matches?(term, doc) }
  end

  def idf(term)
    n = document_frequency(term)
    Math.log(1 + (DOCS.size - n + 0.5) / (n + 0.5))
  end

  def bm25(num_occs, length, avg_length, idf, params)
    k1 = params['k1']
    b = params['b']
    idf * num_occs * (k1 + 1) / (num_occs + k1 * (1 - b + b * length / avg_length))
  end

  # The address of the label dimension(s), or nil if the label has too few parts
  def label_address(feature, label)
    part_dims = feature.label_part_dims
    return { feature.args['label'] => label } if part_dims.nil?
    parts = label.split(',', -1).map(&:strip)
    return nil if parts.size < part_dims.size
    part_dims.each_with_index.map { |dim, i| [dim, parts[i]] }.to_h
  end

  # The cells (address => value) of _feature_ for document _doc_ with the query _items_
  def expected_cells(feature, items, doc, bm25_params = DEFAULT_BM25)
    args = feature.args
    cells = Hash.new(0.0)
    matched = {}
    items.each do |item|
      next if item.label.nil?
      address = label_address(feature, item.label)
      next if address.nil?
      if item.is_a?(Wrapper)
        # A wrapper searches no field of its own: it has field '-', and is disregarded by the bm25 variant
        next if (args.include?('field') && args['field'] != '-') || feature.variant == 'bm25' || !matches?(item, doc)
        address[args['fields']] = '-' if args.include?('fields')
        address[args['elements']] = '0' if args.include?('elements')
        cells[address] += item.score
        next
      end
      next if args.include?('field') && args['field'] != item.field
      next unless matches?(item, doc)
      address[args['fields']] = item.field if args.include?('fields')
      occs = INDEX_FIELDS.include?(item.field) ? occurrences(doc, item.field, item.word) : nil
      # A sameElement has one position per matching element (and no bm25 score, as there is no index)
      occs = element_occurrences(item, doc) if item.is_a?(SameElement) || item.is_a?(MapEntry)
      if feature.variant == 'item' && raw_score?(item)
        # An item setting a raw score gives it (summed), in element "0"
        address[args['elements']] = '0' if args.include?('elements')
        cells[address] += expected_raw_score(item.label, [item], doc)
      elsif feature.variant == 'item'
        # A matching term without a raw score counts 1, however many terms with the same address match
        if args.include?('elements') && !occs.nil?
          occs.each_with_index do |n, element|
            matched[address.merge(args['elements'] => element.to_s)] = true if n > 0
          end
        elsif args.include?('elements')
          # no position data: element "0"
          matched[address.merge(args['elements'] => '0')] = true
        else
          matched[address] = true
        end
      elsif !occs.nil? && INDEX_FIELDS.include?(item.field)
        lengths = element_lengths(doc, item.field)
        if args.include?('elements')
          occs.each_with_index do |n, element|
            next if n == 0
            cells[address.merge(args['elements'] => element.to_s)] +=
              bm25(n, lengths[element], AVG_ELEMENT_LENGTH[item.field], idf(item), bm25_params)
          end
        else
          cells[address] += bm25(occs.sum, lengths.sum, AVG_FIELD_LENGTH[item.field], idf(item), bm25_params)
        end
      end
    end
    matched.each_key { |address| cells[address] += 1.0 }
    cells
  end

end
