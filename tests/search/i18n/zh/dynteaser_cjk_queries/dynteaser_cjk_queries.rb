# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class DynTeaserCjkQueries < IndexedOnlySearchTest

  def setup
    set_owner("bratseth")
    set_description("Test of dynamic teaser support when using CJK queries.")
    @debug_log_enabled = false
  end

  def compare(query, file, field)
    # run all queries twice to check caching
    assert_field(query, file, field, true)
    assert_field(query, file, field, true)
    # explicitly avoid cache
    assert_field(query + "&nocache", file, field, true)
    # then try normal again
    assert_field(query, file, field, true)
  end

  def enable_dyn_teaser_debug_logging
    vespa.search["search"].searchnode.each_value do |proton|
      proton.logctl2("searchlib.docsummary.dynamicteaserdfw", "all=on")
      proton.logctl2("juniper.sumdesc", "all=on")
    end
  end

  def test_dyn_teaser_cjk_queries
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
    enable_dyn_teaser_debug_logging if @debug_log_enabled

    feed_and_wait_for_docs("cjk", 34, :file => selfdir+"dynteaser.34.json")

    puts "Query: english"
    compare('query=time&type=all', selfdir+"time.result.json", "dyncontent")
    compare('query=time&type=all', selfdir+"time.result.json", "content2")
    compare('query=time&type=all', selfdir+"time.result.json", "content3")

    puts "Query: korean"
    compare('query=%EB%8F%8C%EB%93%A4%EC%9D%B4+%EC%9E%A5%EA%B8%B0%EB%82%98&language=ko&type=all', selfdir+"ko.result.json", "dyncontent")
    compare('query=%EB%8F%8C%EB%93%A4%EC%9D%B4+%EC%9E%A5%EA%B8%B0%EB%82%98&language=ko&type=all', selfdir+"ko.result.json", "content2")
    compare('query=%EB%8F%8C%EB%93%A4%EC%9D%B4+%EC%9E%A5%EA%B8%B0%EB%82%98&language=ko&type=all', selfdir+"ko.result.json", "content3")

    #token: %E5%9F%BA%E6%9C%AC basic
    #token: %E5%B1%80%E9%9D%A2 aspect
    #token: %E6%9C%80%E7%BB%88 finally
    #token: %E8%A7%84%E5%88%99 regular
    #token: %E9%97%AE%E9%A2%98 question

    puts "Query: simplified chinese"
    compare('query=%E5%9F%BA%E6%9C%AC+%E9%97%AE%E9%A2%98&language=zh-hans&type=all', selfdir+"cs.result.json", "dyncontent")
    compare('query=%E5%9F%BA%E6%9C%AC+%E9%97%AE%E9%A2%98&language=zh-hans&type=all', selfdir+"cs.result.json", "content2")
    compare('query=%E5%9F%BA%E6%9C%AC+%E9%97%AE%E9%A2%98&language=zh-hans&type=all', selfdir+"cs.result.json", "content3")
  end

  def teardown
    stop
  end

end
