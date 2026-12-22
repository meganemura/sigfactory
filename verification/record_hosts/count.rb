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

  {
    reduce: [nil, nil],
    extend: [:extend, "alias attach extend"],
    attach: [:attach, "alias attach extend"],
    send: [:send, "alias send extend"],
    escaped: [:attach, 'alias attach :"ex\x74end"'],
    commented: [:attach, 'alias attach :"ex\x74end" # extend']
  }.each do |name, (call, definition)|
    define_method("test_#{name}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        invocation = call ? "::GiftCoupon.#{call}(LocalCount)" : "[::GiftCoupon, LocalCount].reduce(:extend)"
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            #{"class << ::GiftCoupon; #{definition}\nend" if definition}
            def self.run = #{invocation}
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
        observed = returns(root, "gift_coupon", [:count], :singleton)
        check_report(root) if ENV["REPLAY_LEAN"] == "1"
        assert_equal [["untyped"]], observed
      end
    end
  end

  def check_report(root)
    path = File.join(root, "verified-methods.json")
    FileUtils.rm_f(path)
    _, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb",
                                      "--methods", path, root)
    assert status.success?, errors
    report = JSON.parse(File.read(path))
    assert_equal true, report.fetch("measured")
    rows = report.fetch("methods").group_by { _1.fetch("key") }
    status_of = lambda do |key|
      entries = rows.fetch(key)
      assert_equal 1, entries.size, key
      row = entries.first
      [row.fetch("status"), row.fetch("unmet"), !row.fetch("evidence").nil?]
    end
    assert_equal ["checked", ["not_eligible"], false], status_of.call("GiftCoupon.count"),
                 "Safety: the replaced method must lose evidence"
    assert_equal ["verified", [], true], status_of.call("Comment.count"),
                 "Precision: the unrelated receiver lost evidence"
  end

  def generate(root, script)
    _, errors, status = Bundler.with_unbundled_env { Open3.capture3("bundle", "exec", "ruby", "-e", script, chdir: root) }
    assert status.success?, errors
    FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
    code, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, code, err
  end
end
