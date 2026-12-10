# Copyright Vespa.ai. All rights reserved.

require 'performance_test'
require 'app_generator/search_app'
require 'performance/fbench'

class GroupingMapFilterPerformanceTest < PerformanceTest

  NUM_DOCS = 20_000 # all documents match the query
  NUM_OPERATORS = [1, 16]
  NUM_QUERIES = 20 # different queries per query file
  # The map key and value types to test
  KEY_VALUE_TYPES = [["string", "string"], ["int", "string"], ["string", "int"], ["long", "long"]]
  FIELD_TYPES = ["diy_map", "fastsearch_map"]

  def setup
    super
    set_owner("boeker")
  end

  def test_grouping_map_filter
    set_description("Test performance of grouping filters on a map field, comparing " +
                    "in(my_string_string_map_kv, \"key1=value1\") on an array of key=value strings with " +
                    "in(fastsearchmap.decode(my_string_string_map.lookup, \"=\"), \"key1=value1\") on a fast-search map field, " +
                    "for different map key and value types")
    deploy_app(SearchApp.new.sd(write_schema))
    start
    @container = vespa.container.values.first

    feed_docs
    write_query_files
    check_same_counts

    @results = {}
    KEY_VALUE_TYPES.each do |key_type, value_type|
      FIELD_TYPES.each do |field_type|
        NUM_OPERATORS.each do |num_operators|
          @results[[field_type, key_type, value_type, num_operators]] =
            run_benchmark(field_type, key_type, value_type, num_operators)
        end
      end
    end
    print_results
  end

  # Each key and value type combination has two fields holding the same key-value pairs,
  # e.g. for string keys and int values:
  #
  #   field my_string_int_map_kv type array<string> {
  #     indexing: attribute
  #   }
  #   field my_string_int_map type map<string, int> {
  #     fast-search-map-field lookup
  #   }
  def write_schema
    fields = ""
    KEY_VALUE_TYPES.each do |key_type, value_type|
      fields += <<~FIELDS
        field my_#{key_type}_#{value_type}_map_kv type array<string> {
          indexing: attribute
        }
        field my_#{key_type}_#{value_type}_map type map<#{key_type}, #{value_type}> {
          fast-search-map-field lookup
        }
      FIELDS
    end
    schema = <<~SCHEMA
      schema test {
        document test {
      #{fields.chomp.gsub(/^/, "    ")}
        }
      }
    SCHEMA
    file = dirs.tmpdir + "test.sd"
    File.write(file, schema)
    file
  end

  def print_results
    puts "Average latency (ms) and QPS per key type, value type, field type and number of in operators:"
    KEY_VALUE_TYPES.each do |key_type, value_type|
      puts "Key type #{key_type}, value type #{value_type}:"
      puts "%-8s" % "in ops" + FIELD_TYPES.map { |field_type| "%30s" % field_type }.join
      NUM_OPERATORS.each do |num_operators|
        row = FIELD_TYPES.map do |field_type|
          result = @results[[field_type, key_type, value_type, num_operators]]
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
    key_value_types = KEY_VALUE_TYPES.map { |key_type, value_type| "#{key_type}:#{value_type}" }.join(" ")
    (exitcode, output) = execute(node, "ruby #{generator} docs #{NUM_DOCS} #{key_value_types} | vespa-feed-perf")
    assert_equal(0, exitcode)
    wait_for_hitcount("sddocname:test", NUM_DOCS, 60)
  end

  def query_file(field_type, key_type, value_type, num_operators)
    dirs.tmpdir + "query-#{field_type}-#{key_type}-#{value_type}-#{num_operators}.txt"
  end

  def write_query_files
    generator = copy_generator(@container)
    KEY_VALUE_TYPES.each do |key_type, value_type|
      FIELD_TYPES.each do |field_type|
        NUM_OPERATORS.each do |num_operators|
          file = query_file(field_type, key_type, value_type, num_operators)
          (exitcode, output) = execute(@container,
                                       "ruby #{generator} query #{field_type} #{key_type} #{value_type} #{num_operators} #{NUM_QUERIES} > #{file}")
          assert_equal(0, exitcode)
        end
      end
    end
  end

  # Returns the filtered count for each query in the query file.
  def filtered_counts(field_type, key_type, value_type, num_operators)
    queries = @container.execute("cat #{query_file(field_type, key_type, value_type, num_operators)}", :noecho => true).lines
    assert_equal(NUM_QUERIES, queries.size)
    queries.map do |query|
      result = search(query.strip.sub("/search/?", "") + "&format=json").json
      assert_equal(NUM_DOCS, result["root"]["fields"]["totalCount"])
      # root -> grouplist:foo -> group:string:q
      result["root"]["children"][0]["children"][0]["children"][0]["fields"]["count()"]
    end
  end

  # For each key and value type combination, the diy map (array of key=value strings) and the fast-search map hold the same
  # key-value pairs, and the query files filter on the same pairs, so each query should give the same count.
  def check_same_counts
    KEY_VALUE_TYPES.each do |key_type, value_type|
      NUM_OPERATORS.each do |num_operators|
        diy_map_counts = filtered_counts("diy_map", key_type, value_type, num_operators)
        fastsearch_map_counts = filtered_counts("fastsearch_map", key_type, value_type, num_operators)
        puts "Key type #{key_type}, value type #{value_type}, #{num_operators} in operators:"
        puts "  diy_map counts:        #{diy_map_counts.join(", ")}"
        puts "  fastsearch_map counts: #{fastsearch_map_counts.join(", ")}"
        assert(diy_map_counts.all? { |count| count > 0 })
        assert_equal(diy_map_counts, fastsearch_map_counts,
                     "counts for key type #{key_type}, value type #{value_type} and #{num_operators} in operators")
      end
    end
  end

  def run_benchmark(field_type, key_type, value_type, num_operators)
    legend = "#{field_type}-#{key_type}-#{value_type}-in-operators-#{num_operators}"
    puts "Running fbench: #{legend}"
    system_fbench = Perf::System.new(@container)
    system_fbench.start
    fbench = Perf::Fbench.new(@container, @container.name, @container.http_port)
    fbench.max_line_size = 10000
    fbench.runtime = 15
    fbench.clients = 1
    fbench.ignore_first = 100
    fbench.query(query_file(field_type, key_type, value_type, num_operators))
    system_fbench.end
    write_report([fbench.fill, system_fbench.fill,
                  parameter_filler("legend", legend),
                  parameter_filler("field_type", field_type),
                  parameter_filler("key_type", key_type),
                  parameter_filler("value_type", value_type),
                  parameter_filler("num_operators", num_operators)])
  end

end
