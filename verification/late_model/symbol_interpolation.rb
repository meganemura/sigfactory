# frozen_string_literal: true

# Run from the target checkout with REV=$(git rev-parse HEAD) bundle exec ruby -Itest PATH.
# FORM=literal or FORM=plain selects a control.

require "test_helper"
require "json"
require "open3"
require "rbs"

class SymbolMetric < Minitest::Test
  def test_count
    op = ENV.fetch("FORM", "renamed")
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      body = +<<~'SRC'
        class GiftCoupon < Coupon
          def self.install_name(name)
            class_eval "def self.#{name} = 'local'"
          end
          def self.install
            install_name(:spare)
          end
        end
      SRC
      body.sub!("install_name(:spare)", "install_name(:count)") if op == "literal"
      if op == "renamed"
        body << <<~'SRC'
          class Symbol
            alias original_text to_s
            def to_s = self == :spare ? "count" : original_text
          end
        SRC
      end
      Probe.write(root, "app/models/gift_coupon.rb", body)
      registry = JSON.parse(File.read("lib/sigfactory/contracts/activerecord/relation_reads.json"))
      contract = registry.fetch("contracts").find { _1.fetch("name").end_with?("::<<self#count") }
      expected = contract.fetch("typed").find { _1.fetch("name") == "count" }.fetch("answered_by")
      script = <<~RB
        require "./config/environment"
        Rails.application.eager_load!

        abort unless GiftCoupon.count.is_a?(Integer)
        before = GiftCoupon.method(:count).owner.name
        GiftCoupon.install
        abort unless GiftCoupon.#{op == "plain" ? "spare" : "count"} == "local"
        abort unless Comment.count.is_a?(Integer) && Coupon.count.is_a?(Integer)
        puts JSON.generate([before, GiftCoupon.method(:count).owner == GiftCoupon.singleton_class])
      RB
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      owners = JSON.parse(out.lines.last)
      puts JSON.generate(expected_owner: expected, initial_owner: owners.first, replaced: owners.last, contract_assumptions: contract.fetch("assumed"))
      assert_equal [expected, op != "plain"], owners
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      state = snapshot(root)
      p [op, state]
      if op == "plain"
        assert_equal [["::Integer"], "verified", [], true], state.fetch("GiftCoupon")
        return
      end
      assert_equal [["untyped"], "checked", ["not_eligible"], false], state.fetch("GiftCoupon")
    end
  end

  def snapshot(root)
    path = File.join(root, "verified-methods.json")
    FileUtils.rm_f(path)
    _, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
    assert ok.success?, err
    report = JSON.parse(File.read(path))
    assert_equal ENV.fetch("REV"), report.fetch("revision") if ENV.key?("REV")
    assert_equal true, report.fetch("measured")
    %w[Coupon GiftCoupon Comment].to_h do |model|
      entries = report.fetch("methods").select { _1.fetch("key") == "#{model}.count" }
      assert_equal 1, entries.size
      row = entries.first
      puts row.fetch("evidence")&.fetch("assumptions") if model == "GiftCoupon"
      file = File.join(root, "sig/sigfactory", model == "GiftCoupon" ? "gift_coupon.rbs" : "#{model.downcase}.rbs")
      members = RBS::Parser.parse_signature(File.read(file)).last.first.members
      method = members.grep(RBS::AST::Members::MethodDefinition).find { _1.name == :count && _1.kind == :singleton }
      types = method.overloads.map { _1.method_type.type.return_type.to_s }.uniq
      [model, [types, row.fetch("status"), row.fetch("unmet"), !row.fetch("evidence").nil?]]
    end
  end
end
