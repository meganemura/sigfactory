# frozen_string_literal: true

# Calls that Rails takes and the signatures once refused: a hash between
# the names an eager load is given, and the methods Active Record defines
# for a name that is no attribute, as activerecord-typedstore asks for each
# key of a store. And the blocks that uncached and cache take in a form that
# the checkers do not type as one that must be there: a method object, and a
# block that is handed on.
require "test_helper"

class RefusedArgumentsTest < Minitest::Test
  CALLS = <<~RUBY
    class EagerLoads
      def mixed = Customer.eager_load(:orders, { line_items: :order }, :last_order)
      def listed = Customer.includes([:orders, { line_items: :order }])
      def strings = Customer.preload({ "line_items" => :order }, :orders)
      def asked = Customer.new.nickname?
      def changed = Customer.new.nickname_changed?
      def misspelled = Customer.eager_load(:ordres, { line_items: :order })
      def unknown = Customer.new.nicknam?
    end
  RUBY

  def test_what_rails_takes_is_not_refused
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/models/customer.rb")
      File.write(path, File.read(path).sub(/^end\n\z/, "\n  def self.define_attribute_methods = super.tap { define_attribute_method(\"nickname\") }\n  def nickname = \"x\"\nend\n"))
      File.write(File.join(dir, "app/models/eager_loads.rb"), CALLS)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      _, out, = Shop.sigfactory(dir, "check", "app/models/eager_loads.rb")
      assert_equal [7, 8], out.scan(%r{^app/models/eager_loads\.rb:(\d+):}).flatten.map(&:to_i).uniq.sort, out
    end
  end

  BLOCKS = <<~RUBY
    class CacheBlocks
      def one = 1
      def by_method = Coupon.uncached(&method(:one))
      def by_method_cached = Coupon.cache(&method(:one))
      def by_method_with_dirties = Coupon.uncached(dirties: false, &method(:one))
      def handed_on(&block) = Coupon.uncached(&block)
      def misspelled = Coupon.uncached { 1 }.upcase
      def unknown = Coupon.uncached(dirty: false) { 1 }
    end
  RUBY

  def test_the_blocks_of_the_query_cache_are_not_refused
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/cache_blocks.rb"), BLOCKS)
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      _, out, = Shop.sigfactory(dir, "check", "app/models/cache_blocks.rb")
      assert_equal [7, 8], out.scan(%r{^app/models/cache_blocks\.rb:(\d+):}).flatten.map(&:to_i).uniq.sort, out
    end
  end
end
