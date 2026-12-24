# frozen_string_literal: true

# A `tap` or `reload` that Rails makes on the model, by a macro or for a column.
cust = File.read("#{ENV.fetch("APP")}/app/models/customer.rb"); schema = File.read("#{ENV.fetch("APP")}/db/schema.rb")
model = ->(text) { { "app/models/customer.rb" => cust.sub("  include Labelled\n", "  include Labelled\n  #{text}\n") } }
qq = { "app/services/qq.rb" => "class Qq\n  def zone = Customer.first!.reload\nend\n" }
f = ->(name, more, pre = "Customer.create!(name: 'a'); ") { [name, qq.merge(more), "#{pre}Qq.new.zone", "Qq#zone"] }
[
  f["has_many :tap", model["has_many :tap, class_name: 'Order'"]],
  f["store accessors: tap", model["store :preferences, accessors: [:tap]"]],
  f["class_attribute :tap", model["class_attribute :tap, default: 3"]],
  f["mattr_accessor :tap", model["mattr_accessor :tap, default: 3"]],
  f["has_one_attached :tap", model["has_one_attached :tap"]],
  f["composed_of :tap", model["composed_of :tap, class_name: 'Address', mapping: { name: :street }"]],
  f["a column named tap", { "db/schema.rb" => schema.sub("t.string \"email\"", "t.string \"email\"\n    t.string \"tap\"") }, "ActiveRecord::Schema.verbose = false; load 'db/schema.rb'; Customer.reset_column_information; Customer.create!(name: 'a'); "],
  f["a Data member named tap", { "app/services/zt.rb" => "Zt = Data.define(:tap)\n" }],
  f["belongs_to :reload of a has_one", model["has_one :reload, class_name: 'Order'"]],
  f["store_accessor :reload", model["store_accessor :preferences, :reload"]]
]
