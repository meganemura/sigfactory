# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "roots"

class RootsTest < Minitest::Test
  def test_top_level_fixed_require_only_in_this_checkout
    Dir.mktmpdir do |base|
      root = File.realpath(base)
      Dir.mkdir("#{root}/bin")
      path = "#{root}/bin/start"
      source = 'require File.expand_path("../shop", File.dirname(__FILE__))'
      File.write(path, source)
      File.write("#{root}/shop.rb", "class Shop; end")
      assert_equal "shop.rb", BootPaths.target(root, "bin/start:1", Set.new)
      assert_nil BootPaths.target(root, "bin/start:1", Set["File"])
      File.symlink(path, "#{root}/bin/alias")
      assert_nil BootPaths.target(root, "bin/alias:1", Set.new)
      File.write(path, source.sub("../shop", "../missing"))
      assert_nil BootPaths.target(root, "bin/start:1", Set.new)
      File.write(path, source + "; require other")
      assert_nil BootPaths.target(root, "bin/start:1", Set.new)
    end
  end
end
