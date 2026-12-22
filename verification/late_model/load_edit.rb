# frozen_string_literal: true

# Run with bundle exec ruby -Itest /path/to/load_edit.rb from the target.
# Set NESTED_RULES=1 to edit a file reached through a second loader.
require "test_helper"
require "json"
require "open3"
require "rbs"

class LoadEditTest < Minitest::Test
  def test_load_changes_the_target
    nested = ENV["NESTED_RULES"] == "1"
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      if nested
        Probe.write(root, "tmp/loader.rb", 'Dir[Rails.root.join("tmp/**/*.rules")].each { |file| load file }')
        installer = 'load Rails.root.join("tmp/loader.rb")'
      else
        installer = 'Dir[Rails.root.join("tmp/generated/*.rb")].each { |file| require file }'
      end
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            #{installer}
          end
        end
      SRC
      target = nested ? "tmp/generated/special_count.rules" : "tmp/generated/special_count.rb"
      observations = [false, true, false].map do |active|
        if active
          Probe.write(root, target, 'GiftCoupon.define_singleton_method(:count) { "local" }')
        elsif nested
          Probe.write(root, target, "nil")
        else
          FileUtils.rm_f(File.join(root, target))
        end
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          Installer.run
          abort unless Comment.count.is_a?(Integer) && Coupon.count.is_a?(Integer)
          puts GiftCoupon.count.class
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        assert_equal(active ? "String" : "Integer", out.lines.last.strip)
        # A previous JSON report can parse as Ruby and supply a folder name.
        FileUtils.rm_f(File.join(root, "verified-methods.json"))
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        state = snapshot(root)
        p [out.lines.last.strip, state]
        state
      end
      assert_equal observations.first, observations.last
      assert_equal [["untyped"], "checked", ["not_eligible"], false], observations[1].fetch("GiftCoupon")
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
      file = File.join(root, "sig/sigfactory", model == "GiftCoupon" ? "gift_coupon.rbs" : "#{model.downcase}.rbs")
      members = RBS::Parser.parse_signature(File.read(file)).last.first.members
      method = members.grep(RBS::AST::Members::MethodDefinition).find { _1.name == :count && _1.kind == :singleton }
      types = method.overloads.map { _1.method_type.type.return_type.to_s }.uniq
      [model, [types, row.fetch("status"), row.fetch("unmet"), !row.fetch("evidence").nil?]]
    end
  end
end
