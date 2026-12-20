# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class BoldJp < IndexedOnlySearchTest

  def setup
    set_owner("hmusum")
    set_description("Test with long tokens on 100byte boundary")
    deploy_app(SearchApp.new.sd(selfdir+"simple.sd"))
    start
  end

  def test_bold_jp
    feed_and_wait_for_docs("simple", 2, :file => selfdir+"simple.docs.2.json")

    puts "Query: basic test"
    assert_result('query=test&type=all', selfdir+"q1.result", nil,
		  [ 'description', 'surl', 'title' ])

    puts "Query: japanese text"
    assert_result('query=%E9%A6%99%E5%B7%9D%E7%9C%8C%E7%94%A3&language=ja&type=all', selfdir+"q2.result", nil,
		  [ 'description', 'surl', 'title' ])

    puts "Query: japanese text, two words reverse"
    assert_hitcount('query=%E7%9C%8C%E7%94%A3+%E9%A6%99%E5%B7%9D&language=ja&type=all', 0)

    puts "Query: japanese letters"
    assert_result('query=%E9%A6%99+%E5%B7%9D+%E7%9C%8C&language=ja&type=all', selfdir+"q4.result", nil,
		  [ 'description', 'surl', 'title' ])


  end

  def teardown
    stop
  end

end
