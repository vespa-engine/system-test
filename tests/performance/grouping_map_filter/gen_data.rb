# Copyright Vespa.ai. All rights reserved.
#
# Generates documents and queries for the grouping map filter performance test.
#
# Usage:
#   ruby gen_data.rb docs <num_docs> <key_type>:<value_type> ...
#   ruby gen_data.rb query <field_type> <key_type> <value_type> <num_operators> <num_queries>
#
# where <field_type> is diy_map or fastsearch_map, <key_type> is string, int or long,
# and <value_type> is string, int or long.
#
# Each document has one value for each key, for each given key and value type combination. The values are stored
# both as a map (e.g. my_string_int_map) and as an array of "key=value" strings (e.g. my_string_int_map_kv).
# For each key and value type combination, the map and the string array hold the same key-value pairs,
# e.g. for "ruby gen_data.rb docs 1 string:string string:int int:long":
#
#   {
#     "put": "id:test:test::1",
#     "fields": {
#       "my_string_string_map": { "key1": "value5", "key2": "value8", ..., "key8": "value4" },
#       "my_string_string_map_kv": [ "key1=value5", "key2=value8", ..., "key8=value4" ],
#       "my_string_int_map": { "key1": 500000, "key2": -800000, ..., "key8": -400000 },
#       "my_string_int_map_kv": [ "key1=500000", "key2=-800000", ..., "key8=-400000" ],
#       "my_int_long_map": { "1": 50000000000, "-2": -80000000000, ..., "-8": -40000000000 },
#       "my_int_long_map_kv": [ "1=50000000000", "-2=-80000000000", ..., "-8=-40000000000" ]
#     }
#   }
#
# Each query filters on <num_operators> in() operators joined with "or", each matching a randomly chosen
# key-value pair. The pairs are chosen with a fixed seed, so diy_map and fastsearch_map queries are identical
# except for the field type.

require 'json'
require 'uri'

NUM_KEYS = 8
NUM_VALUES = 10

# Returns 1, -2, 3, -4, ... for the index 0, 1, 2, 3, ..., so that numeric keys and values are both positive and negative.
def alternating_sign_number(index)
  index.even? ? index + 1 : -(index + 1)
end

# Returns the map key with the given index (0 to NUM_KEYS - 1) for the given key type.
def map_key(key_type, index)
  case key_type
  when "string" then "key#{index + 1}"
  when "int" then alternating_sign_number(index)
  when "long" then alternating_sign_number(index) * 10_000_000_000 # outside the int range
  else raise "Unknown key type '#{key_type}'"
  end
end

# Returns the map value with the given index (0 to NUM_VALUES - 1) for the given value type.
def map_value(value_type, index)
  case value_type
  when "string" then "value#{index + 1}"
  when "int" then alternating_sign_number(index) * 100_000
  when "long" then alternating_sign_number(index) * 10_000_000_000 # outside the int range
  else raise "Unknown value type '#{value_type}'"
  end
end

def key_value_strings(map)
  map.map { |key, value| "#{key}=#{value}" }
end

# key_value_types is a list of [key_type, value_type] pairs
def write_docs(num_docs, key_value_types)
  rnd = Random.new(4711)
  puts "["
  (1..num_docs).each do |id|
    value_indexes = (0...NUM_KEYS).map { rnd.rand(NUM_VALUES) }
    fields = {}
    key_value_types.each do |key_type, value_type|
      map = {}
      value_indexes.each_with_index do |value_index, key_index|
        map[map_key(key_type, key_index)] = map_value(value_type, value_index)
      end
      fields["my_#{key_type}_#{value_type}_map"] = map
      fields["my_#{key_type}_#{value_type}_map_kv"] = key_value_strings(map)
    end
    doc = { "put" => "id:test:test::#{id}", "fields" => fields }
    puts(JSON.generate(doc) + (id < num_docs ? "," : ""))
  end
  puts "]"
end

# Returns the in() operator matching the key with key_index and the value with value_index.
def in_operator(field_type, key_type, value_type, key_index, value_index)
  key = map_key(key_type, key_index)
  value = map_value(value_type, value_index)
  field = "my_#{key_type}_#{value_type}_map"
  case field_type
  when "diy_map"
    # e.g. in(my_string_int_map_kv, "key1=100000")
    "in(#{field}_kv, \"#{key}=#{value}\")"
  when "fastsearch_map"
    # e.g. in(fastsearchmap.decode(my_string_int_map.lookup, "="), "key1=100000")
    "in(fastsearchmap.decode(#{field}.lookup, \"=\"), \"#{key}=#{value}\")"
  else
    raise "Unknown field type '#{field_type}'"
  end
end

def query_url(field_type, key_type, value_type, pair_indexes)
  filter = pair_indexes.map do |pair_index|
    in_operator(field_type, key_type, value_type, pair_index % NUM_KEYS, pair_index / NUM_KEYS)
  end.join(" or ")
  yql = "select * from sources * where true | " +
        "all(group(\"q\") filter(#{filter}) each(output(count())) as(foo))"
  "/search/?yql=#{URI.encode_www_form_component(yql)}&hits=0&ranking=unranked&timeout=10s"
end

# Writes num_queries queries, each with num_operators distinct random key-value pairs.
def write_queries(field_type, key_type, value_type, num_operators, num_queries)
  rnd = Random.new(4711)
  num_queries.times do
    pair_indexes = (0...NUM_KEYS * NUM_VALUES).to_a.sample(num_operators, random: rnd)
    puts query_url(field_type, key_type, value_type, pair_indexes)
  end
end

if __FILE__ == $0
  case ARGV[0]
  when "docs"
    write_docs(Integer(ARGV[1]), ARGV[2..].map { |types| types.split(":") })
  when "query"
    write_queries(ARGV[1], ARGV[2], ARGV[3], Integer(ARGV[4]), Integer(ARGV[5]))
  else
    raise "Usage: gen_data.rb docs <num_docs> <key_type>:<value_type> ... | gen_data.rb query <field_type> <key_type> <value_type> <num_operators> <num_queries>"
  end
end
