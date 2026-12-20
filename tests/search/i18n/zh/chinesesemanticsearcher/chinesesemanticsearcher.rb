# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class ChineseSemanticSearcher < IndexedOnlySearchTest

    def setup
      set_owner("bratseth")
      set_description("CJK test for semantics module")
      app = SearchApp.new.sd(selfdir+"cjkrule.sd").rules_dir(selfdir+"rules")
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

    def test_cjksemanticsearcher
        feed_and_wait_for_docs("cjkrule", 2, :file => selfdir+"cjkruledata.json")

        lotr_filter = /Lord/
        puts "Detail: query=Lord of the ring"
        query = "query=Lord of the ring"
        assert_result(query, selfdir+'lotr.result.json', nil, [ 'title' ])

        puts "Detail: query=lotr"
        query = "query=lotr"
        assert_result(query, selfdir+'lotr.result.json', nil, [ 'title' ])

        potato_filter = /马铃薯/
        #query with there charater format of potato
        query = "query=%E9%A9%AC%E9%93%83%E8%96%AF&language=zh-hans"
        assert_result(query, selfdir+'potato.result.json', nil, [ 'title' ])

        #query with there charater format of potato
        query = "query=%E5%9C%9F%E8%B1%86&language=zh-hans"
        assert_result(query, selfdir+'potato.result.json', nil, [ 'title' ])

    end

    def teardown
    stop
    end
end
