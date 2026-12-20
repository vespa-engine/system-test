# Copyright Vespa.ai. All rights reserved.
require 'indexed_search_test'

class Fr < IndexedSearchTest

  def setup
    set_owner("bratseth")
    set_description("Test of french stemming")
    deploy_app(SearchApp.new.sd(selfdir+"fr.sd"))
    start
  end

  def test_french
    feed_and_wait_for_docs("fr", 2, :file => selfdir+"fr.json")
    wait_for_hitcount("query=sddocname:fr", 2)

    #puts "Query: Searching for Jennifer Lopez"
    #assert_hitcount("query=content:Jennifer%20content:Lopez&language=fr", 2)

    puts "Query: Searching for Jennifer López"
    assert_hitcount("query=content:Jennifer%20content:L%C3%B3pez&language=fr", 2)
  end

  def teardown
    stop
  end

end
