# Copyright Vespa.ai. All rights reserved.
#
# Generates documents and queries for the grouping map filter performance test.
#
# Usage:
#   ruby gen_data.rb docs <num_docs>
#   ruby gen_data.rb query <field_type> <value_type> <num_operators>
#
# where <field_type> is diy_map or fastsearch_map, and <value_type> is string, int or long.
#
# Each document has one value for each key, for each value type. The values are stored
# both as a map (e.g. my_int_map) and as an array of "key=value" strings (e.g. my_int_map_kv).
# For each value type, the map and the string array hold the same key-value pairs, e.g.:
#
#   {
#     "put": "id:test:test::1",
#     "fields": {
#       "my_string_map": { "key1": "value5", "key2": "value8", ..., "key8": "value4" },
#       "my_string_map_kv": [ "key1=value5", "key2=value8", ..., "key8=value4" ],
#       "my_int_map": { "key1": 500000, "key2": 800000, ..., "key8": 400000 },
#       "my_int_map_kv": [ "key1=500000", "key2=800000", ..., "key8=400000" ],
#       "my_long_map": { "key1": 50000000000, "key2": 80000000000, ..., "key8": 40000000000 },
#       "my_long_map_kv": [ "key1=50000000000", "key2=80000000000", ..., "key8=40000000000" ]
#     }
#   }
#
# A query filters on <num_operators> in() operators joined with "or".

require 'json'
require 'uri'

KEYS = (1..8).map { |i| "key#{i}" }
NUM_VALUES = 10

# Returns the map value with the given index (0 to NUM_VALUES - 1) for the given value type.
def map_value(value_type, index)
  case value_type
  when "string" then "value#{index + 1}"
  when "int" then (index + 1) * 100_000
  when "long" then (index + 1) * 10_000_000_000 # outside the int range
  else raise "Unknown value type '#{value_type}'"
  end
end

def key_value_strings(map)
  map.map { |key, value| "#{key}=#{value}" }
end

def write_docs(num_docs)
  rnd = Random.new(4711)
  puts "["
  (1..num_docs).each do |id|
    string_map = {}
    int_map = {}
    long_map = {}
    KEYS.each do |key|
      value_index = rnd.rand(NUM_VALUES)
      string_map[key] = map_value("string", value_index)
      int_map[key] = map_value("int", value_index)
      long_map[key] = map_value("long", value_index)
    end
    fields = {
      "my_string_map" => string_map,
      "my_string_map_kv" => key_value_strings(string_map),
      "my_int_map" => int_map,
      "my_int_map_kv" => key_value_strings(int_map),
      "my_long_map" => long_map,
      "my_long_map_kv" => key_value_strings(long_map)
    }
    doc = { "put" => "id:test:test::#{id}", "fields" => fields }
    puts(JSON.generate(doc) + (id < num_docs ? "," : ""))
  end
  puts "]"
end

# Returns the in() operator with the given index (0-based) in a query.
# Operators 0-7 match key1-key8 with the first value, operators 8-15 key1-key8 with the second value, etc.
def in_operator(field_type, value_type, index)
  key = KEYS[index % KEYS.size]
  value = map_value(value_type, index / KEYS.size)
  case field_type
  when "diy_map"
    # e.g. in(my_int_map_kv, "key1=100000")
    "in(my_#{value_type}_map_kv, \"#{key}=#{value}\")"
  when "fastsearch_map"
    # e.g. in(fastsearchmap.decode(my_int_map.lookup, "="), "key1=100000")
    "in(fastsearchmap.decode(my_#{value_type}_map.lookup, \"=\"), \"#{key}=#{value}\")"
  else
    raise "Unknown field type '#{field_type}'"
  end
end

def query_url(field_type, value_type, num_operators)
  filter = (0...num_operators).map { |index| in_operator(field_type, value_type, index) }.join(" or ")
  yql = "select * from sources * where true | " +
        "all(group(\"q\") filter(#{filter}) each(output(count())) as(foo))"
  "/search/?yql=#{URI.encode_www_form_component(yql)}&hits=0&ranking=unranked&timeout=10s"
end

if __FILE__ == $0
  case ARGV[0]
  when "docs"
    write_docs(Integer(ARGV[1]))
  when "query"
    puts query_url(ARGV[1], ARGV[2], Integer(ARGV[3]))
  else
    raise "Usage: gen_data.rb docs <num_docs> | gen_data.rb query <field_type> <value_type> <num_operators>"
  end
end
