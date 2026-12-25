# frozen_string_literal: true

# A `belongs_to` that Rails requires, reached in several ways, in one booted
# shop. Only `coupon`, which is optional, may be named.
#
#   bundle exec ruby -W0 -I CHECKOUT/lib -I CHECKOUT/test shop.rb

require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

WAYS = {
  direct: "@customer = order.customer",
  coupon: "@customer = order.customer\n    @coupon = order.coupon",
  by_local: "customer = order.customer\n    @customer = customer",
  by_self: "@customer = customer_of(order)",
  chosen: "@customer = order.id ? order.customer : Customer.new",
  in_parens: "@customer = (order.customer)",
  in_begin: "@customer = begin\n      order.customer\n    end",
  several: "@customer, @size = order.customer, 1",
  memo: "@customer ||= order.customer",
  loaded: "@customer = Order.find(1).customer",
  reloaded: "@customer = order.reload_customer",
  through_two: "@customer = LineItem.find(1).order.customer",
  chained: "@customer = @last = order.customer",
  tapped: "@customer = order.customer.tap { _1 }",
  by_query: "@customer = Order.where(id: 1).first!.customer",
  coupon_kept: "@customer = order.customer\n    @coupon = order.coupon or raise \"none\""
}.freeze

Dir.mktmpdir do |dir|
  Shop.copy(dir)
  WAYS.each do |name, body|
    title = "Way#{name.to_s.split("_").map(&:capitalize).join}"
    path = "app/services/way_#{name}.rb"
    File.write(File.join(dir, path), <<~RUBY)
      class #{title}
        def initialize(order)
          #{body}
        end

        private

        def customer_of(order) = order.customer
      end
    RUBY
    File.write(File.join(dir, "sig/way_#{name}.rbs"), <<~RBS)
      class #{title}
        @customer: ::Customer
        @coupon: ::Coupon
        @last: ::Customer?
        @size: ::Integer
        def initialize: (::Order order) -> void
        private def customer_of: (::Order order) -> ::Customer?
      end
    RBS
  end
  [%w[check --json], %w[check --json --frozen], %w[check --json app/services/way_coupon.rb], %w[check --json app/services/way_direct.rb]].each do |command|
    status, out, err = Shop.sigfactory(dir, *command)
    puts "#{command.join(" ")} (#{status})", out.lines.map { "  #{_1.chomp[0, 330]}" }, (err.lines.last(5) if status > 1)
  end
  puts Shop.sigfactory(dir, "baseline").last.lines.last(4)
  [%w[check --json], %w[check --json --frozen], %w[check --json --frozen app/services/way_coupon.rb], %w[check]].each do |command|
    status, out, err = Shop.sigfactory(dir, *command)
    puts "#{command.join(" ")} (#{status})", out.lines.first(12).map { "  #{_1.chomp[0, 200]}" }, err.lines.last(5)
  end
end
