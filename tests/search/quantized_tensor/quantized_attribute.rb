# Copyright Vespa.ai. All rights reserved.
require 'search_test'
require 'schema_template_utils'

class QuantizedAttributeTest < SearchTest

  include SchemaTemplateUtils

  def setup
    set_owner('vekterli')
  end

  def teardown
    stop
  end

  def deploy_app_and_converge(app)
    deploy_output = deploy_app(app)
    # We have to wait for the container to get updated config, or it will not
    # use the correct query tensor encoding when querying the backend.
    wait_for_application(vespa.container.values.first, deploy_output)
    wait_for_reconfig(get_generation(deploy_output).to_i, 600, false)
  end

  def test_can_add_and_remove_attribute_aspect_with_quantization
    set_description('Test that adding a quantized attribute aspect populates tensors from ' +
                    'the document store, and that removing a quantized tensor attribute does ' +
                    '_not_ repopulate the document store from the attribute.')
    sd_file = selfdir + 'single/test.sd'
    # It's not currently possible to go from a non-quantized attribute to a quantized
    # attribute, so we test the transition from a _regular_ field directly to a
    # quantized attribute. This will require a restart for repopulation.
    deploy_app(SearchApp.new.sd(templated_schema(sd_file, sd_no_attribute)))
    start
    feed_and_wait_for_docs('test', 2, :file => selfdir + 'docs.json')

    # Now add some exciting quantized attribute-ness!
    deploy_app_and_converge(SearchApp.new.sd(templated_schema(sd_file, sd_with_quantized_attribute)))
    restart_search_node(wait_until_docs_searchable: true)

    attr_config = get_tensor_attr_stats('test', 'my_vector_f32')['config']
    assert_equal('tensor<float>(x[2])', attr_config['unquantized_type'])
    assert_equal('tensor<int8>(x[5])', attr_config['type']) # f32 scale + 2x 4bit quants
    assert_equal({'bits' => 4, 'mode'=> 'InnerProduct'}, attr_config['quantization'])

    # Document summaries from quantized tensors are their _dequantized_ representations.
    result = get_doc_doc1_search_result
    puts result
    # Testing the actual dequantized representation technically binds us to the exact seed used
    # for random rotations, but it's fine to have at least one test that breaks if this changes.
    assert_arrays_approx_equal(doc0_expected_q4_tensor, docsum_tensor_from_result(result, 0), 0.0001)
    assert_arrays_approx_equal(doc1_expected_q4_tensor, docsum_tensor_from_result(result, 1), 0.0001)

    # Remove the attribute aspect entirely.
    # The document store shall _not_ have been repopulated from the removed attribute
    deploy_app_and_converge(SearchApp.new.sd(templated_schema(sd_file, sd_no_attribute)))
    restart_search_node
    assert_equal([5.0, 11.0], get_document_tensor('id:test:test::0'))
    assert_equal([2.0, 3.0], get_document_tensor('id:test:test::1'))

    # If we recreate a _non-quantized_ attribute, it shall have full precision.
    deploy_app_and_converge(SearchApp.new.sd(templated_schema(sd_file, sd_with_regular_attribute)))
    restart_search_node(wait_until_docs_searchable: true)

    result = get_doc_doc1_search_result
    puts result
    assert_equal([5.0, 11.0], docsum_tensor_from_result(result, 0))
    assert_equal([2.0, 3.0], docsum_tensor_from_result(result, 1))
  end

  def test_get_and_visit_of_quantized_tensors_fetches_originals_from_doc_store
    set_description('Test that Get and Visit of a quantized field will return the original tensor ' +
                    'from the document store, not the lossy, dequantized representation.')
    deploy_app(SearchApp.new.sd(templated_schema(selfdir + 'single/test.sd', sd_with_quantized_attribute)))
    start
    feed_and_wait_for_docs('test', 2, :file => selfdir + 'docs.json')

    # Documents retrieved via Get should not be in their quantized form
    assert_equal([5.0, 11.0], get_document_tensor('id:test:test::0'))
    assert_equal([2.0, 3.0], get_document_tensor('id:test:test::1'))

    # Same applies to documents retrieved via visiting
    visit_res = vespa.document_api_v1.visit(:cluster => 'search', :wantedDocumentCount => 2)
    id_to_tensor = visit_res['documents'].map{ |d| [d['id'], d['fields']['my_vector_f32']['values']] }.to_h
    assert_equal(2, id_to_tensor.size)
    assert_equal([5.0, 11.0], id_to_tensor['id:test:test::0'])
    assert_equal([2.0, 3.0], id_to_tensor['id:test:test::1'])
  end

  def test_concrete_and_synthetic_fields_can_have_asymmetric_cell_data_types
    set_description('Test that concrete fields and synthetic quantized fields can have ' +
                    'asymmetric cell data types.')
    deploy_app(SearchApp.new.sd(selfdir + 'synthetic/test.sd'))
    start
    feed_and_wait_for_docs('test', 2, :file => selfdir + 'docs.json')
    q_tensor_name = 'my_vector_bf16_q4'
    # Synthetic field should have the expected (un-)quantized config
    attr_config = get_tensor_attr_stats('test', q_tensor_name)['config']
    assert_equal('tensor<bfloat16>(x[2])', attr_config['unquantized_type'])
    assert_equal('tensor<int8>(x[5])', attr_config['type']) # f32 scale + 2x 4bit quants
    assert_equal({'bits' => 4, 'mode'=> 'InnerProduct'}, attr_config['quantization'])

    result = get_doc_doc1_search_result
    puts result
    assert_arrays_approx_equal(doc0_expected_q4_tensor, docsum_tensor_from_result(result, 0, q_tensor_name), 0.0001)
    assert_arrays_approx_equal(doc1_expected_q4_tensor, docsum_tensor_from_result(result, 1, q_tensor_name), 0.0001)
  end

  def sd_no_attribute
    {
      'INDEXING' => 'summary',
      'ATTRIBUTE' => '',
      'RANK_PROFILE' => ''
    }
  end

  def sd_with_quantized_attribute
    {
      'INDEXING' => 'attribute | summary',
      'ATTRIBUTE' => quantization_attribute_content,
      'RANK_PROFILE' => attribute_rank_profile_content
    }
  end

  def sd_with_regular_attribute
    {
      'INDEXING' => 'attribute | summary',
      'ATTRIBUTE' => '',
      'RANK_PROFILE' => attribute_rank_profile_content
    }
  end

  def quantization_attribute_content
    <<-END
      attribute {
        distance-metric: dotproduct
        quantization {
          bits: 4
        }
      }
    END
  end

  def attribute_rank_profile_content
    <<-END
    inputs {
      query(qvector) tensor<float>(x[2])
    }
    first-phase {
      expression {
        sum(query(qvector) * attribute(my_vector_f32))
      }
    }
    END
  end

  def search_node
    vespa.search["search"].first
  end

  def get_query(x_0, x_1)
    "query=sddocname:test&ranking.features.query(qvector)={{x:0}:#{x_0},{x:1}:#{x_1}}"
  end

  # Query that returns doc 0 as the highest ranked hit, followed by doc 1
  def doc0_doc1_query
    get_query(5, 7)
  end

  def doc0_expected_q4_tensor
    [5.62568, 10.71559]
  end

  def doc1_expected_q4_tensor
    [1.68518, 3.209876]
  end

  def restart_search_node(wait_until_docs_searchable: false)
    vespa.stop_content_node('search', 0)
    vespa.start_content_node('search', 0)
    if wait_until_docs_searchable
      wait_for_hitcount(doc0_doc1_query, 2) # Node starts up without active docs, so wait until bootstrapped
    end
  end

  def get_tensor_attr_stats(doc_type, tensor)
    uri = "/documentdb/#{doc_type}/subdb/ready/attribute/#{tensor}"
    stats = search_node.get_state_v1_custom_component(uri)
    puts "stats=#{stats}"
    stats
  end

  def get_document_tensor(doc_id)
    get_res = vespa.document_api_v1.get(doc_id)
    get_res.fields['my_vector_f32']['values']
  end

  def assert_arrays_approx_equal(expected, actual, eps)
    assert expected.is_a? Array
    assert actual.is_a? Array
    assert_equal(expected.size, actual.size)
    expected.size.times do |i|
      unless check_approx(expected[i], actual[i], eps)
        flunk("Array element at index #{i} is outside maximum allowed epsilon of #{eps}. " +
              "Expected: #{expected}, actual=#{actual}")
      end
    end
  end

  def docsum_tensor_from_result(result, hit_num, tensor = 'my_vector_f32')
    t = result.hit[hit_num].field[tensor]
    flunk("Tensor field '#{tensor}' is not present in document summary") if t.nil?
    t['values']
  end

  def get_doc_doc1_search_result
    result = search(doc0_doc1_query)
    assert_equal(2, result.hit.size)
    result
  end

end
