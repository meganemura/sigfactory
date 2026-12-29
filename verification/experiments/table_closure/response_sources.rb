# frozen_string_literal: true

require "digest"

module ResponseSources
  SHA256 = {
    "http/cache.rb" => "e73750c73adcbab590f3605cd643340e4164f2edc0074d75b7a5276b19094da8",
    "http/response.rb" => "6bcddd2b3b8d047df0e10d84dc3355b6f7279aefb88b5f850690c30e9d630f46",
    "testing/test_response.rb" => "02b5b3043bd40be0a479d919c6aa05ced896b388a7e738d1a41b7c75258b1660",
    "testing/integration.rb" => "5a2d58f44d90062df1067f4ac17986cf5558005008783adffd510041a6ffdfeb"
  }.freeze

  def self.verify!(pack)
    SHA256.each do |file, digest|
      source = File.join(pack, "lib/action_dispatch", file)
      raise "Review changed Rails source #{file}" unless Digest::SHA256.file(source).hexdigest == digest
    end
  end
end
