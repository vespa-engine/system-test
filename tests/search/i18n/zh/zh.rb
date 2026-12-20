# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class Zh < IndexedOnlySearchTest

  def setup
    set_owner("bratseth")
    set_description("Test of Chinese indexing")
    app = SearchApp.new.sd(selfdir+"cjk.sd")
    container = Container.new('container').search(Searching.new)
                  .docproc(DocumentProcessing.new)
                  .documentapi(ContainerDocumentApi.new)
                  .config(ConfigOverride.new('ai.vespa.opennlp.open-nlp').
                          add('cjk', 'true').
                          add('createCjkGrams', 'true'))
    app.container(container)
    deploy_app(app)
    start
  end

  def test_zh_hans
    feed_and_wait_for_docs("cjk", 33, :file => selfdir+"../cjk.30.json")
    wait_for_hitcount("query=sddocname:cjk", 33)

    puts "Query: One term queries, chinese"
    assert_hitcount("query=%E5%88%A4&language=zh-hans", 0)
    assert_hitcount("query=%E4%BB%98%E5%87%BA&language=zh-hans", 1)

    puts "Query: Multiple term queries, chinese"
    assert_hitcount("query=%E6%B0%94%E5%B0%BD%E6%8F%90%E5%8F%96&type=all&language=zh-hans", 1)
    assert_hitcount("query=%E5%9B%B4%E6%A3%8B%E6%B2%A1%E6%9C%89%E7%87%95&type=all&language=zh-hans", 0)
    assert_hitcount("query=%E6%B0%94%E5%B0%BD%E6%8F%90%E5%8F%96&language=zh-hans", 1)
    assert_hitcount("query=%E5%9B%B4%E6%A3%8B%E6%B2%A1%E6%9C%89%E7%87%95&language=zh-hans", 6)
  end

  def teardown
    stop
  end

end
