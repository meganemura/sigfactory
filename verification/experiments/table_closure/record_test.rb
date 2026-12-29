# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "tmpdir"
require "open3"

class RecordTest < Minitest::Test
  def test_independent_effects
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/sig")
      File.write("#{dir}/sig/shop.rbs", <<~RBS)
        class ::Shop
          def self.pack: (untyped) -> (::Hash[untyped, untyped] | nil)
          def initialize: (name: untyped, ?note: untyped) -> void
        end
      RBS
      File.write("#{dir}/Steepfile", "target :app do\n  signature \"sig\"\n  check \"test\"\nend\n")
      Dir.mkdir("#{dir}/test")
      File.write("#{dir}/test/shop_test.rb", <<~RUBY)
        class Shop
          def initialize(name:, note: nil)
            name.upcase
            name.positive?
          end
        end
        opts = Shop.pack("abc")
        Shop.new(**opts) if opts
      RUBY
      spec = { file: "shop.rbs", owner: "::Shop", producer: "pack", fields: { name: "::String", note: "(::String | nil)" } }
      File.write("#{dir}/plan.json", JSON.generate(spec))
      %w[sig producer constructor both].each do |mode|
        unless mode == "sig"
          out, status = Open3.capture2e(RbConfig.ruby, File.join(__dir__, "record.rb"), "sig", "plan.json", mode, mode, chdir: dir)
          assert status.success?, out
        end
        File.write("#{dir}/Target", File.read("#{dir}/Steepfile").sub('"sig"', mode.inspect))
        out, err, status = Open3.capture3(ENV.fetch("SCARP", "scarp"), "check", "--jobs=1", "--steepfile=Target", "--format=json", chdir: dir)
        assert_includes [0, 1], status.exitstatus, err
        files = JSON.parse(out).fetch("files")
        assert files.any? { _1["path"] == "test/shop_test.rb" && _1["status"] == "typed" }
        found = files.flat_map { _1.fetch("diagnostics") }.map { [_1.dig("start", "line"), _1.fetch("code")] }
        expected = []
        expected << [4, "Ruby::NoMethod"] if %w[constructor both].include?(mode)
        expected << [8, "Ruby::InsufficientKeywordArguments"] if %w[sig constructor].include?(mode)
        assert_equal expected, found.sort, mode
      end
    end
  end
end
