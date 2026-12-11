# Copyright Vespa.ai. All rights reserved.

require_relative 'ecommerce_hybrid_search_os_base'
require 'json'

class EcommerceHybridSearchOSForceMerge1Test < EcommerceHybridSearchOSTestBase

  def setup
    super
    set_owner("hmusum")
  end

  def test_hybrid_search
    set_description("Test performance of hybrid search on OpenSearch using an E-commerce dataset (feeding, force merge to 1 segment, queries)")
    return if should_skip?
    @node = vespa.nodeproxies.values.first
    prepare_es_app

    es_feed(feed_file_name, get_num_docs, @feed_threads, "feed", true)
    benchmark_force_merge(get_num_docs, 1)
    dump_jvm_stats
    benchmark_queries("after_merge", false, [1, 16, 64])
    benchmark_queries("after_merge", true, [1, 16, 64])

    write_performance_results_to_json_file
  end

  def teardown
    stop_es unless should_skip?
    super
  end

end
