# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class Ko < IndexedOnlySearchTest
  def setup
    set_owner("hmusum")
    set_description("Test of Korean indexing")
    deploy_app(SearchApp.new.sd(selfdir+"cjk.sd"))
    start
  end

  def test_cjk
    feed_and_wait_for_docs("cjk", 33, :file => selfdir+"../cjk.30.json")
    wait_for_hitcount("query=sddocname:cjk", 33)

    puts "Query: One term queries, korean"
    assert_hitcount("query=%EC%9D%B4%EB%AF%B8&language=ko", 1)
    assert_hitcount("query=%EC%88%98%EC%9D%98&language=ko&type=all", 0) # Should match, but no Korean segmentation in OpenNLP
    assert_hitcount("query=%EC%88%98%EC%9D%98&language=ko", 0) # Should match 6, but no Korean segmentation in OpenNLP
    assert_hitcount("query=%EC%A0%9C%EC%A0%95&language=ko", 0) # Should match, but no Korean segmentation in OpenNLP

    puts "Query: Two term queries, korean"
    assert_hitcount("query=%EC%97%AC%EA%B8%B0%EC%84%9C%EB%8A%94&language=ko", 1)
    assert_hitcount("query=%EA%B8%B0%EB%AC%BC%EB%A7%88%EB%8B%A4+%ED%96%89%EB%A7%88%EC%9D%98+%EB%B2%94%EC%9C%84%EA%B0%80+%EC%A0%9C%ED%95%9C%EB%90%98%EC%96%B4&language=ko&type=all", 1)
    assert_hitcount("query=%EA%B8%B0%EB%AC%BC%EB%A7%88%EB%8B%A4+%ED%96%89%EB%A7%88%EC%9D%98+%EB%B2%94%EC%9C%84%EA%B0%80+%EC%A0%9C%ED%95%9C%EB%90%98%EC%96%B4&language=ko", 1) # Should match 6, but no Korean segmentation in OpenNLP
  end

  def teardown
    stop
  end

end
