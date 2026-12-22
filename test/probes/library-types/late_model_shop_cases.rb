# A method that Rails gives a model, with another body after the boot: a
# column, an association, an enum's question, an alias, and the query methods
# of the class and of its relation. The type of each came from Rails.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/late_model.rb" => <<~RUBY
      class LateModel
        def fake
          Order.class_eval do
            def note = 7
            def customer = "local"
            def paid? = "local"
            def total = "local"
            def note? = "local"
            def line_items = "local"
            def remark = 7
          end
          Order.define_singleton_method(:where) { |*| "local" }
          Order.define_singleton_method(:exists?) { |*| "local" }
          Order.define_singleton_method(:create!) { |*| "local" }
          Order::ActiveRecord_Relation.define_method(:exists?) { |*| "local" }
          Coupon.define_singleton_method(:where) { |*| "local" }
        end

        def read_note = Order.new.note
        def read_customer = Order.new.customer
        def ask_paid = Order.new.paid?
        def read_total = Order.new.total
        def ask_note = Order.new.note?
        def read_items = Order.new.line_items
        def read_remark = Order.new.remark
        def find_some = Order.where(id: 1)
        def ask_some = Order.exists?
        def make_one = Order.create!
        def ask_all = Order.all.exists?
        def find_in_the_subclass = GiftCoupon.where(id: 1)
        def beside_it = Comment.exists?
      end
    RUBY
  }
}.freeze
LOCAL = "\"local\""
CASES = [
  ["a column", nil, "7", "LateModel#read_note"],
  ["an association", nil, LOCAL, "LateModel#read_customer"],
  ["an enum's question", nil, LOCAL, "LateModel#ask_paid"],
  ["a column with a type of the app", nil, LOCAL, "LateModel#read_total"],
  ["a column's question", nil, LOCAL, "LateModel#ask_note"],
  ["a collection", nil, LOCAL, "LateModel#read_items"],
  ["an alias of a column", nil, "7", "LateModel#read_remark"],
  ["where", nil, LOCAL, "LateModel#find_some"],
  ["exists?", nil, LOCAL, "LateModel#ask_some"],
  ["create!", nil, LOCAL, "LateModel#make_one"],
  ["exists? of the relation", nil, LOCAL, "LateModel#ask_all"],
  ["where of the parent", nil, LOCAL, "LateModel#find_in_the_subclass"],
  ["exists? of another model", nil, "false", "LateModel#beside_it"]
].freeze
