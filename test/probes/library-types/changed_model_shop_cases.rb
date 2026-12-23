# Code that runs after the boot and changes what a model's column or
# association is, by a macro of Rails, by a call on the class that spells the
# name, or by what the class keeps of its columns.
# The values are what Rails 8.1 gives at run time, after `Changes.go`.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/local_count.rb" => "module LocalCount\n  def count = \"local\"\nend\n",
    "app/models/built_name.rb" => <<~RUBY,
      class BuiltName
        def self.go = LineItem.attribute(%w[quan tity].join, :string)
      end
    RUBY
    "app/models/changes.rb" => <<~RUBY
      class Changes
        def self.go
          Order.enum(:placed_at, { a: 0 })
          Order.decorate_attributes([:note]) { ActiveModel::Type::Integer.new }
          Order.belongs_to(:customer, class_name: "Coupon", optional: true)
          LineItem.send(:attribute, :sku, :integer)
          BuiltName.go
          GiftCoupon.send(:default_scope) { extending(LocalCount) }
          Customer.composed_of(:email, class_name: "String", mapping: %w[name to_s], constructor: ->(name) { name.size })
          %i[code].each { |name| Coupon.decorate_attributes([name]) { ActiveModel::Type::Integer.new } }
          Tracking::Shipment.attribute_types["number"] = ActiveModel::Type::Integer.new
          Tracking::Shipment.create!(number: "7")
          Object.const_set(:Comment, Class.new { def body = 7 })
        end

        def enum = Order.new({ "placed_at" => "a" }).placed_at
        def enum_plucked = Order.pluck(:placed_at)
        def decorated = Order.new({ "note" => 7 }).note
        def changed = Order.new({ "note" => 7 }).note_change
        def association = Order.new({ "customer" => Coupon.new }).customer
        def sent = LineItem.new({ "sku" => 7 }).sku
        def composed = Customer.new(name: "local").email
        def computed = Coupon.new({ "code" => 7 }).code
        def built = LineItem.new({ "quantity" => "two" }).quantity
        def scoped = GiftCoupon.count
        def kept = Tracking::Shipment.last!.number
        def constant = Comment.new.body
        def left = Order.new(total: 7).status
      end
    RUBY
  }
}.freeze
COUPON = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object]]"
CASES = [
  ["enum", nil, "\"a\"", "Changes#enum"],
  ["enum in a query", nil, "[\"a\"]", "Changes#enum_plucked"],
  ["decorate_attributes", nil, "7", "Changes#decorated"],
  ["decorate_attributes, the change", nil, "[nil, 7]", "Changes#changed"],
  ["belongs_to of another class", nil, COUPON, "Changes#association"],
  ["attribute through send", nil, "7", "Changes#sent"],
  ["composed_of", nil, "5", "Changes#composed"],
  ["a name the text computes", nil, "7", "Changes#computed"],
  ["a name that no text spells", nil, "\"two\"", "Changes#built"],
  ["default_scope", nil, "\"local\"", "Changes#scoped"],
  ["attribute_types", nil, "7", "Changes#kept"],
  ["const_set of the model's name", nil, "7", "Changes#constant"],
  ["a column that nothing changes", nil, "\"pending\"", "Changes#left"]
].freeze
