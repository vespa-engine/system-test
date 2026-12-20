# Copyright Vespa.ai. All rights reserved.
require 'indexed_only_search_test'

class SpecialTokens < IndexedOnlySearchTest

  def setup
    set_owner("hmusum")
    app = SearchApp.new.
               sd("#{selfdir}/specialtokens.sd").
               config(ConfigOverride.new("vespa.configdefinition.specialtokens").
                      add(ArrayConfig.new("tokenlist").
                          add(0, ConfigValue.new("name", "default")).
                          add(0, ArrayConfig.new("tokens").
                              add( 0, ConfigValue.new("token", "c++")).
                              add( 1, ConfigValue.new("token", "wal-mart")).
                              add( 1, ConfigValue.new("replace", "walmart")).
                              add( 2, ConfigValue.new("token", ".net")).
                              add( 3, ConfigValue.new("token", "-索")).
                              add( 4, ConfigValue.new("token", "sony")).
                              add( 4, ConfigValue.new("replace", "索尼")).
                              add( 5, ConfigValue.new("token", "dvd+-r")).
                              add( 6, ConfigValue.new("token", "dvd±r")).
                              add( 7, ConfigValue.new("token", "dvdplusminusr")).
                              add( 7, ConfigValue.new("replace", "dvd+-r")).
                              add( 8, ConfigValue.new("token", " token_with_space")).
                              add( 9, ConfigValue.new("token", "!token_with_exclamation")).
                              add(10, ConfigValue.new("token", "<![CDATA[&token_with_ampersand]]>")).
                              add(11, ConfigValue.new("token", "*token_with_asterisk")).
                              add(12, ConfigValue.new("token", "<![CDATA[&]]>")).
                              add(12, ConfigValue.new("replace", "and")).
                              add(13, ConfigValue.new("token", "TOKEN_IN_CAPITALS")).
                              add(14, ConfigValue.new("token", "staples")))))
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

  def test_one_specialtoken
    feed_and_wait_for_docs("specialtokens", 1, :file => "#{selfdir}/docs.1.json")
    puts "test queries..."
    assert_hitcount('query=content:foo&type=all',     1)
    assert_hitcount('query=content:c%2B%2B&type=all', 0) # Special tokens are not yet implemented in OpenNLP
    assert_hitcount('query=content:c&type=all',       1) # Should not match when special tokens are implemented

    #Searching for &amp;
    assert_hitcount('query=content:%26&type=all',       0) # Should not match when special tokens are implemented

    res = "#{selfdir}/output/"
    assert_result('query=content:foo&type=all',        "#{res}/one-a.json")
    # assert_result('query=content:c%2B%2B&type=all',    "#{res}/one-b.json")
    # assert_result('query=content:c&type=all',          "#{res}/one-c.json")
  end

  def test_uppercase_specialtoken
    # some libraries linguistics will lowercase strings before passing them through the fsa,
    # meaning that special tokens with capital letters WILL NOT be found.
    feed_and_wait_for_docs("specialtokens", 19, :file => "#{selfdir}/docs.json")

    assert_hitcount('query=content:TOKEN_IN_CAPITALS&type=all', 0)
  end

  def test_specialtokens
    feed_and_wait_for_docs("specialtokens", 19, :file => "#{selfdir}/docs.json")

    res = "#{selfdir}/output/specialtokens"
    puts "test queries..."
    f1 = ["content"]
    f2 = ["content", "jcontent"]
    assert_hitcount('query=content:staples&type=all', 0) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=content:staples&type=all',    "#{res}.0.result.json", "id", f1)

    assert_result('query=content:foo&type=all',        "#{res}.1.result.json", "id", f1)

    assert_hitcount('query=content:c%2B%2B&type=all', 0) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=content:c%2B%2B&type=all',    "#{res}.2.result.json", "id", f2)

    assert_hitcount('query=content:%2Enet&type=all', 0) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=content:%2Enet&type=all',     "#{res}.3.result.json", "id", f2)

    assert_hitcount('query=content:c&type=all', 2) # Special tokens are not yet implemented in OpenNLP
    # assert_result('query=content:c&type=all',          "#{res}.4.result.json", "id", f1)

    assert_hitcount('query=content:net&type=all', 2) # Special tokens are not yet implemented in OpenNLP
    # assert_result('query=content:net&type=all',        "#{res}.5.result.json", "id", f1)

    assert_hitcount('query=content:wal%2Dmart&type=all', 1) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=content:wal%2Dmart&type=all', "#{res}.6.result.json", "id", f1)

    assert_hitcount('query=content:walmart&type=all', 1) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=content:walmart&type=all',    "#{res}.7.result.json", "id", f1)

    assert_hitcount('query=content:wal&type=all', 2) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=content:wal&type=all',        "#{res}.8.result.json", "id", f1)

    assert_hitcount('query=-%E7%B4%A2&type=all', 0) # Special tokens are not yet implemented in OpenNLP
    #assert_result('query=-%E7%B4%A2&type=all',         "#{res}.9.result.json", "id", f2)

    # Tests that special tokens are matched also on non-boundaries for cjk languages
    # &#32034;&#23612; (second query) is replaced by "sony" by the special tokens,
    # so if this is matched as a special token, these should both return
    # the same result, which is the document containing &#32034;&#23612;&#25163;&#26426
    # and the one containing sony&#25163;&#26426

    # Special tokens are not implemented yet
    assert_hitcount('query=sony%E6%89%8B%E6%9C%BA&language=zh-hans&type=all', 1)
    # assert_result('query=sony%E6%89%8B%E6%9C%BA&language=zh-hans&type=all', "#{res}.cjk.result.json", "id", f1)

    # Special tokens are not implemented yet
    assert_hitcount('query=%E7%B4%A2%E5%B0%BC%E6%89%8B%E6%9C%BA&language=zh-hans&type=all', 1)
    # assert_result('query=%E7%B4%A2%E5%B0%BC%E6%89%8B%E6%9C%BA&language=zh-hans&type=all', "#{res}.cjk.inversed.result.json", "id", f1)

    # Same two queries without the second token following the two sony synonyms
    # Special tokens are not implemented yet
    assert_hitcount('query=%E7%B4%A2%E5%B0%BC&language=zh-hans&type=all', 1)
    # assert_result('query=%E7%B4%A2%E5%B0%BC&language=zh-hans&type=all', "#{res}.cjk.result.json", "id", f1)

    # Special tokens are not implemented yet
    assert_hitcount('query=sony&language=zh-hans&type=all', 1)
    # assert_result('query=sony&language=zh-hans&type=all', "#{res}.cjk.result.json", "id", f1)

    # Verify that special token matching inside tokens also happens when there is
    # text without a token boundary  (ab) in front of the special token
    # ... but special tokens are not implemented yet
    assert_hitcount('query=absony%E6%89%8B%E6%9C%BA&language=zh-hans&type=all', 0)
    # assert_result('query=absony%E6%89%8B%E6%9C%BA&language=zh-hans&type=all', "#{res}.cjk.justone.result.json", "id", f1)
    # Verify that this only happen for cjk - absony should not be split without
    # language=zh-hans
    result = search('absony&tracelevel=1')
    puts result.xmldata.to_s
    # Special tokens are not implemented yet
    # assert (result.xmldata.include? 'query=[WEAKAND absony]')

    # assert_hitcount('query=content:wal.mart&type=all', 1)
    # assert_hitcount('query=content:%22wal mart%22&type=all', 1)

    # used to trigger bugs, should work now:
    # assert_hitcount('query=content:dvdplusminusr&type=all', 2)
    # assert_hitcount('query=content:dvd%2B%2Dr&type=all', 2)

    pm = "%C2%B1"
    # assert_hitcount("query=content:dvd#{pm}r", 1)
    # assert_hitcount("query=content:DVD#{pm}R", 1)
    # assert_hitcount("query=content:dvd#{pm}R", 1)
    # assert_hitcount("query=content:DVD#{pm}r", 1)

    # assert_hitcount('query=content:DVD&type=all', 0)
    # assert_hitcount('query=content:dvd&type=all', 0)

    # assert_hitcount('query=content:token_with_space&type=all', 0)
    # assert_hitcount('query=content:%20token_with_space&type=all', 1)
    # assert_hitcount('query=content:token_with_exclamation&type=all', 0)
    # assert_hitcount('query=content:%21token_with_exclamation&type=all', 1)
    # assert_hitcount('query=content:token_with_ampersand&type=all', 0)
    # assert_hitcount('query=content:%26token_with_ampersand&type=all', 1)
    # assert_hitcount('query=content:token_with_asterisk&type=all', 0)
    # assert_hitcount('query=content:%2Atoken_with_asterisk&type=all', 1)
  end

  def teardown
    stop
  end

end
