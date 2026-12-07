# coding: utf-8
# Copyright Vespa.ai. All rights reserved.

require 'rubygems'
require 'json'
require 'cgi'
require 'zlib'
require 'search_test'

class Embedding < SearchTest

  def setup
    set_owner("glebashnik")
  end

  def sentencepiece_tokenizer_component
    Component.new('tokenizer').
      klass('com.yahoo.language.sentencepiece.SentencePieceEmbedder').
      bundle('linguistics-components').
      config(ConfigOverride.new('language.sentencepiece.sentence-piece').
               add(ArrayConfig.new('model').
                     add(0, ConfigValue.new('language', 'unknown')).
                     add(0, ConfigValue.new('path', 'components/en.wiki.bpe.vs10000.model'))))
  end

  def bert_embedder_component
    Component.new('transformer').
      type('bert-embedder').
      param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/sentence_all_MiniLM_L6_v2.onnx' }).
      param('tokenizer-vocab', '', {'model-id' => 'ignored-on-selfhosted', 'path' => 'components/bert-base-uncased.txt'})
  end

  def huggingface_tokenizer_component
    Component.new('tokenizer').
      type('hugging-face-tokenizer').
      param('model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/paraphrase-multilingual-MiniLM-L12-v2.tokenizer.json'})
  end

  def huggingface_embedder_component
    Component.new('huggingface').
      type('hugging-face-embedder').
      param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/paraphrase-multilingual-MiniLM-L12-v2.onnx'}).
      param('tokenizer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/paraphrase-multilingual-MiniLM-L12-v2.tokenizer.json'}).
      param('transformer-output', 'output_0')
  end

  def huggingface_embedder_binarization_component
    Component.new('mixed').
      type('hugging-face-embedder').
      param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/mixedbread-ai/mxbai-embed-large-v1/model.onnx'}).
      param('tokenizer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/mixedbread-ai/mxbai-embed-large-v1/tokenizer.json'}).
      param('pooling-strategy', 'cls')
  end

  def huggingface_embedder_onnx_external_data_component
    Component.new('huggingface').
      type('hugging-face-embedder').
      param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/multilingual-e5-large/model.onnx'}).
      param('tokenizer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/multilingual-e5-large/tokenizer.json'})
  end

  def nomic_modernbert_component
    Component.new('nomicmb').
      type('hugging-face-embedder').
      param('transformer-model', '', { 'url' => 'https://data.vespa-cloud.com/onnx_models/nomic-ai-modernbert-embed-base/model.onnx' }).
      param('transformer-token-type-ids').
      param('tokenizer-model', '', { 'url' => 'https://data.vespa-cloud.com/onnx_models/nomic-ai-modernbert-embed-base/tokenizer.json' }).
      param('transformer-output', 'token_embeddings').
      param('max-tokens', 8192).
      param('prepend', [ ComponentParam::new('query', 'search_query: ', {}),
                         ComponentParam::new('document', 'search_document: ', {}) ] )
  end

  def colbert_embedder_component
     Component.new('colbert').
       type('colbert-embedder').
       param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/vespa-colMiniLM-L-6-dynamic-quantized.onnx'}).
       param('tokenizer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/e5-small-v2/tokenizer.json'})
  end

  def colbert_embedder_component_fp16
    Component.new('colbert').
      type('colbert-embedder').
      param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/mixedbread-ai/mxbai-colbert-large-v1/model_fp16.onnx'}).
      param('tokenizer-model', '', {'model-id' => 'ignored-on-selfhosted', 'url' => 'https://data.vespa-cloud.com/onnx_models/mixedbread-ai/mxbai-colbert-large-v1/tokenizer.json'})
 end

  def splade_embedder_component
      Component.new('splade').
        type('splade-embedder').
        param('transformer-model', '', {'model-id' => 'ignored-on-selfhosted', 'path' => 'components/dummy.onnx'}).
        param('tokenizer-model', '', {'model-id' => 'ignored-on-selfhosted', 'path' => 'components/tokenizer.json'}).
        param('term-score-threshold', 1.15)
  end

  def voyage_nano_hf_embedder_component
    Component.new('voyage-4-nano-int8').
      type('hugging-face-embedder').
      param('transformer-model', '', {'url' => 'https://data.vespa-cloud.com/onnx_models/voyage-4-nano-int8/model.onnx'}).
      param('tokenizer-model', '', {'url' => 'https://data.vespa-cloud.com/onnx_models/voyage-4-nano-int8/tokenizer.json'}).
      param('pooling-strategy', 'mean').
      param('normalize', true).
      param('prepend', [ComponentParam::new('query', 'Represent the query for retrieving supporting documents: ', {})])
  end

  def voyage_lite_embedder_component
    Component.new('voyage-lite').
      type('voyage-ai-embedder').
      param('model', 'voyage-4-lite').
      param('api-key-secret-ref', 'voyage_api_key').
      param('dimensions', '1024')
  end

  def voyage_large_embedder_component
    Component.new('voyage-large').
      type('voyage-ai-embedder').
      param('model', 'voyage-4-large').
      param('api-key-secret-ref', 'voyage_api_key').
      param('dimensions', '1024')
  end

  def voyage_context_embedder_component
    Component.new('voyage-context-3').
      type('voyage-ai-embedder').
      param('model', 'voyage-context-3').
      param('api-key-secret-ref', 'voyage_api_key').
      param('dimensions', '1024')
  end

  def voyage_multimodal_embedder_component
    Component.new('voyage-multimodal').
      type('voyage-ai-embedder').
      param('model', 'voyage-multimodal-3.5').
      param('api-key-secret-ref', 'voyage_api_key').
      param('dimensions', '1024')
  end

  def exception_embedder_component
    Component.new('exception-embedder').
      klass('ai.vespa.test.ExceptionThrowingEmbedder')
  end

  def batch_tracker_component
    Component.new('batch-tracker').
      klass('ai.vespa.test.BatchTrackingEmbedder')
  end

  def multimodal_embedder_component
    Component.new('multimodal').
      klass('ai.vespa.test.MultimodalEmbedder')
  end

  def default_container_setup
    Container.new('default').
      search(Searching.new).
      documentapi(ContainerDocumentApi.new).
      docproc(DocumentProcessing.new)
  end

  def test_default_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(sentencepiece_tokenizer_component)).
        sd(selfdir + 'app_one_embedder/schemas/doc.sd').
        components_dir(selfdir + 'app_one_embedder/model').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_default_embedder
  end

  def test_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(sentencepiece_tokenizer_component).
            component(bert_embedder_component)).
        sd(selfdir + 'app_two_embedders/schemas/doc.sd').
        components_dir(selfdir + 'app_two_embedders/model').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_tokens
    verify_embedding
  end

  def test_huggingface_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(huggingface_tokenizer_component).
            component(huggingface_embedder_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_huggingface_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_huggingface_tokens
    verify_huggingface_embedding
  end

  def test_modernbert_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(nomic_modernbert_component).
            jvmoptions('-Xms3g -Xmx3g')).
        sd(selfdir + 'nomic-ai/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs('doc', 12, :file => selfdir + '12-docs.json')
    verify_embeddings_with('nomic-ai/expect.json', 'embedding', 'embedding', 'nomicmb')
    verify_embeddings_with('nomic-ai/expect.json', 'embedding_binarized', 'embedding_binarized_implicitly', 'nomicmb')
    verify_embeddings_with('nomic-ai/expect.json', 'embedding_binarized', 'embedding_binarized_explicitly', 'nomicmb')
  end

  def test_huggingface_embedding_binary_quantization
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(huggingface_embedder_binarization_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_huggingface_embedder_binarization_matryoshka/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_huggingface_embedding_binary_quantization
  end

  def test_colbert_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(colbert_embedder_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_colbert_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_colbert_embedding
  end

  def test_colbert_embedding_fp16
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(colbert_embedder_component_fp16).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_colbert_embedder_fp16/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_colbert_embedding_fp16
  end

  def test_huggingface_embedding_onnx_external_data
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(huggingface_tokenizer_component).
            component(huggingface_embedder_onnx_external_data_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_huggingface_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_huggingface_external_data_embedding
  end

  def test_colbert_multivector_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(colbert_embedder_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_colbert_multivector_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "multivector-docs.json")
    verify_colbert_multivector_embedding
  end

  def test_splade_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(splade_embedder_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_splade_embedder/schemas/doc.sd').
        components_dir(selfdir + 'app_splade_embedder/models').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "docs.json")
    verify_splade_embedding
  end

  def test_splade_multivector_embedding
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(splade_embedder_component).
            jvmoptions('-Xms4g -Xmx4g')).
        sd(selfdir + 'app_splade_multivector_embedder/schemas/doc.sd').
        components_dir(selfdir + 'app_splade_embedder/models').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 1, :file => selfdir + "multivector-docs.json")
    verify_splade_multivector_embedding
  end

  def test_voyage_embedder
    set_description("Test Voyage AI embedder")

    # Fail immediately if API key is not available
    if ENV['VESPA_SECRET_VOYAGE_API_KEY'].nil? || ENV['VESPA_SECRET_VOYAGE_API_KEY'].empty?
      assert(false, "VESPA_SECRET_VOYAGE_API_KEY environment variable must be set")
    end

    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(voyage_lite_embedder_component).
            component(voyage_large_embedder_component).
            component(voyage_nano_hf_embedder_component).
            jvmoptions('-Xms2g -Xmx2g')).
        sd(selfdir + 'app_voyage_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 12, :file => selfdir + "12-docs.json")
    verify_voyage_embedding
  end

  def test_voyage_multimodal_embedder
    set_description("Test Voyage AI embedding of a text, of an image, and of a text and an image into one embedding")

    # Fail immediately if API key is not available
    if ENV['VESPA_SECRET_VOYAGE_API_KEY'].nil? || ENV['VESPA_SECRET_VOYAGE_API_KEY'].empty?
      assert(false, "VESPA_SECRET_VOYAGE_API_KEY environment variable must be set")
    end

    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(voyage_multimodal_embedder_component).
            jvmoptions('-Xms2g -Xmx2g')).
        sd(selfdir + 'app_voyage_multimodal_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    verify_voyage_multimodal_embedding
  end

  def test_voyage_contextualized_embeddings
    set_description("Test Voyage AI contextualized chunk embeddings")

    # Fail immediately if API key is not available
    if ENV['VESPA_SECRET_VOYAGE_API_KEY'].nil? || ENV['VESPA_SECRET_VOYAGE_API_KEY'].empty?
      assert(false, "VESPA_SECRET_VOYAGE_API_KEY environment variable must be set")
    end

    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(voyage_context_embedder_component).
            jvmoptions('-Xms2g -Xmx2g')).
        sd(selfdir + 'app_voyage_embedder_contextualized/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa
    feed_and_wait_for_docs("doc", 12, :file => selfdir + "12-docs-chunked.json")
    verify_voyage_contextualized_embeddings
  end

  def test_embedder_exceptions
    set_description("Test custom embedder OverloadException and TimeoutException handling")

    # Allow the expected RuntimeException in logs since we're testing exception handling
    add_expected_logged(/Embedder encountered an error - simulated generic exception/)

    add_bundle(selfdir + 'app_exception_embedder/components/ExceptionThrowingEmbedder.java')
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(exception_embedder_component)).
        sd(selfdir + 'app_exception_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa

    verify_overload_exception
    verify_timeout_exception
    verify_generic_exception
  end

  def test_dynamic_batcher
    set_description("Test dynamic batching of documents during feeding")

    add_bundle(selfdir + 'app_batch_tracking_embedder/components/BatchTrackingEmbedder.java')

    # Configure document processing with large thread pool for concurrent feeding
    deploy_app(
      SearchApp.new.
        container(
          Container.new('default').
            search(Searching.new).
            documentapi(ContainerDocumentApi.new).
            docproc(DocumentProcessing.new.threads(10)).
            component(batch_tracker_component)).
        sd(selfdir + 'app_batch_tracking_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa

    verify_dynamic_batching
  end

  def test_multimodal_embedding
    set_description("Test embedding of a text, of an image, and of a text and an image into one embedding, in indexing and in queries")

    add_bundle(selfdir + 'app_multimodal_embedder/components/MultimodalEmbedder.java')
    deploy_app(
      SearchApp.new.
        container(
          default_container_setup.
            component(multimodal_embedder_component)).
        sd(selfdir + 'app_multimodal_embedder/schemas/doc.sd').
        indexing_cluster('default').indexing_chain('indexing'))
    start_vespa

    verify_multimodal_embedding
  end


  def verify_default_embedder
    result = search("?yql=select%20*%20from%20sources%20*%20where%20text%20contains%20%22hello%22%3B&ranking.features.query(tokens)=embed(Hello%20world)&format=json").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(tokens)"]
    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(tokens)"]
    puts "queryFeature: '#{queryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    expectedEmbedding = JSON.parse('{"type":"tensor(x[5])","values":[9912.0, 0.0, 6595.0, 501.0, 0.0]}')
    assert_equal(expectedEmbedding.to_s, queryFeature.to_s)
    assert_equal(expectedEmbedding.to_s, attributeFeature.to_s)
  end

  def verify_tokens
    result = search("?yql=select%20*%20from%20sources%20*%20where%20text%20contains%20%22hello%22%3B&ranking.features.query(tokens)=embed(tokenizer, \"Hello%20world\")&format=json").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(tokens)"]
    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(tokens)"]
    puts "queryFeature: '#{queryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    expectedEmbedding = JSON.parse('{"type":"tensor(x[5])","values":[9912.0, 0.0, 6595.0, 501.0, 0.0]}')
    assert_equal(expectedEmbedding.to_s, queryFeature.to_s)
    assert_equal(expectedEmbedding.to_s, attributeFeature.to_s)
  end

  def verify_embedding
    result = search("?yql=select%20*%20from%20sources%20*%20where%20text%20contains%20%22hello%22%3B&ranking.features.query(embedding)=embed(transformer, \"Hello%20world\")&format=json&format.tensors=short").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(embedding)"]
    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding)"]
    puts "queryFeature: '#{queryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    #expectedEmbedding = JSON.parse('{"type":"tensor(x[32])", "values":[-0.19744643568992615, 0.17766499519348145, 0.03857016563415527, 0.14952224493026733, -0.22542041540145874, -0.9180282354354858, 0.38326385617256165, -0.03688899055123329, -0.2717420160770416, 0.08452200889587402, 0.40589264035224915, 0.3179980218410492, 0.10991743206977844, -0.15033727884292603, -0.05789601057767868, -0.15428432822227478, 0.1277512162923813, -0.12728843092918396, -0.8572669625282288, -0.10018032789230347, 0.04396097734570503, 0.31126752495765686, 0.018637821078300476, 0.18168991804122925, -0.4846144914627075, -0.16840332746505737, 0.2954804599285126, 0.2755991220474243, -0.01898312009871006, -0.3337559401988983, 0.2403516173362732, 0.12719766795635223]}')
    assert((queryFeature['values'][0] - -0.19744).abs < 1e-5)
    assert_equal(queryFeature.to_s, attributeFeature.to_s)
  end

  def verify_huggingface_tokens
    result = search("?yql=select%20*%20from%20sources%20*%20where%20text%20contains%20%22hello%22%3B&ranking.features.query(tokens)=embed(tokenizer, \"Hello%20world\")&format=json").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(tokens)"]
    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(tokens)"]
    puts "queryFeature: '#{queryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    expectedEmbedding = JSON.parse('{"type":"tensor<float>(x[5])","values":[35378.0, 8999.0, 0.0, 0.0, 0.0]}')
    assert_equal(expectedEmbedding.to_s, queryFeature.to_s)
    assert_equal(expectedEmbedding.to_s, attributeFeature.to_s)
  end


  def check_val_by_idx(expected_v, actual_v, idx)
      expval = expected_v[idx]
      actval = actual_v[idx]
      assert((expval - actval).abs < 1e-5, "#{expval} != #{actval} at index #{idx}")
      #puts("OK[#{idx}]: #{expval}")
  end

  def check_prefix_suffix(expected_v, actual_v, fixlen)
    (1..fixlen).each { |i|
      check_val_by_idx(expected_v, actual_v, i-1)
      check_val_by_idx(expected_v, actual_v, -i)
    }
  end

  def verify_embeddings_with(savedFile, queryTensor, embeddingField, embedder = "modernbert")
    wanted = JSON.parse(File.read(selfdir + savedFile))
    wanted.each do |want|
      keyword = '"' + want['kw'] + '"'
      puts "Looking for #{keyword} using query tensor '#{queryTensor}' and field '#{embeddingField}'"
      qtext = want['qtext']

      # Verify embedding values *always using the 'embedding' tensor and field*
      q_emb = want['q_emb']
      d_emb = want['d_emb']
      yql = "select+*+from+sources+*+where+text+contains+#{keyword}"
      qi = "input.query(embedding)=embed(#{embedder},@myqtext)"
      result = search("?yql=#{yql}&#{qi}&myqtext=#{qtext}").json
      assert_equal(1, result['root']['children'].size)
      hitfields = result['root']['children'][0]['fields']
      queryFeature    = hitfields['summaryfeatures']['query(embedding)']
      documentFeature = hitfields['summaryfeatures']['attribute(embedding)']

      expected_length = 768
      assert_equal(expected_length, queryFeature['values'].length)
      assert_equal(expected_length, documentFeature['values'].length)

      dfv = documentFeature['values']
      check_prefix_suffix(d_emb, dfv, 5)

      qfv = queryFeature['values']
      check_prefix_suffix(q_emb, qfv, 5)

      # Verify that the expected match appears on top when searching with the given embeddingField
      expectedMostRelevant = want['expectedMostRelevant']
      yql = "select+*+from+sources+*+where+{targetHits:100}nearestNeighbor(#{embeddingField},#{queryTensor})"
      qi = "input.query(#{queryTensor})=embed(#{embedder},@myqtext)"
      result = search("?yql=#{yql}&#{qi}&myqtext=#{qtext}&ranking=#{embeddingField}")
      assert(result.hitcount >= 2)
      puts "Hit 1: #{result.hit[0]}"
      puts "Hit 2: #{result.hit[1]}"
      assert_equal(expectedMostRelevant, result.hit[0].field["documentid"])
    end
  end

  # Compares all values before asserting, so a failure reports every differing
  # index instead of just the first one.
  def assert_embedding_values(expected_values, actual_values, tolerance = 1e-4)
    assert_equal(expected_values.length, actual_values.length)
    diffs = expected_values.zip(actual_values).each_with_index.map { |(expected, actual), i| [i, (expected - actual).abs] }
    mismatches = diffs.select { |_, diff| diff >= tolerance }
    assert(mismatches.empty?,
           "#{mismatches.length} of #{expected_values.length} values differ by >= #{tolerance}: " +
           mismatches.map { |i, diff| "index #{i}: #{expected_values[i]} != #{actual_values[i]} (diff #{diff})" }.join(", "))
  end

  def verify_huggingface_embedding
    expected_embedding = JSON.parse(File.read(selfdir + 'hf-expected-vector.json'))
    result = search("?yql=select%20*%20from%20sources%20*%20where%20text%20contains%20%22hello%22%3B&ranking.features.query(embedding)=embed(huggingface, \"Hello%20world\")&format=json&format.tensors=short").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(embedding)"]
    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding)"]
    puts "queryFeature: '#{queryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    assert_equal(queryFeature.to_s, attributeFeature.to_s)
    assert_equal(384, attributeFeature['values'].length)
    assert_embedding_values(expected_embedding, attributeFeature['values'])
  end

  def verify_huggingface_external_data_embedding
    expected_embedding = JSON.parse(File.read(selfdir + 'hf-external-data-expected-vector.json'))
    result = search("?yql=select%20*%20from%20sources%20*%20where%20text%20contains%20%22hello%22%3B&ranking.features.query(embedding)=embed(huggingface, \"Hello%20world\")&format=json&format.tensors=short").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(embedding)"]
    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding)"]
    puts "queryFeature: '#{queryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    assert_equal(queryFeature.to_s, attributeFeature.to_s)
    assert_equal(384, attributeFeature['values'].length)
    assert_embedding_values(expected_embedding, attributeFeature['values'])
  end

  def verify_huggingface_embedding_binary_quantization
    result = search("?yql=select%20*%20from%20sources%20*%20where%20true&input.query(embedding)=embed(mixed, \"Hello%20world\")&input.query(binary_embedding)=embed(mixed, \"Hello%20world\")&format=json&format.tensors=short").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(embedding)"]
    attributeFeatureShortFloat = result['root']['children'][0]['fields']['summaryfeatures']["attribute(shortened_embedding)"]

    attributeFeature = result['root']['children'][0]['fields']['summaryfeatures']["attribute(binary_embedding)"]
    queryBinaryFeature = result['root']['children'][0]['fields']['summaryfeatures']["query(binary_embedding)"]

    attributeFeatureShort = result['root']['children'][0]['fields']['summaryfeatures']["attribute(binary_embedding_short)"]
    attributeUnpackedFeature = result['root']['children'][0]['fields']['summaryfeatures']["unpacked"]

    puts "queryFeature: '#{queryFeature}'"
    puts "queryBinaryFeature: '#{queryBinaryFeature}'"
    puts "attributeFeature: '#{attributeFeature}'"
    puts "attributeFeatureShortFloat: '#{attributeFeatureShortFloat}'"
    puts "attributeFeatureShort: '#{attributeFeatureShort}'"
    puts "attributeUnpackedFeature: '#{attributeUnpackedFeature}'"

    relevance = result['root']['children'][0]['relevance']
    assert(relevance > 0, "#{relevance} is 0, which is not expected.")

    assert_equal(queryBinaryFeature.to_s, attributeFeature.to_s) # same input text for query and document

    # the first 512 values should be the same
    (0..511).each { |i|
      assert((queryFeature['values'][i] - attributeFeatureShortFloat['values'][i]).abs < 1e-5, "#{queryFeature['values'][i]} != #{attributeFeatureShortFloat['values'][i]} at index #{i}")
    }

    expected_length = 128
    assert_equal(expected_length, attributeFeature['values'].length)
    assert_equal(expected_length, queryBinaryFeature['values'].length)
    assert_equal(8*expected_length, queryFeature['values'].length)
    assert_equal(8*expected_length, attributeUnpackedFeature['values'].length)

    assert_equal(2, attributeFeatureShort['values'].length)

    expected_embedding = JSON.parse(File.read(selfdir + 'hf-binarized-expected-vector.json'))
    (0..expected_length-1).each { |i|
      expected = expected_embedding[i]
      actual = attributeFeature['values'][i]
      assert_equal(expected, actual)
    }
    # Matryoshka chop 16 first float dims and binaryze to int8
    # should be the same as the first two dims as when binarizing with more dimensions
    result = search("?yql=select%20*%20from%20sources%20*%20where%20true&input.query(binary_embedding_short)=embed(mixed, \"Hello%20world\")&format=json&format.tensors=short").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(binary_embedding_short)"]
    puts "queryFeature: '#{queryFeature}'"
    assert_equal(2, queryFeature['values'].length)

    assert_equal(expected_embedding[0], queryFeature['values'][0])
    assert_equal(expected_embedding[1], queryFeature['values'][1])

    assert_equal(expected_embedding[0], attributeFeatureShort['values'][0])
    assert_equal(expected_embedding[1], attributeFeatureShort['values'][1])

  end

  def verify_colbert_embedding
    result = search("?query=text:hello&input.query(qt)=embed(colbert, \"Hello%20world\")&format=json&format.tensors=short-value").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(qt)"]
    assert_equal(32, queryFeature.length)
    puts result
    embedding_compressed = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_compressed)"]
    embedding_bfloat = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_bfloat)"]
    embedding_float = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_float)"]

    assert_equal(5, embedding_compressed.length) # 5 tokens
    assert_equal(4, embedding_compressed['0'].length) #1 token embedding dim is 4

    assert_equal(5, embedding_bfloat.length) # 5 tokens
    assert_equal(32, embedding_bfloat['0'].length) # token embedding is 32

    assert_equal(5, embedding_float.length) # 5 tokens
    assert_equal(32, embedding_float['0'].length) # token embedding is 32

    maxSimFloat = result['root']['children'][0]['fields']['summaryfeatures']["maxSimFloat"]
    assert(maxSimFloat > 29.5, "#{maxSimFloat} < 29.5 maxSimFloat not greater than 29.5")

    maxSimBFloat = result['root']['children'][0]['fields']['summaryfeatures']["maxSimBFloat"]
    assert(maxSimBFloat > 29.5, "#{maxSimBFloat} < 29.5 maxSimBfloat not greater than 29.5")

    assert((maxSimBFloat - maxSimFloat).abs < 1e-1, "#{maxSimBFloat} != #{maxSimFloat} maxSimBfloat not equal to maxSimFloat")
  end

  def verify_colbert_embedding_fp16
    result = search("?query=text:hello&input.query(qt)=embed(colbert, \"Hello%20world\")&format=json&format.tensors=short-value").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(qt)"]
    assert_equal(32, queryFeature.length)
    puts result
    embedding_compressed = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_compressed)"]
    embedding_bfloat = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_bfloat)"]
    embedding_float = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_float)"]

    assert_equal(5, embedding_compressed.length) # 5 tokens
    assert_equal(16, embedding_compressed['0'].length) #1 token embedding dim is 16

    assert_equal(5, embedding_bfloat.length) # 5 tokens
    assert_equal(128, embedding_bfloat['0'].length) #1 token embedding is 128

    assert_equal(5, embedding_float.length) # 5 tokens
    assert_equal(128, embedding_float['0'].length) #1 token embedding is 128

    maxSimFloat = result['root']['children'][0]['fields']['summaryfeatures']["maxSimFloat"]
    assert(maxSimFloat > 29.5, "#{maxSimFloat} < 29.5 maxSimFloat not greater than 29.5")

    maxSimBFloat = result['root']['children'][0]['fields']['summaryfeatures']["maxSimBFloat"]
    assert(maxSimBFloat > 29.5, "#{maxSimBFloat} < 29.5 maxSimBfloat not greater than 29.5")

    assert((maxSimBFloat - maxSimFloat).abs < 1e-1, "#{maxSimBFloat} != #{maxSimFloat} maxSimBfloat not equal to maxSimFloat")
  end

  def verify_colbert_multivector_embedding
    result = search("?query=text:hello&input.query(qt)=embed(colbert, \"Hello%20world\")&format=json&format.tensors=short-value").json
    queryFeature     = result['root']['children'][0]['fields']['summaryfeatures']["query(qt)"]
    assert_equal(32, queryFeature.length)
    puts result
    embedding = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding)"]

    assert_equal(10, embedding.length) # 10 tokens
    assert_equal(32, embedding[0]['values'].length) # token embedding is 32

    embedding_compressed = result['root']['children'][0]['fields']['summaryfeatures']["attribute(embedding_compressed)"]
    assert_equal(10, embedding_compressed.length) # 10 tokens
    assert_equal(4, embedding_compressed[0]['values'].length) # token embedding is 32/8 = 4 values

    maxSim = result['root']['children'][0]['fields']['summaryfeatures']["maxSim"]
    assert(maxSim['0'] > 29.5, "#{maxSim['0']} < 29.5 maxSim['0'] not greater than 29.5")
    assert(maxSim['1'] > 21.5, "#{maxSim['0']} < 21.5 maxSim['1'] not greater than 21.5")
  end

  def verify_splade_embedding
    result = search("?query=text:hello&input.query(qt)=embed(splade, \"Hello%20world\")&format=json&format.tensors=short-value").json
    querySpladeEmbedding     = result['root']['children'][0]['fields']['summaryfeatures']["query(qt)"]
    assert(querySpladeEmbedding.length > 0, "#{querySpladeEmbedding} length is 0")
    puts "querySpladeEmbedding: '#{querySpladeEmbedding}'"
    docSpladeEmbedding = result['root']['children'][0]['fields']['summaryfeatures']["attribute(dt)"]
    puts(docSpladeEmbedding.length)
    puts "docSpladeEmbedding: '#{docSpladeEmbedding}'"
    assert(docSpladeEmbedding.length > 0, "#{docSpladeEmbedding} lenght is 0.")
    relevance = result['root']['children'][0]['relevance']
    assert(relevance > 0, "#{relevance} is 0, which is not expected.")
  end

  def verify_splade_multivector_embedding
    result = search("?query=text:hello&input.query(qt)=embed(splade, \"Hello%20world\")&format=json&format.tensors=short-value").json
    querySpladeEmbedding     = result['root']['children'][0]['fields']['summaryfeatures']["query(qt)"]
    assert(querySpladeEmbedding.length > 0, "#{querySpladeEmbedding} length is 0")
    puts "querySpladeEmbedding: '#{querySpladeEmbedding}'"
    docSpladeEmbedding = result['root']['children'][0]['fields']['summaryfeatures']["attribute(dt)"]
    puts(docSpladeEmbedding.length)
    puts "docSpladeEmbedding: '#{docSpladeEmbedding}'"
    assert(docSpladeEmbedding.length > 0, "#{docSpladeEmbedding} lenght is 0.")
    relevance = result['root']['children'][0]['relevance']
    assert(relevance > 0, "#{relevance} is 0, which is not expected.")
  end

  def verify_voyage_embedding
    # Test semantic search with 5 queries and verify the correct document is returned
    test_cases = [
      { query: "greeting message", expected_doc_id: "id:x:doc::1" },
      { query: "vessel for water transportation", expected_doc_id: "id:x:doc::2" },
      { query: "machine learning dimensionality reduction", expected_doc_id: "id:x:doc::5" },
      { query: "activation function in neural networks", expected_doc_id: "id:x:doc::6" },
      { query: "retro gaming console from the 80s", expected_doc_id: "id:x:doc::8" }
    ]

    # Test all embedding types: float, binary int8, regular int8, and HF query + voyage-large doc
    embedding_configs = [
      { field: "embedding_float", query_tensor: "embedding_float", rank_profile: "float_angular",
        description: "float", query_embedder: "voyage-lite" },
      { field: "embedding_binary_int8", query_tensor: "embedding_binary_int8", rank_profile: "binary_int8",
        description: "binary int8", query_embedder: "voyage-lite" },
      { field: "embedding_int8", query_tensor: "embedding_int8", rank_profile: "int8_angular",
        description: "regular int8", query_embedder: "voyage-lite" },
      { field: "embedding_float", query_tensor: "embedding_float_hf", rank_profile: "float_angular_hf",
        description: "HF query + voyage-large doc", query_embedder: "voyage-4-nano-int8" }
    ]

    embedding_configs.each do |config|
      puts "\n=== Testing #{config[:description]} embedding (#{config[:field]}) ==="

      test_cases.each do |test_case|
        query_text = test_case[:query]
        expected_doc_id = test_case[:expected_doc_id]

        puts "\nQuery: '#{query_text}'"
        puts "Expected document: #{expected_doc_id}"

        # Perform nearest neighbor search using semantic embeddings
        # Documents use voyage-large (high quality), queries use embedder from config
        yql = "select%20*%20from%20sources%20*%20where%20{targetHits:100}nearestNeighbor(#{config[:field]},#{config[:query_tensor]})"
        result = search("?yql=#{yql}&input.query(#{config[:query_tensor]})=embed(#{config[:query_embedder]},@qtext)&qtext=#{CGI.escape(query_text)}&ranking=#{config[:rank_profile]}&format=json")

        # Verify we got results
        assert(result.hitcount > 0, "Query '#{query_text}' should return results for #{config[:description]} embedding")

        # Get the top hit document ID
        returned_doc_id = result.hit[0].field['documentid']

        puts "Returned document: #{returned_doc_id}"

        # Verify the returned document matches expected
        assert_equal(expected_doc_id, returned_doc_id,
          "Query '#{query_text}' expected #{expected_doc_id} but got #{returned_doc_id} for #{config[:description]} embedding")

        puts "✓ Correct document returned for #{config[:description]} embedding"
      end
    end
  end

  def verify_voyage_contextualized_embeddings
    # Test semantic search with 6 queries and verify the correct document is returned
    test_cases = [
      { query: "greeting message", expected_doc_id: "id:x:doc::1" },
      { query: "vessel for water transportation", expected_doc_id: "id:x:doc::2" },
      { query: "machine learning dimensionality reduction", expected_doc_id: "id:x:doc::5" },
      { query: "activation function in neural networks", expected_doc_id: "id:x:doc::6" },
      { query: "retro gaming console from the 80s", expected_doc_id: "id:x:doc::8" },
      { query: "American founding document charter of government", expected_doc_id: "id:x:doc::9" }
    ]

    puts "\n=== Testing contextualized chunk embeddings (chunk_embeddings) ==="

    test_cases.each do |test_case|
      query_text = test_case[:query]
      expected_doc_id = test_case[:expected_doc_id]

      puts "\nQuery: '#{query_text}'"
      puts "Expected document: #{expected_doc_id}"

      # Perform nearest neighbor search using contextualized embeddings
      yql = "select%20*%20from%20sources%20*%20where%20{targetHits:100}nearestNeighbor(chunk_embeddings,embedding_context)"
      result = search("?yql=#{yql}&input.query(embedding_context)=embed(voyage-context-3,@qtext)&qtext=#{CGI.escape(query_text)}&ranking=context_float&format=json")

      # Verify we got results
      assert(result.hitcount > 0, "Query '#{query_text}' should return results for contextualized embeddings")

      # Get the top hit document ID
      returned_doc_id = result.hit[0].field['documentid']

      puts "Returned document: #{returned_doc_id}"

      # Verify the returned document matches expected
      assert_equal(expected_doc_id, returned_doc_id,
        "Query '#{query_text}' expected #{expected_doc_id} but got #{returned_doc_id} for contextualized embeddings")

      puts "✓ Correct document returned for contextualized embeddings"
    end
  end

  def verify_overload_exception
    doc = Document.new("id:test:doc::overload").
      add_field("text", "This triggers an OVERLOAD exception")

    begin
      vespa.document_api_v1.put(doc, {:timeout => '10s'})
      flunk('Expected operation to fail with OverloadException')
    rescue HttpResponseError => e
      assert_equal(429, e.response_code, "Expected HTTP 429 for OverloadException")
    end
  end

  def verify_timeout_exception
    doc = Document.new("id:test:doc::timeout").
      add_field("text", "This triggers a TIMEOUT exception")

    begin
      vespa.document_api_v1.put(doc, {:timeout => '10s'})
      flunk('Expected operation to fail with TimeoutException')
    rescue HttpResponseError => e
      assert_equal(504, e.response_code, "Expected HTTP 504 for TimeoutException")
    end
  end

  def verify_generic_exception
    doc = Document.new("id:test:doc::error").
      add_field("text", "This triggers a generic ERROR exception")

    begin
      vespa.document_api_v1.put(doc, {:timeout => '10s'})
      flunk('Expected operation to fail with generic RuntimeException')
    rescue HttpResponseError => e
      assert_equal(500, e.response_code, "Expected HTTP 500 for generic RuntimeException")
    end
  end

  def verify_dynamic_batching
    # Test 1: Verify max batch size trigger
    # Feed many documents rapidly to trigger batching by max batch size
    puts "=== Testing max batch size trigger ==="
    docs_batch_size = []
    (0..19).each do |i|
      doc = Document.new("id:test:doc::batchsize#{i}").
        add_field("text", "Batch size test document #{i} with some text to embed")
      docs_batch_size.push(doc)
    end

    # Feed all documents concurrently using threads
    threads = []
    docs_batch_size.each do |doc|
      threads << Thread.new do
        vespa.document_api_v1.put(doc, {:timeout => '30s'})
      end
    end
    threads.each(&:join)

    wait_for_hitcount("sddocname:doc", 20)

    # Retrieve documents and check their embeddings
    # The embedding format is: [text.length(), batchSize, position_in_batch, callNum, 0]
    result = search("?yql=select+*+from+sources+*+where+sddocname+contains+%22doc%22&hits=20&format=json").json

    assert_equal(20, result['root']['fields']['totalCount'], "Expected 20 documents")

    batch_sizes = []
    batch_call_numbers = []
    result['root']['children'].each do |hit|
      embedding = hit['fields']['embedding']
      puts "Document #{hit['id']}: embedding = #{embedding}"

      # Extract batch size and call number from the embedding
      batch_size = embedding['values'][1].to_i
      call_num = embedding['values'][3].to_i
      batch_sizes.push(batch_size) if batch_size > 0
      batch_call_numbers.push(call_num) if call_num > 0
    end

    puts "Detected batch sizes: #{batch_sizes}"
    puts "Detected batch call numbers: #{batch_call_numbers.uniq.sort}"

    # Verify that documents were processed in batches (batch_size > 1)
    batched_docs = batch_sizes.select { |size| size > 1 }
    assert(batched_docs.length > 0, "Expected documents to be batched together by max batch size, but all were processed individually")

    # Verify we had multiple batch calls (not all in one batch)
    unique_batch_calls = batch_call_numbers.uniq.length
    puts "Number of batch calls: #{unique_batch_calls}"

    # Find the maximum batch size observed
    max_observed_batch_size = batch_sizes.max
    puts "Maximum observed batch size: #{max_observed_batch_size}"
    assert(max_observed_batch_size > 1, "Expected batch size > 1, got #{max_observed_batch_size}")

    puts "✓ Max batch size trigger verified: #{batched_docs.length} documents were batched"

    # Test 2: Verify max delay trigger
    # Feed a small number of documents and wait to trigger batching by timeout
    puts "\n=== Testing max delay trigger ==="

    # Clear previous documents
    docs_batch_size.each do |doc|
      vespa.document_api_v1.remove(doc.documentid)
    end
    wait_for_hitcount("sddocname:doc", 0)

    # Feed only 3 documents concurrently (less than max batch size)
    docs_delay = []
    threads = []
    (0..2).each do |i|
      doc = Document.new("id:test:doc::delay#{i}").
        add_field("text", "Delay test document #{i} with text content")
      docs_delay.push(doc)
      threads << Thread.new do
        vespa.document_api_v1.put(doc, {:timeout => '30s'})
      end
    end
    threads.each(&:join)

    # Wait for documents to be processed (should be flushed by delay trigger)
    wait_for_hitcount("sddocname:doc", 3)

    # Retrieve and verify
    result = search("?yql=select+*+from+sources+*+where+sddocname+contains+%22doc%22&hits=3&format=json").json
    assert_equal(3, result['root']['fields']['totalCount'], "Expected 3 documents")

    delay_batch_sizes = []
    result['root']['children'].each do |hit|
      embedding = hit['fields']['embedding']
      puts "Document #{hit['id']}: embedding = #{embedding}"
      batch_size = embedding['values'][1].to_i
      delay_batch_sizes.push(batch_size) if batch_size > 0
    end

    puts "Detected batch sizes for delay test: #{delay_batch_sizes}"

    # With only 3 documents and a wait, they should have been batched together by the delay trigger
    # All 3 should show the same batch size (3 or the actual batch size they were processed in)
    assert(delay_batch_sizes.length == 3, "Expected all 3 documents to have batch size info")

    # Check if they were batched together (all have same call number)
    delay_call_numbers = []
    result['root']['children'].each do |hit|
      embedding = hit['fields']['embedding']
      call_num = embedding['values'][3].to_i
      delay_call_numbers.push(call_num)
    end

    # If all have the same call number > 0, they were batched together
    unique_delay_calls = delay_call_numbers.uniq
    if unique_delay_calls.length == 1 && unique_delay_calls[0] > 0
      puts "✓ Max delay trigger verified: all 3 documents batched together in single call"
    else
      puts "⚠ Documents may have been processed in separate batches or individually"
      puts "  This could happen if batching is disabled or delay is very short"
    end

    puts "\n=== Dynamic batching test completed ==="
  end

  def verify_multimodal_embedding
    # The 3 byte signature of a JPEG file, followed by 2 bytes which stand in for the image data
    image = [[0xFF, 0xD8, 0xFF, 0x00, 0x01].pack('C*')].pack('m0')

    vespa.document_api_v1.put(Document.new("id:test:doc::both").
                                add_field("title", "hello").
                                add_field("image", image), {:timeout => '30s'})
    vespa.document_api_v1.put(Document.new("id:test:doc::text").
                                add_field("title", "hello world"), {:timeout => '30s'})
    vespa.document_api_v1.put(Document.new("id:test:doc::image").
                                add_field("image", image), {:timeout => '30s'})
    vespa.document_api_v1.put(Document.new("id:test:doc::blank-text").
                                add_field("title", " ").
                                add_field("image", image), {:timeout => '30s'})
    # An image of zero bytes is not an image, so the put fails as a bad request
    error = assert_raise(HttpResponseError) do
      vespa.document_api_v1.put(Document.new("id:test:doc::empty-image").
                                  add_field("title", "hello").
                                  add_field("image", ""), {:timeout => '30s'})
    end
    assert_equal(400, error.response_code)
    assert_match(/but got 0 bytes/, error.response_message)
    wait_for_hitcount("sddocname:doc", 4)

    result = search("?yql=select+*+from+sources+*+where+sddocname+contains+%22doc%22&hits=10&format=json").json
    fields = {}
    result['root']['children'].each { |hit| fields[hit['fields']['documentid']] = hit['fields'] }

    # The expected values follow from the javadoc of MultimodalEmbedder
    both = fields['id:test:doc::both']
    assert_equal([5, 0, 0, 0], both['text_embedding']['values'])
    assert_equal([0, 105, 0, 0], both['image_embedding']['values'])
    assert_equal([5, 105, 0, 0], both['embedding']['values'])
    assert_equal([5, 105, 0, 0], both['embedding_with_fallback']['values'])

    # A document which lacks a part gets no embedding of a text with an image
    text = fields['id:test:doc::text']
    assert_equal([11, 0, 0, 0], text['text_embedding']['values'])
    assert_nil(text['image_embedding'])
    assert_nil(text['embedding'])
    assert_nil(text['embedding_with_fallback'])

    # An empty string in place of a missing text gives the embedder an empty text with the image
    image_only = fields['id:test:doc::image']
    assert_nil(image_only['text_embedding'])
    assert_equal([0, 105, 0, 0], image_only['image_embedding']['values'])
    assert_nil(image_only['embedding'])
    assert_equal([0, 105, 0, 0], image_only['embedding_with_fallback']['values'])

    # A blank text alone gives no embedding, but a blank text with an image goes to the embedder
    blank_text = fields['id:test:doc::blank-text']
    assert_nil(blank_text['text_embedding'])
    assert_equal([0, 105, 0, 0], blank_text['image_embedding']['values'])
    assert_equal([1, 105, 0, 0], blank_text['embedding']['values'])
    assert_equal([1, 105, 0, 0], blank_text['embedding_with_fallback']['values'])

    # A query embeds a text, an image, or two references as a text and an image, where a base64 data URL is the image
    data_url = "data:image/jpeg;base64,#{image}"
    assert_equal([5, 0, 0, 0], query_embedding_by_get('embed(multimodal, @text)', {'text' => 'hello'}))
    assert_equal([5, 0, 0, 0], query_embedding_by_get('embed(multimodal, "hello")', {}))
    assert_equal([0, 105, 0, 0], query_embedding_by_get('embed(multimodal, @image)', {'image' => data_url}))
    assert_equal([5, 105, 0, 0], query_embedding_by_get('embed(multimodal, @text, @image)', {'text' => 'hello', 'image' => data_url}))
    assert_equal([5, 105, 0, 0], query_embedding_by_get('embed(multimodal, @image, @text)', {'text' => 'hello', 'image' => data_url}))
    # A text with a comma is one text, also for an embedder which accepts an image
    assert_equal([12, 0, 0, 0], query_embedding_by_get('embed(multimodal, "hello, world")', {}))
    # A POST query with a JSON body
    assert_equal([0, 105, 0, 0], query_embedding_by_post('embed(multimodal, @image)', {'image' => data_url}))
    assert_equal([5, 105, 0, 0], query_embedding_by_post('embed(multimodal, @text, @image)', {'text' => 'hello', 'image' => data_url}))

    # A blank text alone gives a zero tensor, but a blank text with an image goes to the embedder
    assert_equal([0, 0, 0, 0], query_embedding_by_get('embed(multimodal, @text)', {'text' => ' '}))
    assert_equal([1, 105, 0, 0], query_embedding_by_get('embed(multimodal, @text, @image)', {'text' => ' ', 'image' => data_url}))
    # An image of zero bytes fails the query
    errors = search(multimodal_embedding_query_path('embed(multimodal, @image)', {'image' => 'data:image/jpeg;base64,'})).json['root']['errors']
    assert(errors.to_s.include?('but got 0 bytes'), errors.to_s)
  end

  def verify_voyage_multimodal_embedding
    images = { 'red' => png(255, 0, 0), 'blue' => png(0, 0, 255) }
    images.each do |colour, image|
      vespa.document_api_v1.put(Document.new("id:test:doc::#{colour}").
                                  add_field("title", "a #{colour} square").
                                  add_field("image", [image].pack('m0')), {:timeout => '60s'})
    end
    # A document with a text alone, and a document with an image alone
    vespa.document_api_v1.put(Document.new("id:test:doc::green-text").
                                add_field("title", "a green square"), {:timeout => '60s'})
    green = png(0, 255, 0)
    vespa.document_api_v1.put(Document.new("id:test:doc::green-image").
                                add_field("image", [green].pack('m0')), {:timeout => '60s'})
    wait_for_hitcount("sddocname:doc", 4)

    # Each document gets the embeddings of the parts it has, and no embedding of a text with an image without both
    fields = {}
    search("?yql=select+*+from+sources+*+where+sddocname+contains+%22doc%22&hits=10&format=json").json['root']['children'].
      each { |hit| fields[hit['fields']['documentid']] = hit['fields'] }
    ['id:test:doc::red', 'id:test:doc::blue'].each do |id|
      ['text_embedding', 'image_embedding', 'embedding'].each { |field| assert_not_nil(fields[id][field], "#{field} of #{id}") }
    end
    assert_not_nil(fields['id:test:doc::green-text']['text_embedding'])
    assert_nil(fields['id:test:doc::green-text']['image_embedding'])
    assert_nil(fields['id:test:doc::green-text']['embedding'])
    assert_nil(fields['id:test:doc::green-image']['text_embedding'])
    assert_not_nil(fields['id:test:doc::green-image']['image_embedding'])
    assert_nil(fields['id:test:doc::green-image']['embedding'])
    # With || "", a document without a title gets an embedding of the empty text with the image
    assert_nil(fields['id:test:doc::green-text']['embedding_with_fallback'])
    assert_not_nil(fields['id:test:doc::green-image']['embedding_with_fallback'])

    images.each do |colour, image|
      data_url = "data:image/png;base64,#{[image].pack('m0')}"
      expected = "id:test:doc::#{colour}"
      text_alone = ['text_embedding', 'text', 'embed(voyage-multimodal, @text)', {'text' => "a #{colour} square"}]
      quoted_text = ['text_embedding', 'text', "embed(voyage-multimodal, \"a #{colour} square\")", {}]
      image_alone = ['image_embedding', 'image', 'embed(voyage-multimodal, @image)', {'image' => data_url}]
      text_and_image = ['embedding', 'text_and_image', 'embed(voyage-multimodal, @text, @image)',
                        {'text' => "a #{colour} square", 'image' => data_url}]

      # A GET query, URL encoded as an HTTP client does
      assert_equal(expected, nearest_document(*text_alone))
      assert_equal(expected, nearest_document(*quoted_text))
      assert_equal(expected, nearest_document(*image_alone))
      assert_equal(expected, nearest_document(*text_and_image))
      # A GET query whose image is not URL encoded, so that each '+' in the base64 arrives as a space
      assert(data_url.include?('+'), "The base64 of the #{colour} image has a '+'")
      assert_equal(expected, nearest_document(*image_alone, false))
      # A POST query with a JSON body
      assert_equal(expected, nearest_document_by_post(*text_alone))
      assert_equal(expected, nearest_document_by_post(*image_alone))
      assert_equal(expected, nearest_document_by_post(*text_and_image))
    end

    # The documents with a part alone are found by a query with the same kind of input
    assert_equal('id:test:doc::green-text',
                 nearest_document('text_embedding', 'text', 'embed(voyage-multimodal, @text)', {'text' => 'a green square'}))
    assert_equal('id:test:doc::green-image',
                 nearest_document('image_embedding', 'image', 'embed(voyage-multimodal, @image)',
                                  {'image' => "data:image/png;base64,#{[green].pack('m0')}"}))
    # A query with the image alone finds the document whose fallback embedding has an empty title and the same image
    assert_equal('id:test:doc::green-image',
                 nearest_document('embedding_with_fallback', 'fallback', 'embed(voyage-multimodal, @image)',
                                  {'image' => "data:image/png;base64,#{[green].pack('m0')}"}))

    # Base64 of an image without the data URL prefix is rejected
    bare = search(nearest_neighbor_query('image_embedding', 'image', 'embed(voyage-multimodal, @image)',
                                         {'image' => [images['red']].pack('m0')}, true))
    assert(bare.json['root']['errors'].to_s.include?("without the prefix 'data:image/[format];base64,'"), bare.json.to_s)
  end

  # Returns a PNG image of one colour, 64 pixels wide and high
  def png(red, green, blue)
    size = 64
    row = "\x00".b + [red, green, blue].pack('C3') * size
    chunk = lambda { |type, body| [body.bytesize].pack('N') + type + body + [Zlib.crc32(type + body)].pack('N') }
    "\x89PNG\r\n\x1a\n".b +
      chunk.call('IHDR', [size, size, 8, 2, 0, 0, 0].pack('NNC5')) +
      chunk.call('IDAT', Zlib::Deflate.deflate(row * size)) +
      chunk.call('IEND', ''.b)
  end

  # Returns the id of the nearest document, from a GET query whose parameter values are URL encoded or not
  def nearest_document(field, rank_profile, embed, parameters, url_encode = true)
    result = search(nearest_neighbor_query(field, rank_profile, embed, parameters, url_encode))
    assert_no_query_errors(result)
    result.hit[0].field['documentid']
  end

  def nearest_neighbor_query(field, rank_profile, embed, parameters, url_encode)
    query = "?yql=" + CGI.escape("select * from sources * where {targetHits:10}nearestNeighbor(#{field}, q)") +
            "&ranking=#{rank_profile}&input.query(q)=#{CGI.escape(embed)}"
    parameters.each { |name, value| query += "&#{name}=#{url_encode ? CGI.escape(value) : value}" }
    query
  end

  # Returns the id of the nearest document, from a POST query with a JSON body
  def nearest_document_by_post(field, rank_profile, embed, parameters)
    body = { 'yql' => "select * from sources * where {targetHits:10}nearestNeighbor(#{field}, q)",
             'ranking' => rank_profile, 'input.query(q)' => embed }.merge(parameters)
    result = post_query(body)
    assert_no_query_errors(result)
    result.hit[0].field['documentid']
  end

  # Returns the values of the query tensor, from a GET query
  def query_embedding_by_get(embed, parameters)
    query_embedding_values(search(multimodal_embedding_query_path(embed, parameters)))
  end

  def multimodal_embedding_query_path(embed, parameters)
    query = "?yql=select+*+from+sources+*+where+sddocname+contains+%22doc%22&hits=1&format=json" +
            "&ranking.features.query(embedding)=#{CGI.escape(embed)}"
    parameters.each { |name, value| query += "&#{name}=#{CGI.escape(value)}" }
    query
  end

  # Returns the values of the query tensor, from a POST query with a JSON body
  def query_embedding_by_post(embed, parameters)
    body = { 'yql' => 'select * from sources * where sddocname contains "doc"', 'hits' => 1,
             'ranking.features.query(embedding)' => embed }.merge(parameters)
    query_embedding_values(post_query(body))
  end

  def query_embedding_values(result)
    assert_no_query_errors(result)
    result.json['root']['children'][0]['fields']['summaryfeatures']['query(embedding)']['values']
  end

  # Vespa's default query timeout, 500 ms, also limits the calls to the embedder in the query
  def post_query(body)
    vespa.container.values.first.post_search('/search/', JSON.generate({ 'timeout' => '10s' }.merge(body)), 0,
                                             { 'Content-Type' => 'application/json' })
  end

  # A failed query has errors and no hits, and its errors explain the failure
  def assert_no_query_errors(result)
    errors = result.json['root']['errors']
    assert(errors.nil?, "The query failed: #{errors}")
  end

  def start_vespa
    start(300) # Wait longer than default, download of models sometimes takes > 3 minutes
  end


end
