# frozen_string_literal: true

# From a candidate checkout, bundle exec ruby -Itest /path/to/replay.rb
# Set REPLAY_LEAN=1 to check a fresh verified-methods report too.
require "json"
require "test_helper"
require "open3"
require "rbs"

class MixerAliasTest < Minitest::Test
  def returns(root, model, names, kind)
    path = File.join(root, "sig/sigfactory", model + ".rbs")
    decl = RBS::Parser.parse_signature(File.read(path)).last.first
    names.map do |name|
      member = decl.members.grep(RBS::AST::Members::MethodDefinition).find { _1.name == name && _1.kind == kind }
      member&.overloads&.map { _1.method_type.type.return_type.to_s }&.uniq
    end
  end

  %i[extend attach].each do |name|
    define_method("test_#{name}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            class << ::GiftCoupon
              alias attach extend
            end
            def self.run = ::GiftCoupon.#{name}(LocalCount)
          end
        SRC
        generate(root, <<~SRC)
          require "./config/environment"
          Rails.application.eager_load!
          abort unless GiftCoupon.count.is_a?(Integer)
          Installer.run
          abort unless GiftCoupon.method(:count).owner == Installer::LocalCount
          abort unless GiftCoupon.count == "local" && Comment.count.is_a?(Integer)
        SRC
        p [name, returns(root, "gift_coupon", [:count], :singleton)]
        check_report(root, [".count"]) if ENV["REPLAY_LEAN"]
        assert_equal [["untyped"]], returns(root, "gift_coupon", [:count], :singleton)
      end
    end
  end

  def check_report(root, suffixes)
    path = File.join(root, "verified-methods.json")
    FileUtils.rm_f(path)
    _, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb",
                                      "--methods", path, root)
    assert status.success?, errors
    report = JSON.parse(File.read(path))
    assert_equal true, report.fetch("measured")
    rows = report.fetch("methods").group_by { _1.fetch("key") }
    expected = {}
    actual = {}
    %w[Comment GiftCoupon].product(suffixes).each do |owner, suffix|
      key = owner + suffix
      entries = rows.fetch(key)
      assert_equal 1, entries.size, key
      row = entries.first
      expected[key] = if owner == "Comment"
                        ["verified", [], true]
                      else
                        ["checked", ["not_eligible"], false]
                      end
      actual[key] = [row.fetch("status"), row.fetch("unmet"), !row.fetch("evidence").nil?]
    end
    assert_equal expected, actual
    rows.slice(*expected.keys)
  end

  def generate(root, script)
    _, errors, status = Bundler.with_unbundled_env { Open3.capture3("bundle", "exec", "ruby", "-e", script, chdir: root) }
    assert status.success?, errors
    FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
    code, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, code, err
  end
end
