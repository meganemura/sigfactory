# frozen_string_literal: true

# Run from the checkout under test with bundle exec ruby -Itest PATH.
# Retain Shop caches across edits, but boot Ruby and request a new report each time.
require "test_helper"
require "json"
require "open3"
require "rbs"

class MixerEditTest < Minitest::Test
  def test_alias_does_not_restore_withdrawn_count
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      states = %w[extend attach extend].map do |call|
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            class << ::Coupon
              alias attach extend
            end
            def self.run = ::Coupon.#{call}(LocalCount)
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          abort unless [Coupon, GiftCoupon, Comment].all? { |m| m.count.is_a?(Integer) }
          Installer.run
          abort unless [Coupon, GiftCoupon].all? { |m| m.count == "local" && m.method(:count).owner == Installer::LocalCount }
          abort unless Comment.count.is_a?(Integer)
        SRC
        _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        state = snapshot(root)
        p [call, state]
        state
      end
      assert_equal states.first, states.last
      states.each do |state|
        %w[Coupon GiftCoupon].each do |model|
          assert_equal [["untyped"], "checked", ["not_eligible"], false], state.fetch(model), model
        end
      end
    end
  end

  def snapshot(root)
    path = File.join(root, "verified-methods.json")
    FileUtils.rm_f(path)
    _, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
    assert ok.success?, err
    report = JSON.parse(File.read(path))
    assert_equal true, report.fetch("measured")
    %w[Coupon GiftCoupon Comment].to_h do |model|
      entries = report.fetch("methods").select { _1.fetch("key") == "#{model}.count" }
      assert_equal 1, entries.size
      row = entries.first
      file = File.join(root, "sig/sigfactory", model == "GiftCoupon" ? "gift_coupon.rbs" : "#{model.downcase}.rbs")
      members = RBS::Parser.parse_signature(File.read(file)).last.first.members
      method = members.grep(RBS::AST::Members::MethodDefinition).find { _1.name == :count && _1.kind == :singleton }
      types = method.overloads.map { _1.method_type.type.return_type.to_s }.uniq
      [model, [types, row.fetch("status"), row.fetch("unmet"), !row.fetch("evidence").nil?]]
    end
  end
end
