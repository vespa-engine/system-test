# Copyright Vespa.ai. All rights reserved.

require 'performance_test'
require 'app_generator/search_app'
require 'performance/fbench'

class GroupingMapFilterPerformanceTest < PerformanceTest

  NUM_DOCS = 20_000 # all documents match the query
  NUM_OPERATORS = [1, 16]
  VALUE_TYPES = ["string", "int", "long"]
  FIELD_TYPES = ["diy_map", "fastsearch_map"]

  def setup
    super
    set_owner("boeker")
  end

  def test_grouping_map_filter
    set_description("Test performance of grouping filters on a map field, comparing " +
                    "in(my_string_map_kv, \"key1=value1\") on an array of key=value strings with " +
                    "in(fastsearchmap.decode(my_string_map.lookup, \"=\"), \"key1=value1\") on a fast-search map field, " +
                    "for string, int and long map values")
    deploy_app(SearchApp.new.sd(selfdir + "test.sd"))
    start
    @container = vespa.container.values.first

    feed_docs
    write_query_files
    check_same_counts

    @results = {}
    VALUE_TYPES.each do |value_type|
      FIELD_TYPES.each do |field_type|
        NUM_OPERATORS.each do |num_operators|
          @results[[field_type, value_type, num_operators]] = run_benchmark(field_type, value_type, num_operators)
        end
      end
    end
    print_results
  end

  def print_results
    puts "Average latency (ms) and QPS per value type, field type and number of in operators:"
    VALUE_TYPES.each do |value_type|
      puts "Value type #{value_type}:"
      puts "%-8s" % "in ops" + FIELD_TYPES.map { |field_type| "%30s" % field_type }.join
      NUM_OPERATORS.each do |num_operators|
        row = FIELD_TYPES.map do |field_type|
          result = @results[[field_type, value_type, num_operators]]
          "%14.2f ms %8.1f qps" % [result.metric("avgresponsetime").to_f, result.metric("qps").to_f]
        end
        puts "%-8d" % num_operators + row.join
      end
    end
  end

  def copy_generator(node)
    node.copy(selfdir + "gen_data.rb", dirs.tmpdir)
    dirs.tmpdir + "gen_data.rb"
  end

  def feed_docs
    node = vespa.adminserver
    generator = copy_generator(node)
    (exitcode, output) = execute(node, "ruby #{generator} docs #{NUM_DOCS} | vespa-feed-perf")
    assert_equal(0, exitcode)
    wait_for_hitcount("sddocname:test", NUM_DOCS, 60)
  end

  def query_file(field_type, value_type, num_operators)
    dirs.tmpdir + "query-#{field_type}-#{value_type}-#{num_operators}.txt"
  end

  def write_query_files
    generator = copy_generator(@container)
    VALUE_TYPES.each do |value_type|
      FIELD_TYPES.each do |field_type|
        NUM_OPERATORS.each do |num_operators|
          file = query_file(field_type, value_type, num_operators)
          (exitcode, output) = execute(@container, "ruby #{generator} query #{field_type} #{value_type} #{num_operators} > #{file}")
          assert_equal(0, exitcode)
        end
      end
    end
  end

  def filtered_count(field_type, value_type, num_operators)
    query = @container.execute("cat #{query_file(field_type, value_type, num_operators)}").strip
    result = search(query.sub("/search/?", "") + "&format=json").json
    assert_equal(NUM_DOCS, result["root"]["fields"]["totalCount"])
    # root -> grouplist:foo -> group:string:q
    result["root"]["children"][0]["children"][0]["children"][0]["fields"]["count()"]
  end

  # For each value type, the diy map (array of key=value strings) and the fast-search map hold the same key-value pairs,
  # and should thus give the same count.
  def check_same_counts
    VALUE_TYPES.each do |value_type|
      NUM_OPERATORS.each do |num_operators|
        diy_map_count = filtered_count("diy_map", value_type, num_operators)
        fastsearch_map_count = filtered_count("fastsearch_map", value_type, num_operators)
        puts "Value type #{value_type}, #{num_operators} in operators: count #{diy_map_count}"
        assert(diy_map_count > 0)
        assert_equal(diy_map_count, fastsearch_map_count,
                     "count for value type #{value_type} and #{num_operators} in operators")
      end
    end
  end

  def run_benchmark(field_type, value_type, num_operators)
    legend = "#{field_type}-#{value_type}-in-operators-#{num_operators}"
    puts "Running fbench: #{legend}"
    system_fbench = Perf::System.new(@container)
    system_fbench.start
    fbench = Perf::Fbench.new(@container, @container.name, @container.http_port)
    fbench.max_line_size = 10000
    fbench.runtime = 15
    fbench.clients = 1
    fbench.ignore_first = 100
    fbench.query(query_file(field_type, value_type, num_operators))
    system_fbench.end
    write_report([fbench.fill, system_fbench.fill,
                  parameter_filler("legend", legend),
                  parameter_filler("field_type", field_type),
                  parameter_filler("value_type", value_type),
                  parameter_filler("num_operators", num_operators)])
  end

end
