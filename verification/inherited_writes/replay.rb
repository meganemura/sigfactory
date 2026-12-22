# frozen_string_literal: true

# From a candidate checkout, bundle exec ruby -Itest /path/to/replay.rb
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
      assert_equal [["true?"], ["true?"]], returns(root, "comment")
      assert_equal [["untyped"], ["untyped"]], returns(root, "coupon")
      assert_equal [["untyped"], ["untyped"]], returns(root, "gift_coupon")
    end
  end

  def test_late_parent_singleton_definition
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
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
      assert_equal [["::Integer"]], returns(root, "comment", [:count], :singleton)
      assert_equal [["untyped"]], returns(root, "coupon", [:count], :singleton)
      assert_equal [["untyped"]], returns(root, "gift_coupon", [:count], :singleton)
    end
  end

  def generate(root, script)
    _, errors, status = Bundler.with_unbundled_env { Open3.capture3("bundle", "exec", "ruby", "-e", script, chdir: root) }
    assert status.success?, errors
    FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
    code, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, code, err
  end
end
