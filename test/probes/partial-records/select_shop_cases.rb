# A record of `select` holds the columns the query names. Its id is nil
# where the key is not among them, SQL can put another value under a
# column's name, and status_was of a column that is left out is a bare
# Object. The values are what Active Record 8.1 gives at run time for one
# order in SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/row_mark.rb" => <<~RUBY
      class RowMark < ApplicationRecord
        self.table_name = "orders"
        default_scope { select(:status) }
        def self.key = first!.id
        def self.found = where(status: "paid").last!.id
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      has_many :thin_coupons, -> { select(:code) }, class_name: "Coupon", foreign_key: :percent
      def s0 = Order.first!.status
      def s1 = Order.where(id: 1).last!.status
      def s2 = Order.all.select { _1.total }.first&.id
      def s10 = Order.select(:status).first!.id
      def s11 = Order.where(status: "paid").select(:status).order(:id).first!.id
      def s12 = Order.select("id, NULL AS created_at").first!.created_at
      def s13 = Order.select(:id, "NULL AS created_at").last!.created_at
      def s14 = orders.select(:status).first!.id
      def s15 = Order.select(:id).first!.status_was
      def s16 = Order.thin.first!.id
      def s17 = Order.thin_by_method.first!.id
      def s18 = thin_coupons.first!.id
      def s19 = Order.where(status: "paid").merge(Order.select(:status)).first!.id
      def s20 = Order.select(:id).reselect(:status).first!.id
      def s21 = Order.select(:status).map(&:id).first
      def s22 = Order.where(status: "paid").thin.first!.id

    RUBY
    ["app/models/order.rb", "  belongs_to :customer", <<~RUBY.gsub(/^(?=.)/, "  ")]
      scope :thin, -> { where(status: "paid").select(:status) }
      def self.thin_by_method = select(:status)
    RUBY
  ]
}.freeze
CASES = [
  ["s0 control", nil, "\"paid\"", "Customer#s0"],
  ["s1 control in a chain", nil, "\"paid\"", "Customer#s1"],
  ["s2 control select with a block", nil, "nil", "Customer#s2"],
  ["s10 the key left out", nil, "nil", "Customer#s10"],
  ["s11 in a chain", nil, "nil", "Customer#s11"],
  ["s12 SQL under a column's name", nil, "nil", "Customer#s12"],
  ["s13 SQL beside a column", nil, "nil", "Customer#s13"],
  ["s14 on an association", nil, "nil", "Customer#s14"],
  ["s15 status_was of a column left out", nil, "Object.new", "Customer#s15"],
  ["s16 a named scope", nil, "nil", "Customer#s16"],
  ["s17 a class method", nil, "nil", "Customer#s17"],
  ["s18 an association's scope", nil, "nil", "Customer#s18"],
  ["s19 merge", nil, "nil", "Customer#s19"],
  ["s20 reselect", nil, "nil", "Customer#s20"],
  ["s21 map", nil, "nil", "Customer#s21"],
  ["s22 a named scope on a relation", nil, "nil", "Customer#s22"],
  ["s23 a default scope", nil, "nil", "RowMark.key"],
  ["s24 a default scope, in a chain", nil, "nil", "RowMark.found"]
].freeze
