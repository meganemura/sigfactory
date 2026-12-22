# frozen_string_literal: true

# Run from the target checkout with REV=$(git rev-parse HEAD) bundle exec ruby -Itest PATH.
# FORM=direct selects the same fold without capturing the method.

require "test_helper"
require "json"
require "open3"
require "rbs"

class FoldMetric < Minitest::Test
  def test_count
    op = {
      "coerced" => '[::GiftCoupon, LocalCount].reduce([])',
      "bound" => '[::GiftCoupon, LocalCount].method(:reduce).call("extend")',
      "direct" => '[::GiftCoupon, LocalCount].reduce("extend")',
      "ignored" => '[LocalCount].reduce(::GiftCoupon, "extend") { nil }',
      "keywords" => '[::GiftCoupon, LocalCount].reduce("extend", **{})',
      "absent" => '[::GiftCoupon, LocalCount].reduce("extend", &nil)'
    }.fetch(ENV.fetch("FORM", "bound"))
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      Probe.write(root, "app/models/local_count.rb", "module LocalCount\n  def count = 'local'\nend\n")
      Probe.write(root, "app/models/count_probe.rb", <<~RB)
        #{"class Array; def to_str = 'extend'; end" if ENV["FORM"] == "coerced"}
        class CountProbe
          def change = #{op}
          def total = ::GiftCoupon.count
        end
      RB
      registry = JSON.parse(File.read("lib/sigfactory/contracts/activerecord/relation_reads.json"))
      contract = registry.fetch("contracts").find { _1.fetch("name").end_with?("::<<self#count") }
      expected = contract.fetch("typed").find { _1.fetch("name") == "count" }.fetch("answered_by")
      script = <<~RB
        require "./config/environment"
        Rails.application.eager_load!
        obj = CountProbe.new
        abort unless obj.total.is_a?(Integer)
        before = GiftCoupon.method(:count).owner.name
        obj.change
        abort unless obj.total == "local" && GiftCoupon.method(:count).owner == LocalCount
        abort unless Comment.count.is_a?(Integer) && Coupon.count.is_a?(Integer)
        puts JSON.generate([before, GiftCoupon.method(:count).owner.name])
      RB
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      owners = JSON.parse(out.lines.last)
      puts JSON.generate(expected_owner: expected, observed_owners: owners, contract_assumptions: contract.fetch("assumed"))
      assert_equal [expected, "LocalCount"], owners
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      state = snapshot(root)
      p [op, state]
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
