# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class BoldChinese < IndexedOnlySearchTest

  def setup
    set_owner("hmusum")
    set_description("Test bolding (Highlighting of query-terms)")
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

  def check(query, res)
    assert_result(query, selfdir + res + ".json", nil, [ 'content', 'dyncontent' ])
  end

  def test_bold_chinese
    feed_and_wait_for_docs("cjk", 34, :file => selfdir+"dynteaser.32.json")

    puts "Query: chinese text"
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&language=zh-hans&type=all", "result.1")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&bolding=off&language=zh-hans&type=all", "result.2")
    check("language=zh-hans&query=%E5%8F%AF%E4%BB%A5%E6%9C%89%E7%90%86%E7%94%B1%E8%AE%A4%E4%B8%BA%E7%8E%B0%E8%A1%8C%E5%90%84%E7%A7%8D%E8%A7%84%E5%88%99%E9%83%BD%E6%9C%AA%E8%83%BD%E5%BB%BA%E7%AB%8B%E8%B5%B7%E6%9C%80%E7%BB%88%E5%B1%80%E9%9D%A2%E7%9A%84%E6%A6%82%E5%BF%B5&type=all", "result.3")

    puts "same, test caching effect"
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&language=zh-hans&type=all", "result.1")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&language=zh-hans&type=all", "result.1")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&bolding=off&language=zh-hans&type=all", "result.2")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&bolding=off&language=zh-hans&type=all", "result.2")
    check("language=zh-hans&query=%E5%8F%AF%E4%BB%A5%E6%9C%89%E7%90%86%E7%94%B1%E8%AE%A4%E4%B8%BA%E7%8E%B0%E8%A1%8C%E5%90%84%E7%A7%8D%E8%A7%84%E5%88%99%E9%83%BD%E6%9C%AA%E8%83%BD%E5%BB%BA%E7%AB%8B%E8%B5%B7%E6%9C%80%E7%BB%88%E5%B1%80%E9%9D%A2%E7%9A%84%E6%A6%82%E5%BF%B5&type=all", "result.3")
    check("language=zh-hans&query=%E5%8F%AF%E4%BB%A5%E6%9C%89%E7%90%86%E7%94%B1%E8%AE%A4%E4%B8%BA%E7%8E%B0%E8%A1%8C%E5%90%84%E7%A7%8D%E8%A7%84%E5%88%99%E9%83%BD%E6%9C%AA%E8%83%BD%E5%BB%BA%E7%AB%8B%E8%B5%B7%E6%9C%80%E7%BB%88%E5%B1%80%E9%9D%A2%E7%9A%84%E6%A6%82%E5%BF%B5&type=all", "result.3")

    puts "same, test nocache"
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&language=zh-hans&nocache&type=all", "result.1")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&language=zh-hans&nocache&type=all", "result.1")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&bolding=off&language=zh-hans&nocache&type=all", "result.2")
    check("query=%E5%9B%A0%E4%B8%BA%E6%A3%8B%E7%9B%98&bolding=off&language=zh-hans&nocache&type=all", "result.2")
    check("language=zh-hans&query=%E5%8F%AF%E4%BB%A5%E6%9C%89%E7%90%86%E7%94%B1%E8%AE%A4%E4%B8%BA%E7%8E%B0%E8%A1%8C%E5%90%84%E7%A7%8D%E8%A7%84%E5%88%99%E9%83%BD%E6%9C%AA%E8%83%BD%E5%BB%BA%E7%AB%8B%E8%B5%B7%E6%9C%80%E7%BB%88%E5%B1%80%E9%9D%A2%E7%9A%84%E6%A6%82%E5%BF%B5&nocache&type=all", "result.3")
    check("language=zh-hans&query=%E5%8F%AF%E4%BB%A5%E6%9C%89%E7%90%86%E7%94%B1%E8%AE%A4%E4%B8%BA%E7%8E%B0%E8%A1%8C%E5%90%84%E7%A7%8D%E8%A7%84%E5%88%99%E9%83%BD%E6%9C%AA%E8%83%BD%E5%BB%BA%E7%AB%8B%E8%B5%B7%E6%9C%80%E7%BB%88%E5%B1%80%E9%9D%A2%E7%9A%84%E6%A6%82%E5%BF%B5&nocache&type=all", "result.3")

  end

  def teardown
    stop
  end

end
