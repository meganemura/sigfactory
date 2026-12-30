# frozen_string_literal: true

require "test_helper"

# What a reader gives for the elements that a block or a query has kept for
# it. Each line of HOLDS gives no nil, and each of REFUSED may, or stands for
# a mistake.
class FilteredReadersTest < Minitest::Test
  HOLDS = <<~'RUBY'
    Order.all.select(&:note).map { |order| order.note.upcase }
    Order.all.select { |one| one.note.present? }.map { |order| order.note.upcase }
    Order.all.to_a.reject { |one| one.note.blank? }.sort_by(&:created_at).map { |order| order.note.upcase }
    Order.all.reject { |order| order.placed_at.nil? || order.note.nil? }.map { |order| order.placed_at.to_date.to_s + order.note }
    Order.all.filter { |order| order.placed_at && order.note }.map { |one| one.placed_at.to_date }
    Order.all.select(&:note).map(&:note).map(&:upcase)
    Order.where.not(note: nil).map { |order| order.note.upcase }
    Order.where.not(note: nil).order(:id).limit(3).find_each { |order| puts order.note.upcase }
    Order.where.not(placed_at: nil).order(:id).map(&:placed_at).map(&:to_date)
    Order.all.select(&:note).select { |order| order.note.start_with?("a") }.map(&:id)
    Order.where.not(placed_at: nil).where.not(note: nil).map { |order| order.placed_at.to_date.to_s + order.note }
    Order.where.not(placed_at: nil).order(:id).pluck(:placed_at).map(&:to_date)
    Order.joins(:coupon).map { |order| order.coupon.code.upcase }
    Order.where.associated(:coupon).order(:id).find_each { |order| puts order.coupon.code.upcase }
    Order.sent.map { |order| order.placed_at.to_date }
    Order.sent.order(:id).pluck(:placed_at).map(&:to_date)
    Order.with_text("a").limit(3).map { |order| order.note.upcase + order.placed_at.to_date.to_s }
    Order.order(:id).cut.map { |order| order.coupon.code.upcase }
    Order.where(placed_at: 1.week.ago..).map { |order| order.placed_at.to_date }
    Order.where(placed_at: ..Time.current).order(:id).group_by { |order| order.placed_at.to_date }
    Order.where(placed_at: Date.current.beginning_of_month..Date.current.end_of_month, status: "paid").map(&:placed_at).map(&:to_date)
    Order.where(placed_at: Time.zone.now - 3600...Time.zone.now).map { |order| order.placed_at.to_date }
    Order.where(placed_at: Time.current.all_day).pluck(:placed_at).map(&:to_date)
    Order.where(placed_at: Order.first!.created_at.beginning_of_day..).map { |order| order.placed_at.to_date }
    Order.lately.map { |order| order.placed_at.to_date }
    Order.where("note like '%gift%'").find_each { |order| puts order.note.upcase }
    ::Order.where("note LIKE ?", "%gift%").order(:id).map { |order| order.note.upcase }
    Order.where("placed_at > ?", 1.week.ago).limit(3).map { |order| order.placed_at.to_date }
    Order.where("note <> ''").map(&:note).map(&:upcase)
  RUBY

  REFUSED = <<~'RUBY'
    Order.all.reject(&:note).map { |order| order.note.upcase }
    Order.all.select(&:placed_at).map { |order| order.note.upcase }
    Order.all.select(&:note).map { |order| order.note.upcaes }
    Order.all.select { |one| one.note.blank? }.map { |order| order.note.upcase }
    Order.all.reject { |one| one.note&.blank? }.map { |order| order.note.upcase }
    Order.all.reject { |one| one.note&.nil? }.map { |order| order.note.upcase }
    Order.all.reject { |one| one.note&.! }.map { |order| order.note.upcase }
    Order.all.select { |one| one.note || one.placed_at }.map { |order| order.note.upcase }
    Order.all.select(&:note).map(&:customer).compact.flat_map(&:orders).map { |order| order.note.upcase }
    Order.where(status: "paid").map { |order| order.note.upcase }
    Order.where.not(note: nil, placed_at: nil).map { |order| order.note.upcase }
    Order.where.not(note: "a").map { |order| order.note.upcase }
    Order.where.not(note: nil).unscope(:where).map { |order| order.note.upcase }
    Order.where.not(customer: nil).map { |order| order.customer.name }
    Order.where.not(placed_at: nil).pluck(:note).map(&:upcase)
    Order.where.not(placed_at: nil).pluck(:placed_at).map(&:to_dat)
    Order.joins(:line_items).map { |order| order.coupon.code.upcase }
    Order.left_joins(:coupon).map { |order| order.coupon.code.upcase }
    Order.joins(:coupon).map { |order| order.coupon.cod.upcase }
    Order.unsent.map { |order| order.placed_at.to_date }
    Order.maybe_sent(true).map { |order| order.placed_at.to_date }
    Order.sent.unscope(:where).map { |order| order.placed_at.to_date }
    Order.shadowed.map { |order| order.placed_at.to_date }
    Order.where(placed_at: nil..nil).map { |order| order.placed_at.to_date }
    Order.where(placed_at: nil&.beginning_of_day..).map { |order| order.placed_at.to_date }
    Order.where(placed_at: [1.day.ago, nil]).map { |order| order.placed_at.to_date }
    Order.where.not(placed_at: 1.week.ago..).map { |order| order.placed_at.to_date }
    Order.where(created_at: 1.week.ago..).map { |order| order.placed_at.to_date }
    Order.where(placed_at: Order.ends..).map { |order| order.placed_at.to_date }
    Order.where(placed_at: Struct.new(:end_of_day).new(nil).end_of_day..).map { |order| order.placed_at.to_date }
    Order.where(placed_at: ..Hours.new(nil).end_of_day).map { |order| order.placed_at.to_date }
    Order.until(Hours.new(nil)).map { |order| order.placed_at.to_date }
    Order.where(placed_at: 1.week.ago.., **{ placed_at: nil }).map { |order| order.placed_at.to_date }
    Order.where(placed_at: 1.week.ago..).unscope(:where).map { |order| order.placed_at.to_date }
    Order.where(placed_at: 1.week.ago..).map { |order| order.placed_at.to_dat }
    Order.where(placed_at: 1.week.ago..).or(Order.where(note: "a")).map { |order| order.placed_at.to_date }
    Order.where("note like '%gift%'").map { |order| order.note.upcaes }
    Order.where("note like '%gift%' or total > 3").map { |order| order.note.upcase }
    Order.where("note is null").map { |order| order.note.upcase }
    Order.where("coalesce(note, '') = ''").map { |order| order.note.upcase }
    Order.where("total > 3").map { |order| order.note.upcase }
    Order.where("note like '%gift%'").or(Order.where(total: 3)).map { |order| order.note.upcase }
    Order.where("note like '%gift%'").unscope(:where).map { |order| order.note.upcase }
    Order.joins(:customer).where("note like '%gift%'").map { |order| order.note.upcase }
    Order.where("note = 'a' -- ?", 1).map { |order| order.note.upcase }
    Customer.where("note like '%gift%'").flat_map(&:orders).map { |order| order.note.upcase }
  RUBY

  # The scopes of the lines above. A method of the project has the name of
  # `shadowed`.
  SCOPES = <<-'RUBY'
  scope :sent, -> { where.not(placed_at: nil) }
  scope :with_text, ->(text) { sent.where.not(note: nil).where("note LIKE ?", "%#{text}%") }
  scope :cut, -> { joins(:coupon) }
  scope :lately, -> { where(placed_at: 1.week.ago..).order(:placed_at) }
  def self.ends = nil
  scope :until, ->(hours) { where(placed_at: ..hours.end_of_day) }
  scope :unsent, -> { where(placed_at: nil) }
  scope :maybe_sent, ->(sent) { where.not(placed_at: nil) if sent }
  scope :shadowed, -> { where.not(placed_at: nil) }
  RUBY

  # The methods that a class writes for its lists. `patched` has a second body
  # in a module. What a class with one below it writes counts for nothing, and
  # neither does what a model writes, since a macro may write it again.
  LISTS = <<~'RUBY'
    class Lists
      def sent = Order.where.not(placed_at: nil).order(:id)
      def few(size) = sent.limit(size)
      def any = Order.order(:id)
      def patched = Order.where.not(placed_at: nil)
      def tried
        return Order.order(:id) if any.none?
        Order.where.not(placed_at: nil)
      end
      def a = sent.map { |order| order.placed_at.to_date }
      def b = few(3).each { |order| puts order.placed_at.to_date }
      def c = self.sent.map(&:placed_at).map(&:to_date)
      def d = any.map { |order| order.placed_at.to_date }
      def f = patched.map { |order| order.placed_at.to_date }
      def h = tried.map { |order| order.placed_at.to_date }
      def i = sent.map { |order| order.note.upcase }
      def j(other) = other.sent.map { |order| order.placed_at.to_dat }
    end
    class Wide
      def wide = Order.where.not(placed_at: nil)
      def e = wide.map { |order| order.placed_at.to_date }
    end
    class Buyer < ApplicationRecord
      self.table_name = "customers"
      def bought = Order.where.not(placed_at: nil)
      def g = bought.map { |order| order.placed_at.to_date }
    end
  RUBY
  OTHERS = { "narrow" => "class Narrow < Wide\nend\n", "shop_buyer" => "class ShopBuyer < Buyer\n  has_many :bought, class_name: \"Order\", foreign_key: :customer_id\nend\n", "patch" => "module Patch\n  def patched = Order.order(:id)\nend\n", "apart" => "class Apart\n  def sent = Order.order(:id)\nend\n" }.freeze

  def test_a_method_that_is_such_a_chain_stands_for_it
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "lists" => LISTS, **OTHERS }.each { |name, text| Probe.write(dir, "app/services/#{name}.rb", text) }
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/lists.rb")
      lines = LISTS.lines
      found = out.lines.grep(%r{\Aapp/services/lists\.rb}).filter_map { lines[_1[/:(\d+):/, 1].to_i - 1].to_s[/def (\w)\b/, 1] }.uniq
      assert_equal %w[d f h i e g], found, out + err
    end
  end

  def test_what_the_filter_asked_holds_in_the_next_block
    Shop.require!(self)
    lines = (HOLDS + REFUSED).lines(chomp: true)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/services/labels.rb", "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\n")
      path = File.join(dir, "app/models/order.rb")
      File.write(path, File.read(path).sub(/^end\s*\z/) { SCOPES + "end\n" })
      Probe.write(dir, "app/services/shadow.rb", "class Shadow\n  def shadowed = 1\nend\nHours = Struct.new(:end_of_day)\n")
      out = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/labels.rb")[1]
      found = out.lines.grep(%r{\Aapp/services/labels\.rb}).map { lines[_1[/:(\d+):/, 1].to_i - 2] }.uniq
      assert_equal REFUSED.lines(chomp: true), found, out
    end
  end

  def test_a_scope_is_read_only_where_the_texts_write_one_query_for_its_name
    scopes = ->(*texts) { Sigfactory::FilteredReaders.scopes(texts.each_with_index.to_h { |text, at| ["#{at}.rb", text] }) { _1 == "late" }.keys }
    once = "scope :sent, -> { where.not(placed_at: nil) }"
    assert_equal %i[sent], scopes.call(once)
    assert_equal %i[sent], scopes.call(once.sub(":sent", '"sent"'))
    assert_empty scopes.call(once, once)
    assert_empty scopes.call(once, "scope :sent, Sent") # another query, wherever it is
    assert_empty scopes.call(once, "scope name, -> { all }")
    assert_empty scopes.call(once.sub("sent", "late"))
    assert_empty scopes.call("scope :sent, -> { late.where.not(placed_at: nil) }")
    assert_empty scopes.call("scope :sent, -> { return all if open?; where.not(placed_at: nil) }")
    assert_empty scopes.call("scope :sent, -> { where.not(placed_at: nil) unless open? }")
  end
end
