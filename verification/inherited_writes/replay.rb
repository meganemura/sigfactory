# frozen_string_literal: true

# From a candidate checkout, bundle exec ruby -Itest /path/to/replay.rb
# Set REPLAY_LEAN=1 to check a fresh verified-methods report too.
require "json"
require "test_helper"
require "open3"
require "rbs"

class InheritedWritesTest < Minitest::Test
  def returns(root, model, names = %i[save! update!], kind = :instance)
    path = File.join(root, "sig/sigfactory", model + ".rbs")
    decl = RBS::Parser.parse_signature(File.read(path)).last.first
    names.map do |name|
      member = decl.members.grep(RBS::AST::Members::MethodDefinition).find { _1.name == name && _1.kind == kind }
      member&.overloads&.map { _1.method_type.type.return_type.to_s }&.uniq
    end
  end

  def test_late_parent_definition
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = File.join(root, "app/models/order.rb")
      original = File.read(path)
      File.write(path, original.sub("class Order < ApplicationRecord", <<~SOURCE))
        class Order < ApplicationRecord
          def self.install_override
            ::Coupon.class_eval do
              def save! = "local"
            end
          end
      SOURCE
      script = <<~RUBY
        require "./config/environment"
        Rails.application.eager_load!
        before = GiftCoupon.instance_method(:save!).owner
        Order.install_override
        abort unless before != Coupon && GiftCoupon.instance_method(:save!).owner == Coupon
        abort unless GiftCoupon.new.save! == "local" && GiftCoupon.new.update!({}) == "local"
      RUBY
      generate(root, script)
      check_report(root, %w[#save! #update!]) if ENV["REPLAY_LEAN"] == "1"
      assert_equal [["true?"], ["true?"]], returns(root, "comment")
      assert_equal [["untyped"], ["untyped"]], returns(root, "coupon")
      assert_equal [["untyped"], ["untyped"]], returns(root, "gift_coupon")
    end
  end

  def test_late_parent_singleton_definition
    check_parent_count
  end

  def test_late_parent_with_incomplete_mixin_facts
    check_parent_count { |root| include_comparable(root) }
  end

  def include_comparable(root)
    path = File.join(root, "app/models/gift_coupon.rb")
    File.write(path, File.read(path).sub("class GiftCoupon < Coupon", "class GiftCoupon < Coupon\n  include Comparable"))
  end

  def check_parent_count
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      yield root if block_given?
      path = File.join(root, "app/models/order.rb")
      original = File.read(path)
      File.write(path, original.sub("class Order < ApplicationRecord", <<~SOURCE))
        class Order < ApplicationRecord
          def self.install_override
            ::Coupon.define_singleton_method(:count) { "local" }
          end
      SOURCE
      generate(root, <<~RUBY)
        require "./config/environment"
        Rails.application.eager_load!
        abort unless GiftCoupon.count.is_a?(Integer)
        Order.install_override
        abort unless GiftCoupon.method(:count).owner == Coupon.singleton_class
        abort unless GiftCoupon.count == "local" && Comment.count.is_a?(Integer)
      RUBY
      check_report(root, [".count"]) if ENV["REPLAY_LEAN"] == "1"
      assert_equal [["::Integer"]], returns(root, "comment", [:count], :singleton)
      assert_equal [["untyped"]], returns(root, "coupon", [:count], :singleton)
      assert_equal [["untyped"]], returns(root, "gift_coupon", [:count], :singleton)
    end
  end

  def test_inherited_concern_class_method
    check_concern_count
  end

  def test_inherited_concern_with_incomplete_mixin_facts
    check_concern_count { |root| include_comparable(root) }
  end

  def check_concern_count
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      yield root if block_given?
      path = File.join(root, "app/models/order.rb")
      original = File.read(path)
      File.write(path, original.sub("class Order < ApplicationRecord", <<~SOURCE))
        class Order < ApplicationRecord
          def self.install_override
            ::Labelled::ClassMethods.module_eval do
              def count = "late"
            end
          end
      SOURCE
      generate(root, <<~RUBY)
        require "./config/environment"
        Rails.application.eager_load!
        abort unless GiftCoupon.count.is_a?(Integer)
        Order.install_override
        abort unless GiftCoupon.method(:count).owner == Labelled::ClassMethods
        abort unless [GiftCoupon, Coupon, Customer].all? { _1.count == "late" }
        abort unless Comment.count.is_a?(Integer)
      RUBY
      check_report(root, [".count"]) if ENV["REPLAY_LEAN"] == "1"
      assert_equal [["::Integer"]], returns(root, "comment", [:count], :singleton)
      %w[coupon customer gift_coupon].each do |model|
        assert_equal [["untyped"]], returns(root, model, [:count], :singleton), model
      end
    end
  end

  def test_inherited_count_callers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.types_from_bodies = true" }
      path = File.join(root, "app/models/order.rb")
      source = File.read(path).sub("class Order < ApplicationRecord", <<~SOURCE)
        class Order < ApplicationRecord
          def self.read_count = GiftCoupon.count
          def self.forward_count = read_count
          def self.other_count = Comment.count
      SOURCE
      changed = source.sub("class Order < ApplicationRecord", <<~SOURCE)
        class Order < ApplicationRecord
          def self.install_override
            ::Coupon.class_eval do
              def self.count = "local"
            end
          end
      SOURCE
      script = <<~RUBY
        require "./config/environment"
        Rails.application.eager_load!
        abort unless [Order.read_count, Order.forward_count, Order.other_count].all? { _1.is_a?(Integer) }
      RUBY
      edit = script + <<~RUBY
        Order.install_override
        abort unless Order.read_count == "local" && Order.forward_count == "local"
        abort unless Order.other_count.is_a?(Integer)
      RUBY
      reports = []
      observed = [[source, script], [changed, edit], [source, script]].map do |text, runtime|
        File.write(path, text)
        generate(root, runtime)
        # Lean checks the underlying contract, not inference in the callers.
        if ENV["REPLAY_LEAN"] == "1"
          reports << check_report(root, [".count"], overridden: text == changed)
        end
        returns(root, "order", %i[read_count forward_count other_count], :singleton)
      end
      unless reports.empty?
        assert_equal reports.first, reports.last
        assert_equal reports.first.fetch("Comment.count"), reports[1].fetch("Comment.count")
      end
      original, changed_types, restored = observed
      assert_equal [["::Integer"]] * 3, original
      assert_equal original, restored
      assert_equal [["untyped"], ["untyped"], ["::Integer"]], changed_types
    end
  end

  def check_report(root, suffixes, overridden: true)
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
    %w[Comment Coupon GiftCoupon].product(suffixes).each do |owner, suffix|
      key = owner + suffix
      entries = rows.fetch(key)
      assert_equal 1, entries.size, key
      row = entries.first
      expected[key] = if !overridden || owner == "Comment"
                        ["verified", [], true]
                      else
                        ["checked", [suffix == "#update!" ? "withdrawn" : "not_eligible"], false]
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
