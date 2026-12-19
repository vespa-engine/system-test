# Copyright Vespa.ai. All rights reserved.

# OpenSearch variant of the Elasticsearch test. Everything is inherited from the Elasticsearch test base (feed files, bulk
# feeding threads, refresh, flush, force merge, fbench clients and windows, the reported metrics) except:
#   - install/start/stop: the OpenSearch release tarball, with the security plugin disabled (the Elasticsearch test disables
#     xpack security too);
#   - heap: Elasticsearch sizes its own heap (half of the memory, at most 31 GB), while OpenSearch defaults to 1 GB, so the
#     same rule is applied here;
#   - index settings: app_os/index-settings.json = app_es/index-settings.json with the vector as a knn_vector on the faiss
#     engine (OpenSearch's default), same dimension and HNSW parameters, innerproduct (= dot_product);
#   - queries: os_queries-*.json, translated one to one from es_queries-*.json by dataprep/os_port.py.

require_relative 'ecommerce_hybrid_search_es_base'
require 'json'

class EcommerceHybridSearchOSTestBase < EcommerceHybridSearchESTestBase

  def setup
    super
    @os_version = "3.10.0"
  end

  def install_es
    arch = @node.execute("arch").strip
    puts "Running on architecture: #{arch}"
    os_arch = (arch == "aarch64" || arch == "arm64") ? "arm64" : "x64"
    package_file = "opensearch-#{@os_version}-linux-#{os_arch}.tar.gz"
    node_file = download_file(package_file, @node, "https://artifacts.opensearch.org/releases/bundle/opensearch/#{@os_version}")
    @node.execute("tar -xzf #{node_file} --directory #{dirs.tmpdir}")
    @es_dir = dirs.tmpdir + "opensearch-#{@os_version}"
  end

  # Elasticsearch's automatic heap sizing: half of the memory available (the cgroup limit if one is set), at most 31 GB.
  def heap_mb
    total_kb = @node.execute("awk '/MemTotal/ {print $2}' /proc/meminfo").strip.to_i
    limit = @node.execute("cat /sys/fs/cgroup/memory.max 2>/dev/null || echo max").strip
    total_mb = total_kb / 1024
    total_mb = [total_mb, limit.to_i / (1024 * 1024)].min if limit =~ /\A\d+\z/
    [total_mb / 2, 31 * 1024].min
  end

  def start_es
    @es_pidfile = @es_dir + "/os_pid"
    heap = "#{heap_mb}m"
    puts "OpenSearch heap: #{heap}"
    # LD_LIBRARY_PATH: the k-NN (faiss) and neural-search native libraries, as the tarball's opensearch-tar-install.sh sets it
    # on Linux; without it the first faiss flush fails with an UnsatisfiedLinkError.
    libs = "#{@es_dir}/plugins/opensearch-knn/lib:#{@es_dir}/plugins/opensearch-neural-search/lib"
    # OpenSearch's -d keeps the caller's stdout open, so its output is redirected for execute to return.
    cmd = "env LD_LIBRARY_PATH=#{libs} OPENSEARCH_JAVA_OPTS='-Xms#{heap} -Xmx#{heap}' #{@es_dir}/bin/opensearch " +
          "-E \"discovery.type=single-node\" -E \"plugins.security.disabled=true\" -d -p #{@es_pidfile}" +
          " < /dev/null > #{@es_dir}/logs/start.out 2>&1"
    if @node.execute("id -u").to_i == 0
      # OpenSearch cannot be executed as root. Run as the vespa user instead.
      vespa_user = Environment.instance.vespa_user
      @node.execute("chown -R #{vespa_user}:#{vespa_user} #{@es_dir}")
      @node.execute("sudo -u #{vespa_user} #{cmd}")
    else
      @node.execute(cmd)
    end
    # -d may return before the HTTP port is up; wait for it (up to 5 minutes).
    @node.execute("for i in $(seq 1 300); do curl -sf '#{@es_endpoint}/_cluster/health' >/dev/null && break; sleep 1; done; " +
                  "curl -s '#{@es_endpoint}/'")
  end

  def stop_es
    # Wait for the process to exit (up to 2 minutes): OpenSearch keeps writing while it shuts down, and removing the
    # temporary directory right after teardown can otherwise fail.
    @node.execute("test -f #{@es_pidfile} && { p=$(cat #{@es_pidfile}); kill $p; for i in $(seq 1 120); do kill -0 $p 2>/dev/null || break; sleep 1; done; } || true")
  end

  def create_index
    @node.copy(selfdir + "app_os/index-settings.json", dirs.tmpdir)
    node_file = dirs.tmpdir + "index-settings.json"
    @node.execute("curl -X PUT '#{@es_endpoint}/product?pretty' -H 'Content-Type: application/json' -d @#{node_file}")
  end

  def benchmark_queries(query_phase, run_filter_queries, clients, params = {})
    if run_filter_queries
      benchmark_query("os_queries-weak_and-filter-10k.json", query_phase, "weak_and_filter", clients, params)
      benchmark_query("os_queries-semantic-filter-10k.json", query_phase, "semantic_filter", clients, params)
      benchmark_query("os_queries-hybrid-filter-10k.json", query_phase, "hybrid_filter", clients, params)
    else
      benchmark_query("os_queries-weak_and-10k.json", query_phase, "weak_and", clients, params)
      benchmark_query("os_queries-semantic-10k.json", query_phase, "semantic", clients, params)
      benchmark_query("os_queries-hybrid-10k.json", query_phase, "hybrid", clients, params)
    end
  end

end
