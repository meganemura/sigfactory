# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "shared_gems"

class SharedGemsTest < Minitest::Test
  def test_same_name_requires_matching_file_and_runtime_path
    Dir.mktmpdir do |root|
      token = "external:" + JSON.generate([["::Shop", false, "price"], nil])
      key = lambda do |version, text, cross|
        path = "ruby/#{version}/gems/shop/price.rb"
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
        info = ["/runbox/gems/#{path}", 1, "price"]
        modules = { "Shop" => { "objects" => ["Shop"], "methods" => { "price" => info } } }
        Chain::SharedGems.identity(token, modules, root, cross_runtime: cross)
      end
      refute_equal key.call("3", "a", false), key.call("4", "a", false)
      assert_equal key.call("3", "a", true), key.call("4", "a", true)
      refute_equal key.call("3", "a", true), key.call("4", "b", true)
    end
  end

  def test_merge_retains_other_prerequisites
    paths = { x: [Set[:a, :b], Set[:a, :c]], y: [Set[:b, :d]] }
    assert_equal({ x: [Set[:a]], y: [Set[:a, :d]] }, Chain::SharedGems.merge(paths, b: :a))
  end
end
