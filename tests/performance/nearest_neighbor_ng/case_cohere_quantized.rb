# Copyright Vespa.ai. All rights reserved.

require 'performance/nearest_neighbor_ng/ann_base'
require 'performance/nearest_neighbor_ng/dataset_cohere'

class AnnCohereQuantizedPerfTest < AnnBase
  include DatasetCohere

  def setup
    super
    set_owner('vekterli')
    @num_documents = 1_000_000
    @num_queries_for_benchmark = 1000
    @num_queries_for_recall = 100
    @results = {}
    @nnr = { 'exactField' => 'embedding_f32' }
    @perf_recording = 'proton'
  end

  def test_cohere_quantized_queries_1_bit
    do_test_cohere_quantized_queries(bits: 1)
  end

  def test_cohere_quantized_queries_2_bits
    do_test_cohere_quantized_queries(bits: 2)
  end

  def test_cohere_quantized_queries_3_bits
    do_test_cohere_quantized_queries(bits: 3)
  end

  def test_cohere_quantized_queries_4_bits
    do_test_cohere_quantized_queries(bits: 4)
  end

  def do_test_cohere_quantized_queries(bits:)
    set_description("Test performance and recall of unfiltered nearestNeighbor (exact and HNSW) " +
                    "over #{bits}-bit quantized Cohere Wikipedia embeddings (1024 dim), using " +
                    "both full precision and quantized query tensors")
    set_request_parameters({"summary" => "minimal",
                            "hits" => :target_hits,
                            "timeout" => "20s",
                            "ranking.profile" => :rank_profile})

    test_parameters = [
      {:name => 'hnsw', :approximate => true, :target_hits => 100, :explore_hits => 0, :rank_profile => 'default'},
      {:name => 'hnsw-qq', :approximate => true, :target_hits => 100, :explore_hits => 0, :rank_profile => 'quantized_query'},
      {:name => 'hnsw-qq-ef10', :approximate => true, :target_hits => 100, :explore_hits => 10, :rank_profile => 'quantized_query'},
      {:name => 'hnsw-qq-ef100', :approximate => true, :target_hits => 100, :explore_hits => 100, :rank_profile => 'quantized_query'},
      {:name => 'exact', :approximate => false, :target_hits => 100, :explore_hits => 0, :rank_profile => 'default'},
      {:name => 'exact-qq', :approximate => false, :target_hits => 100, :explore_hits => 0, :rank_profile => 'quantized_query'},
    ]

    set_label_format("%{name}-th%{target_hits}")
    setup_test('cohere_quantized', substitutions: {'QUANTIZATION_BITS' => bits})
    feed_test_documents

    run_benchmarks(test_parameters)
    print_results
  end

  def feed_test_documents
    node = vespa.adminserver
    # Although we use the `make_filtered_docs` util, we don't actually pass any parameters that will generate filters
    feed_documents("#{compile_generator("make_filtered_docs", node)} " +
                   "--vectors #{doc_vector_files(node).join(',')} --num-docs #{@num_documents} --tensor-field embedding ")
  end

  def run_benchmarks(test_parameters)
    test_parameters.each do |parameters|
      query_file = write_unfiltered_queries(parameters)
      @results[parameters] = benchmark_and_calc_recall(query_file, parameters, @num_queries_for_recall, nnr: @nnr)
    end
  end

  def print_results
    @results.each do |parameters, results|
      rows = [result_cells(results)]
      print_table(results_title(parameters), [RESULT_HEADERS], rows, [RESULT_NOTE])
    end
  end

end
