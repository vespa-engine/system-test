# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class CNHighlighting < IndexedOnlySearchTest

  def setup
    set_owner('arnej')
    set_description('Test of a particular highlighting behavior in Chinese language')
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

  def test_cn_highlighting
    feed_and_wait_for_docs('cn', 2, :file => selfdir+'input.json', :maxpending => 1)

    puts 'Illustrate the problem in English'
    assert_result('query=%22lord+of+the+rings%22&language=zh-hans', selfdir+'result0.json')

    puts 'Similar problem in Chinese'
    assert_result('query=%22%E5%85%89%E9%98%B4%E7%9A%84%E6%95%85%E4%BA%8B%22&language=zh-hans', selfdir+'result1.json')
  end

  def teardown
    stop
  end

end
