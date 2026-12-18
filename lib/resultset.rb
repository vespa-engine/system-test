# Copyright Vespa.ai. All rights reserved.
require 'rexml/document'
require 'json'
require 'drb/drb'

class Resultset
  include DRb::DRbUndumped

  attr_accessor :responseheaders
  attr_accessor :responsecode
  attr_accessor :hitcount
  attr_reader :hit
  attr_reader :groupings
  attr_reader :errorlist
  attr_reader :json
  attr_accessor :query

  def initialize(data, query, response = nil)
    @hit = []
    @groupings = {}
    @errorlist = nil
    @hitcount = nil
    @query = query
    @data = data
    if (response != nil)
      @responsecode = response.code
      @responseheaders = response.header.to_hash
    end
    parse
  end

  # Ruby's net/http lowercases all header names since HTTP headers are
  # case insensitive. This method lowercases the input header name as
  # well to match the case of the keys in the hash.
  def header(name)
    @responseheaders[name.downcase]
  end

  def parse
    return unless @data
    if is_xml?
      parse_xml
    elsif is_json?
      parse_json
    end
  end

  def is_xml?
    # Don't check for a following question mark or xml text. This breaks tests and results where the xml header is omitted
    @data.match(/\A\s*</) != nil
  end

  def is_json?
    @data.match(/\A\s*[{|\[]/) != nil
  end

  def parse_json
    begin
      @hit = []
      @json = JSON.parse(@data)
      parse_hits_json(@json)
    rescue Exception => e
      puts "#{e.message}, could not parse JSON: #{@data}"
    end
    @json
  end

  def fixup_groupings(group)
    if group.is_a? Hash
      groupid = group['id']
      if groupid
        if groupid.start_with? 'index:search/'
          group.delete('id')
        elsif groupid.start_with? 'index:storage/'
          group.delete('id')
        elsif groupid.start_with? 'index:storage.test/'
          group.delete('id')
	elsif groupid.start_with? 'group:double:'
          dbl = groupid.sub('group:double:', '')
          val = group['value']
          if dbl == val
            group['value'] = val.to_f
            group['id'] = { 'group:double' => dbl.to_f }
          end
        end
      end
      if group['sddocname'] == 'test'
        group.delete('sddocname')
      end
      source = group['source']
      if source
        if source == 'search' || source == 'storage'
          group.delete('source')
        elsif source.start_with? 'storage.'
          group.delete('source')
        elsif source.start_with? 'search.'
          group.delete('source')
        end
      end
      group.each_value { |g| fixup_groupings(g) }
    elsif group.is_a? Array
      group.each { |g| fixup_groupings(g) }
    end
  end

  def parse_hits_json(json)
    return nil unless json && json['root']
    jroot = json['root']
    @errorlist = jroot['errors']
    return nil unless jroot['fields']
    begin
      @hitcount = jroot['fields']['totalCount']
      jroot['children'].each do |e|
        if e.key?('children') && ! e.key?('fields')
          id = e['id']
          fixup_groupings(e)
          @groupings[id] = e
        else
          hit = Hit.new
          hit.add_field("relevancy", e['relevance'])
          hit.add_field("documentid", e['id'])
          hit.add_field("source", e['source']) if e.key?('source')
          if e.key?('fields')
            e['fields'].each { |f| hit.add_field(f.first, f.last) }
          end
          add_hit(hit)
        end
      end
    rescue Exception
      return nil
    end
  end

  def xml
    unless @xml
      if @data
        @xml = parse_xml
      end
    end
    @xml
  end

  def xmldata
    unless @data
      to_xml
    end
    @data
  end

  def hit
    @hit
  end

  def to_xml
    xml = REXML::Document.new()
    root = REXML::Element.new("result", xml)
    root.add_attribute("total-hit-count", @hitcount)
    @hit.each { |hit|
      root.add(hit.to_xml)
    }
    @data = xml.to_s
  end

  def hitcount
    # Can be nil, return nil then, since nil.to_i is 0
    @hitcount ? @hitcount.to_i : @hitcount
  end

  def parse_xml
    begin
      @hit = []
      xml = REXML::Document.new(@data).root
      parse_hits_xml(xml)
      if xml.attribute("total-hit-count") != nil
        @hitcount = xml.attribute("total-hit-count").to_s
      else
        @hitcount = @hit.size
      end
    rescue Exception => e
      puts "#{e.message}, could not parse XML: #{@data}"
    end
    return xml
  end

  def parse_hits_xml(xml)
    if !xml
      return nil
    end
    xml.each_element("hit") do |e|
      newhit = Hit.new(e)
      add_hit(newhit)
    end
  end

  def add_hit(hit)
    @hit.push(hit)
  end

  def to_s
    @data
  end

  def inspect
    to_s
  end

  def setcomparablefields(fieldnamearray)
    hit.each {|h| h.setcomparablefields(fieldnamearray)}
  end

  def ==(other)
    (hitcount == other.hitcount && approx_cmp(groupings, other.groupings, "groupings") && hit == other.hit)
  end

  def check_equal(other)
    return false unless (hitcount == other.hitcount)
    return false unless (hit.size == other.hit.size)
    check_approx_eq(groupings, other.groupings, "groupings")
    hit.each_index { |i| hit[i].check_equal(other.hit[i]) }
    return true
  end

  def sort_results_by(sortfield)
    @hit = hit.sort {|a, b| a.field[sortfield] <=> b.field[sortfield]}
  end

  def get_field_array(sortfield)
    retval = []
    hit.each { |a|
      retval.push(a.field[sortfield])
    }
    return retval
  end

  # define class methods (by opening the class of Resultset)
  class << self

    # Compare two objects, but when finding floats, do approximate compare
    def approx_cmp(av, bv, k = '<unknown>')
      begin
        check_approx_eq(av, bv, k)
        return true
      rescue Exception => e
        puts e
        return false
      end
    end

    # Check two objects for equality, but when finding floats, do approximate compare
    def check_approx_eq(av, bv, k = '<unknown>')
      if av.equal? bv
        return true
      end
      if av.is_a? Numeric
        af = av.to_f
        bf = bv.to_f
        if (af + 1e-6 < bf) || (af - 1e-6 > bf)
          raise "Float values for '#{k}' differ: Expected #{af}, got #{bf}"
        end
      elsif av.is_a?(Hash) && bv.is_a?(Hash)
        check_approx_eq_hash(av, bv, k)
      elsif av.is_a?(Array) && bv.is_a?(Array)
        check_approx_eq_array(av, bv, k)
      elsif ! (av == bv)
        raise unequal_values_message(k, av, bv)
      end
    end

    # Returns a message describing that the expected and actual values are unequal.
    # Long values are put on separate, aligned lines to ease visual comparison.
    def unequal_values_message(k, expected, actual)
      e = expected.to_s
      a = actual.to_s
      if e.length > 40 || a.length > 40 || e.include?("\n") || a.include?("\n")
        "Values for '#{k}' are unequal:\n" +
        "Expected: '#{e}'\n" +
        "Actual:   '#{a}'\n"
      else
        "Values for '#{k}' are unequal: Expected '#{e}', got '#{a}'"
      end
    end

    # Compare two arrays, but when finding floats, do approximate compare
    def check_approx_eq_array(a, b, k_in)
      if a.size != b.size
        raise "Different sizes of array: #{a.size} != #{b.size}"
      end
      a.each_index do |i|
        k ="#{k_in}[#{i}]"
        if a[i] && b[i]
          check_approx_eq(a[i], b[i], k)
        elsif a[i]
          raise "Expected '#{a[i]}' for '#{k}', got #{b[i]}"
        else
          raise "Expected #{a[i]} for '#{k}', got '#{b[i]}'"
        end
      end
    end

    # Compare two hashes, but when finding floats, do approximate compare
    def check_approx_eq_hash(a, b, k_in)
      if b.size > a.size
        b.each do |k,bv|
          unless a.has_key? k
            raise "Extra value for '#{k_in}.#{k}' is '#{bv}'"
          end
        end
      end
      ignore_source = a.has_key?('fields')
      a.each do |k,av|
        unless b.has_key? k
          raise "Missing value for field '#{k_in}.#{k}'"
        end
        if k != "source" || ! ignore_source # "Ignore source #{av} <=> #{b[k]}"
          bv = b[k]
          check_approx_eq(av, bv, "#{k_in}.#{k}")
        end
      end
    end

  end

end
