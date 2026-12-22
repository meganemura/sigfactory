# frozen_string_literal: true

# Run from the candidate checkout with bundle exec ruby -Itest /path/to/replay.rb.
require "test_helper"
require "json"
require "open3"
require "rbs"

class LoadedCountTest < Minitest::Test
  def types(root, file, names)
    path = File.join(root, "sig/sigfactory", file)
    members = RBS::Parser.parse_signature(File.read(path)).last.first.members
    names.map do |name|
      defs = members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == name && _1.kind == :singleton }
      assert_equal 1, defs.size, name.to_s
      defs.first.overloads.map { _1.method_type.type.return_type.to_s }.uniq
    end
  end

  { literal: "late.rules", glob: "*.rules" }.each do |label, pattern|
    define_method("test_#{label}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
        File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.types_from_bodies = true" }
        path = File.join(root, "app/models/order.rb")
        File.write(path, File.read(path).sub("class Order < ApplicationRecord", <<~SOURCE))
          class Order < ApplicationRecord
            def self.read_count = GiftCoupon.count
            def self.forward_count = read_count
            def self.other_count = Comment.count
        SOURCE
        Probe.write(root, "app/models/rule_loader.rb", <<~SOURCE)
          class RuleLoader
            def self.install_override
              Dir[Rails.root.join("vendor/crating/#{pattern}").to_s].each { |file| load file }
            end
          end
        SOURCE
        snapshots = [false, true, false].map do |changed|
          Probe.write(root, "vendor/crating/late.rules", changed ? 'class GiftCoupon; def self.count = "local"; end' : "# empty")
          script = <<~RUBY
            require "./config/environment"
            Rails.application.eager_load!
            RuleLoader.install_override
            puts JSON.generate([GiftCoupon.count, Order.read_count, Order.forward_count, Order.other_count])
          RUBY
          out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
          assert ok.success?, err
          values = JSON.parse(out.lines.last)
          assert_kind_of Integer, values.last
          assert_equal [changed ? "local" : Integer] * 3, values.take(3).map { _1.is_a?(Integer) ? Integer : _1 }
          code, _, errors = Shop.sigfactory(root, "rbs")
          assert_equal 0, code, errors
          key = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("key")
          signatures = types(root, "gift_coupon.rbs", [:count]) +
                       types(root, "order.rbs", %i[read_count forward_count other_count])
          [key, signatures]
        end
        original, edit, restored = snapshots
        assert_equal ["::Integer"], original.last.first
        assert_equal original, restored
        expected = { key_changed: true, affected: [["untyped"]] * 3, control: original.last.last }
        actual = { key_changed: original.first != edit.first, affected: edit.last.take(3), control: edit.last.last }
        assert_equal expected, actual
      end
    end
  end
end
