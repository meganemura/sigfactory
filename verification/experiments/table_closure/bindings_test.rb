# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "bindings"

class BindingsTest < Minitest::Test
  class BaseShop
    def label = "general"
  end

  class Shop < BaseShop
    def label = "local"
  end

  class RevisedShop < BaseShop
    def revised_label = "local"
  end

  def test_same_result_type_different_dispatch
    assert_equal "local", Shop.new.label
    assert_equal "general", RevisedShop.new.label
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/sig")
      Dir.mkdir("#{root}/test")
      File.write("#{root}/Steepfile", "target :app do\n  signature \"sig\"\n  check \"test\"\nend\n")
      File.write("#{root}/test/shop.rb", "Shop.new.label\n")
      scans = [%w[label], %w[label revised_label], %w[revised_label]].map do |names|
        members = names.map { |name| "  def #{name}: () -> ::String" }.join("\n")
        File.write("#{root}/sig/shop.rbs", <<~RBS)
          class BaseShop
            def label: () -> ::String
          end
          class Shop < BaseShop
          #{members}
          end
        RBS
        out, err, status = Open3.capture3(ENV.fetch("SCARP", "scarp"), "check", "--format=json", "--calls", "--jobs=1", chdir: root)
        assert status.success?, err
        files = JSON.parse(out).fetch("files").select { _1["kind"] == "ruby" }
        assert_empty files.flat_map { _1.fetch("diagnostics") }
        files
      end
      keys = Set["::Shop#label"]
      assert_equal [:same], Bindings.compare(scans[0], scans[1], keys).values
      assert_equal [:different_declaration], Bindings.compare(scans[0], scans[2], keys).values
      assert_equal [:unresolved], Bindings.compare(scans[0], [scans[2].first.merge("calls" => [])], keys).values
    end
  end
end
