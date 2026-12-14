# Copyright Vespa.ai. All rights reserved.
#
# Generates documents and queries for the sparse tensor WAND and dot product performance test.
#
# Usage:
#   ruby gen_data.rb docs <num_docs>
#   ruby gen_data.rb queries <variant> <target_hits> <num_queries>
#
# Labels are drawn from a skewed (log-uniform) distribution over the vocabulary,
# so that some labels are common and most are rare. All variants of the queries are
# generated from the same random seed, and thus contain the same labels and weights.
# The weights are integers, so the tensor fields and the weighted set field hold the same values.

require 'json'
require 'uri'

VOCABULARY_SIZE = 100_000
DOC_LABELS = 48
QUERY_LABELS = 16

def random_label(rnd)
  "t#{(VOCABULARY_SIZE ** rnd.rand).to_i - 1}"
end

def random_cells(rnd, num_labels)
  cells = {}
  while cells.size < num_labels
    cells[random_label(rnd)] = rnd.rand(1..100)
  end
  cells
end

def write_docs(num_docs)
  rnd = Random.new(4711)
  puts "["
  (1..num_docs).each do |id|
    cells = random_cells(rnd, DOC_LABELS)
    doc = { "put" => "id:test:test::#{id}",
            "fields" => { "id" => id,
                          "sv" => { "cells" => cells },
                          "sv_fast" => { "cells" => cells },
                          "sv_scan" => { "cells" => cells },
                          "ws" => cells } }
    puts(JSON.generate(doc) + (id < num_docs ? "," : ""))
  end
  puts "]"
end

def encode(value)
  URI.encode_www_form_component(value)
end

def query_url(variant, target_hits, cells)
  tensor = "{" + cells.map { |label, weight| "#{label}:#{weight}" }.join(",") + "}"
  tokens = "{" + cells.map { |label, weight| "'#{label}':#{weight}" }.join(",") + "}"
  rfq = "ranking.features.query(q)=#{encode(tensor)}"
  qet = "tokens=#{encode(tokens)}"
  qel = "labels=#{encode(tokens)}"
  case variant
  when "stw"
    yql = "select * from sources * where {targetHits:#{target_hits}}sparseTensorWand(sv, q)"
    "/search/?yql=#{encode(yql)}&#{rfq}&ranking.profile=stw"
  when "stw_scan"
    yql = "select * from sources * where {targetHits:#{target_hits}}sparseTensorWand(sv_scan, q)"
    "/search/?yql=#{encode(yql)}&#{rfq}&ranking.profile=stw_scan"
  when "rank_stw"
    yql = "select * from sources * where rank(true, {targetHits:#{target_hits}}sparseTensorWand(sv, q))"
    "/search/?yql=#{encode(yql)}&#{rfq}&ranking.profile=stw"
  when "stw_fast"
    yql = "select * from sources * where {targetHits:#{target_hits}}sparseTensorWand(sv_fast, q)"
    "/search/?yql=#{encode(yql)}&#{rfq}&ranking.profile=stw_fast"
  when "rank_stw_fast"
    yql = "select * from sources * where rank(true, {targetHits:#{target_hits}}sparseTensorWand(sv_fast, q))"
    "/search/?yql=#{encode(yql)}&#{rfq}&ranking.profile=stw_fast"
  when "wand"
    yql = "select * from sources * where {targetHits:#{target_hits}}wand(ws, @tokens)"
    "/search/?yql=#{encode(yql)}&#{qet}&ranking.profile=wand"
  when "rank_wand"
    yql = "select * from sources * where rank(true, {targetHits:#{target_hits}}wand(ws, @tokens))"
    "/search/?yql=#{encode(yql)}&#{qet}&ranking.profile=wand"
  when "dotproduct"
    yql = "select * from sources * where dotProduct(ws, @tokens)"
    "/search/?yql=#{encode(yql)}&#{qet}&ranking.profile=dotproduct"
  when "rank_dotproduct"
    yql = "select * from sources * where rank(true, dotProduct(ws, @tokens))"
    "/search/?yql=#{encode(yql)}&#{qet}&ranking.profile=dotproduct"
  when "stdp"
    yql = "select * from sources * where sparseTensorDotProduct(sv, @labels)"
    "/search/?yql=#{encode(yql)}&#{qel}&ranking.profile=stdp"
  when "rank_stdp"
    yql = "select * from sources * where rank(true, sparseTensorDotProduct(sv, @labels))"
    "/search/?yql=#{encode(yql)}&#{qel}&ranking.profile=stdp"
  when "stdp_fast"
    yql = "select * from sources * where sparseTensorDotProduct(sv_fast, @labels)"
    "/search/?yql=#{encode(yql)}&#{qel}&ranking.profile=stdp_fast"
  when "rank_stdp_fast"
    yql = "select * from sources * where rank(true, sparseTensorDotProduct(sv_fast, @labels))"
    "/search/?yql=#{encode(yql)}&#{qel}&ranking.profile=stdp_fast"
  when "stdp_scan"
    yql = "select * from sources * where sparseTensorDotProduct(sv_scan, @labels)"
    "/search/?yql=#{encode(yql)}&#{qel}&ranking.profile=stdp_scan"
  when "rank_stdp_scan"
    yql = "select * from sources * where rank(true, sparseTensorDotProduct(sv_scan, @labels))"
    "/search/?yql=#{encode(yql)}&#{qel}&ranking.profile=stdp_scan"
  when "bruteforce"
    yql = "select * from sources * where true"
    "/search/?yql=#{encode(yql)}&#{rfq}&ranking.profile=bruteforce"
  else
    raise "Unknown query variant '#{variant}'"
  end
end

def write_queries(variant, target_hits, num_queries)
  rnd = Random.new(1234)
  num_queries.times do
    puts query_url(variant, target_hits, random_cells(rnd, QUERY_LABELS))
  end
end

if __FILE__ == $0
  case ARGV[0]
  when "docs"
    write_docs(Integer(ARGV[1]))
  when "queries"
    write_queries(ARGV[1], Integer(ARGV[2]), Integer(ARGV[3]))
  else
    raise "Usage: gen_data.rb docs <num_docs> | gen_data.rb queries <variant> <target_hits> <num_queries>"
  end
end
