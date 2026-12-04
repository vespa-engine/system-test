# Copyright Vespa.ai. All rights reserved.
require 'indexed_streaming_search_test'

class SparseTensorWandTest < IndexedStreamingSearchTest

  QUERY_TENSOR = '{{x:a}:1.0,{x:b}:1.0,{x:c}:3.0}'

  # Dot product between QUERY_TENSOR and the tensor in each document (doc 6 has no tensor).
  SCORES = { 1 => 3.0, 2 => 3.0, 3 => 0.0, 4 => 4.0, 5 => 13.0, 6 => 0.0, 7 => -1.0, 8 => 3.0,
             9 => 3.0, 10 => 3.0 }
  SCORE_3_DOCS = [1, 2, 8, 9, 10]

  def setup
    set_owner("arnej")
  end

  def test_sparse_tensor_wand
    set_description("Test the sparseTensorWand query operator on sparse tensor attributes")
    # Single-threaded matching makes the heap threshold progression deterministic enough to assert on.
    # All documents are in the same group (n=1), and thus the same bucket, so that streaming search
    # scores them all in one search visitor with a single heap.
    deploy_app(SearchApp.new.sd(selfdir + "test.sd").threads_per_search(1))
    start
    # Feed serially, so that local docids (and thus the matching order in indexed search)
    # follow the order of the documents in the feed file.
    feed_and_wait_for_docs("test", 10, :file => selfdir + "docs.json",
                           :client => :vespa_feed_perf, :serial => true, :numthreads => 1)

    [ ["sv", "q"], ["sv_fast", "q"], ["svf", "qf"] ].each do |field, query_tensor|
      puts "Testing field #{field} with query(#{query_tensor})"
      assert_hits_above_threshold(field, query_tensor)
      assert_initial_score_threshold(field, query_tensor)
      assert_threshold_raised_by_heap(field, query_tensor)
    end
    assert_type_mismatch_is_rejected
  end

  def get_query(field, query_tensor, annotations = "")
    yql = "select * from sources * where {label:\"stw\"#{annotations}}sparseTensorWand(#{field}, #{query_tensor})"
    { 'yql' => yql,
      'ranking.features.query(q)' => QUERY_TENSOR,
      'ranking.features.query(qf)' => QUERY_TENSOR,
      'hits' => '20' }
  end

  # Returns the ids of the hits, and checks relevancy and summary features of each hit.
  def get_hit_ids(result, field)
    result.hit.map do |hit|
      id = hit.field['id'].to_i
      score = SCORES[id]
      assert_in_delta(score, hit.field['relevancy'].to_f, 1e-6, "relevancy of doc #{id}")
      features = hit.field['summaryfeatures']
      assert_in_delta(score, features['itemRawScore(stw)'].to_f, 1e-6, "itemRawScore(stw) of doc #{id}")
      assert_in_delta(score, features["dp_#{field}"].to_f, 1e-6, "dp_#{field} of doc #{id}")
      id
    end
  end

  def assert_hits_above_threshold(field, query_tensor)
    result = search(get_query(field, query_tensor, ",targetHits:100"))
    assert_equal(7, result.hit.size)
    ids = get_hit_ids(result, field)
    assert_equal([5, 4], ids[0, 2])
    assert_equal(SCORE_3_DOCS, ids[2, 5].sort)
  end

  def assert_initial_score_threshold(field, query_tensor)
    result = search(get_query(field, query_tensor, ",targetHits:100,scoreThreshold:3.5"))
    assert_equal([5, 4], get_hit_ids(result, field))

    # A negative threshold also gives hits for documents with no overlap. Documents with no
    # tensor at all have score 0 in indexed search, but never match in streaming search.
    result = search(get_query(field, query_tensor, ",targetHits:100,scoreThreshold:-2.0"))
    ids = get_hit_ids(result, field)
    assert_equal([5, 4], ids[0, 2])
    assert_equal(SCORE_3_DOCS, ids[2, 5].sort)
    if is_streaming
      assert_equal([3, 7], ids[7..])
    else
      assert_equal([3, 6], ids[7, 2].sort)
      assert_equal(10, ids.size)
      assert_equal(7, ids[9])
    end
  end

  def assert_threshold_raised_by_heap(field, query_tensor)
    # With targetHits 2 the threshold is raised by the scores of the hits found so far.
    # The two best documents are always hits.
    result = search(get_query(field, query_tensor, ",targetHits:2"))
    ids = get_hit_ids(result, field)
    assert_equal([5, 4], ids[0, 2])
    if is_streaming
      # The heap is adjusted after every hit, so once two hits are found the threshold
      # is at least 3. The visiting order is not known, but at most two of the documents
      # with score 3 can be hits.
      assert(ids.size <= 4, "Expected at most 4 hits, got #{ids}")
      ids[2..].each { |id| assert_equal(3.0, SCORES[id]) }
    else
      # The heap is adjusted in batches of 4 hits (DEFAULT_PARALLEL_WAND_SCORES_ADJUST_FREQUENCY).
      # Documents are matched in feed order: docs 1, 2, 4 and 5 are hits with the initial threshold,
      # then the threshold is raised to 4, and docs 8, 9 and 10 (score 3) are not hits.
      assert_equal([1, 2], ids[2..].sort)
    end
  end

  def assert_type_mismatch_is_rejected
    # query(q) is tensor(x{}) while svf is tensor<float>(x{})
    assert_query_errors(get_query("svf", "q", ",targetHits:10"),
                        ["field type tensor<float>\\(x\\{\\}\\) does not match query type tensor\\(x\\{\\}\\)"])
  end

end
