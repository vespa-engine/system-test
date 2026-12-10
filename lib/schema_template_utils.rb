# Copyright Vespa.ai. All rights reserved.

require 'fileutils'
require 'test/unit/assertions'

module SchemaTemplateUtils

  # Returns the path of a copy of the schema file with each placeholder %{<key>} replaced by its value in substitutions,
  # or the schema file itself if there are no substitutions. Fails if a key is not in the schema or a placeholder is left.
  def templated_schema(sd_file, substitutions)
    return sd_file if substitutions.empty?
    sd = File.read(sd_file)
    substitutions.each do |key, value|
      assert(sd.include?("%{#{key}}"), "Placeholder %{#{key}} not found in #{sd_file}")
      sd = sd.gsub("%{#{key}}", value.to_s)
    end
    left = sd[/%\{\w+\}/]
    assert(left.nil?, "No substitution for placeholder #{left} in #{sd_file}")
    gen_dir = dirs.tmpdir + "templated_schema/"
    FileUtils.mkdir_p(gen_dir)
    gen_file = gen_dir + File.basename(sd_file)
    File.write(gen_file, sd)
    gen_file
  end

end
