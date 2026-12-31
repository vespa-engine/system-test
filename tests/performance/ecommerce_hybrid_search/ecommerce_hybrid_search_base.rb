# Copyright Vespa.ai. All rights reserved.

require 'performance_test'

class EcommerceHybridSearchTestBase < PerformanceTest

  def setup
    super
    set_owner("hmusum")
  end

  def system_metric_filler(system_sampler)
    # This proc will end the system sampling (cpuutil) and fill the metrics to the given result model
    Proc.new do |result|
      system_sampler.end
      system_sampler.fill.call(result)
    end
  end

  def download_file(file_name, vespa_node, url="https://data.vespa-cloud.com/tests/performance/ecommerce_hybrid_search_esci")
    if File.exist?(selfdir + file_name)
      # Place the file in the test directory to avoid downloading during manual testing.
      puts "Using local file: #{file_name}"
      selfdir + file_name
    else
      node_file = dirs.tmpdir + file_name
      if execute(vespa_node, "test -f #{node_file}")[0] == 0
        puts "Using already downloaded file: #{file_name}"
      else
        puts "Downloading file: #{file_name}"
        vespa_node.fetchfiles(:testdata_url => url,
                              :file => file_name,
                              :destination_file => node_file)
      end
      node_file
    end
  end

  def run_fbench_helper(query_file, query_phase, query_type, clients, vespa_node, params={})
    node_file = download_file(query_file, vespa_node)
    label = "#{query_phase}_#{query_type}_#{clients}"
    result_file = dirs.tmpdir + "result_#{label}.txt"
    fillers = [parameter_filler("label", label),
               parameter_filler("query_phase", query_phase),
               parameter_filler("query_type", query_type),
               parameter_filler("clients", clients)]
    profiler_start
    params[:runtime] = 20 unless params[:runtime]
    run_fbench2(vespa_node,
                node_file,
                {:clients => clients,
                 :use_post => true,
                 :result_file => result_file}.merge(params),
                fillers)
    profiler_report(label)
    vespa_node.execute("head -12 #{result_file}")
  end

  def write_performance_results_to_json_file
    file_name = @dirs.resultoutput + "all_perf.json"
    puts "Writing all performance results to '#{file_name}'"
    File.open(file_name, "w") do |file|
      get_performance_results.each { |result| file.puts(result.to_json) }
    end
  end

  def should_skip?
    return false if ENV['MANUAL']
    return false if Time.now.sunday?
    puts('SKIPPING - you need to:')
    puts('    export MANUAL=true')
    puts('in order to run this test manually;')
    puts('otherwise, it only runs on Sundays.')
    puts('entire test is now SKIPPED')
    true
  end

end
