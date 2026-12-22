# frozen_string_literal: true

# Calls that Rails takes and the signatures once refused: a hash between
# the names an eager load is given, and the methods Active Record defines
# for a name that is no attribute, as activerecord-typedstore asks for each
# key of a store.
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
end
