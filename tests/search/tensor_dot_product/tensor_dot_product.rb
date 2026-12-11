# Copyright Vespa.ai. All rights reserved.
require 'indexed_streaming_search_test'
require 'schema_template_utils'

class TensorDotProductTest < IndexedStreamingSearchTest

  include SchemaTemplateUtils

  def check_result(result, r1, r2, eps=0.0)
    assert_equal(2, result.hit.size)
    assert_equal(1, result.hit[0].field["id"].to_i)
    assert_in_epsilon(r1, result.hit[0].field["relevancy"].to_f, eps)
    assert_equal(0, result.hit[1].field["id"].to_i)
    assert_in_epsilon(r2, result.hit[1].field["relevancy"].to_f, eps)
  end

  def quantization_attribute_content
    <<-END
      quantization {
        bits: 4
      }
    END
  end

  def do_test_tensor_dot_product(quantized:)
    set_description("Test basic tensor dot product in ranking expression")
    sd_subs = { 'QUANTIZATION' => quantized ? quantization_attribute_content : '' }
    deploy_app(SearchApp.new.sd(templated_schema(selfdir + "test.sd", sd_subs)))
    start
    feed_and_wait_for_docs("test", 2, :file => selfdir + "docs.json")

    has_quantized_results = (quantized and not is_streaming)
    eps = has_quantized_results ? 0.02 : 0.0 # _Relative_ epsilon

    check_result(search(get_query(13,17)), 252.0, 77.0, eps)
    check_result(search(get_queryf(13,17)), 252.0, 77.0, eps)

    check_result(search(get_query(13,18)), 263.0, 80.0, eps)
    check_result(search(get_queryf(13,18)), 263.0, 80.0, eps)

    check_result(search(get_query(14,17)), 257.0, 79.0, eps)
    check_result(search(get_queryf(14,17)), 257.0, 79.0, eps)
  end

  def test_tensor_dot_product
    set_owner('toregge')
    do_test_tensor_dot_product(quantized: false)
  end

  def test_quantized_tensor_dot_product
    set_owner('vekterli')
    do_test_tensor_dot_product(quantized: true)
  end

  def get_query(x_0, x_1)
    "query=sddocname:test&ranking.features.query(qvector)={{x:0}:#{x_0},{x:1}:#{x_1}}"
  end

  def get_queryf(x_0, x_1)
    "query=sddocname:test&ranking=usefloat&ranking.features.query(qvectorf)={{x:0}:#{x_0},{x:1}:#{x_1}}"
  end

end
