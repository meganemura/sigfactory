# frozen_string_literal: true

require "test_helper"

# sigfactory check in a booted shop, on `placed_at?`, which Rails gives each
# column and which holds for no nil (ReaderTests, FilteredReaders), and on a
# chain of `&.` that a test finds filled. Each line of HOLDS reads no nil, and
# each of REFUSED may, or stands for a mistake.
class ColumnQueriesShopTest < Minitest::Test
  HOLDS = <<~'RUBY'
    placed_at? && placed_at.year
    self.placed_at? && placed_at.year
    note? ? note.upcase : "none"
    !placed_at? || placed_at.year
    placed_at? && note? && placed_at.year + note.size
    note.to_s.empty? || (placed_at? && placed_at.year)
    sent? && placed_at.year
    coupon&.expires_on? && coupon.expires_on.year
    coupon&.expires_on? ? coupon.expires_on.year : 0
    !coupon&.expires_on? || coupon.expires_on.year
    note? && coupon&.expires_on? && coupon.expires_on.year + note.size
    coupon.nil? || !coupon.expires_on? || coupon.expires_on.year
    coupon&.expires_on && coupon.expires_on.year
    coupon&.expires_on.present? && coupon.expires_on.year
    coupon&.expires_on&.past? && coupon.expires_on.year
    coupon&.expires_on.nil? || coupon.expires_on.year
    Order.all.select { |order| order.placed_at? && order.placed_at.past? }
    Order.all.select(&:placed_at?).map { |order| order.placed_at.year }
    Order.all.select { |order| order.placed_at? && order.note? }.map { |order| order.placed_at.year + order.note.size }
    Order.all.reject { |order| !order.placed_at? }.map(&:placed_at).map(&:year)
  RUBY

  REFUSED = <<~'RUBY'
    placed_at? && placed_at.yaer
    placed_at? && note.upcase
    !placed_at? && placed_at.year
    placed_at? || placed_at.year
    placed_at? && save && placed_at.year
    placed_at? && (self.placed_at = nil; placed_at.year)
    proc { |placed_at| placed_at? && self.placed_at.year }
    maybe_sent? && placed_at.year
    coupon&.expires_on && coupon.expires_on.yaer
    coupon&.expires_on? && placed_at.year
    coupon&.expires_on? && (self.coupon = nil; coupon.expires_on.year)
    coupon&.expires_on? && (coupon.expires_on = nil; coupon.expires_on.year)
    !coupon&.expires_on? && coupon.expires_on.year
    coupon&.expires_on.nil? && coupon.expires_on.year
    coupon&.expires_on&.past? || coupon.expires_on.year
    Order.all.reject(&:placed_at?).map { |order| order.placed_at.year }
    Order.all.select { |order| order.placed_at? || order.note? }.map { |order| order.note.size }
    Order.all.select(&:placed_at?).map { |order| order.placed_at.yaer }
    Customer.all.select(&:email?).map { |one| one.email.upcase }
    Customer.first!.then { |one| one.email? && one.email.upcase }
  RUBY

  def test_a_column_that_is_asked_for_is_filled
    Shop.require!(self)
    lines = (HOLDS + REFUSED).lines(chomp: true)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/models/order.rb")
      text = File.read(path).sub(/^end\s*\z/, "  def sent? = placed_at?\n\n  def maybe_sent? = placed_at? || note?\n")
      File.write(path, "#{text}#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\n")
      # The app's own answer says nothing of the column.
      customer = File.join(dir, "app/models/customer.rb")
      File.write(customer, File.read(customer).sub(/^end\s*\z/, "  def email? = true\nend\n"))
      out = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order.rb")[1]
      first = text.lines.size + 1
      found = out.lines.grep(%r{\Aapp/models/order\.rb}).map { _1[/:(\d+):/, 1].to_i - first }.select { _1 >= 0 }.map { lines[_1] }.uniq
      assert_equal REFUSED.lines(chomp: true), found, out
    end
  end

  # A macro that defines a method by the name it is given is open to every
  # name once some code sends a name that it computes. A test's send does not
  # run in the app, and the app's own does.
  def test_a_send_of_a_test_replaces_no_method_of_the_app
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/models/concerns/stamped.rb" => <<~'RUBY',
          module Stamped
            extend ActiveSupport::Concern
            class_methods do
              def stamped(name) = class_eval("def #{name}_label = 1.to_s")
            end
          end
        RUBY
        "test/models/loader_test.rb" => "class LoaderTest < ActiveSupport::TestCase\n  test(\"loads\") { check(:first) }\n  def check(name) = assert(Order.public_send(name, nil))\nend\n" }.each { |path, text| File.write(File.join(dir, path), text) }
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      path = File.join(dir, "app/models/order.rb")
      text = File.read(path).sub(/^end\s*\z/, "  include Stamped\n  stamped :note\n  def sent? = placed_at?\n  def year = sent? && placed_at.year\nend\n")
      File.write(path, text)
      refused = -> { Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order.rb").then { |_, out, err| [out.lines.grep(/order\.rb:\d+:\d+: \[error\].*TimeWithZone/).size, out + err] } }
      count, out = refused.call
      assert_equal 0, count, out
      File.write(File.join(dir, "app/models/loader.rb"), "class Loader\n  def check(name) = Order.public_send(name, nil)\nend\n")
      count, out = refused.call
      assert_equal 1, count, out
    end
  end
end
