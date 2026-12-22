# frozen_string_literal: true

# Bodies in which the parameter is an argument of a library's call on every
# run, and that still end well with a value the library refuses.
#
#   cd <booted copy of the shop> && bin/rails runner <this file>
#
# The value is an Order where the signature takes a Customer.
ActiveRecord::Base.logger = nil
ActiveRecord::Schema.verbose = false
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
load Rails.root.join("db/schema.rb")
$VERBOSE = nil

CUSTOMER = Customer.create!(name: "Ann")
ORDER = Order.create!(customer: CUSTOMER)

BODIES = {
  "control: the plain call" => "def f(x) = Order.new(customer: x)",
  "control: a later key of another name" => "def f(x) = Order.new(customer: x, note: \"a\")",
  "rescue of the def" => "def f(x)\n  Order.new(customer: x)\nrescue ActiveRecord::AssociationTypeMismatch\n  nil\nend",
  "rescue modifier" => "def f(x) = (Order.new(customer: x) rescue nil)",
  "ensure that returns" => "def f(x)\n  Order.new(customer: x)\nensure\n  return 1\nend",
  "suppress (a block)" => "def f(x) = suppress(StandardError) { Order.new(customer: x) }",
  "a later key of the same name" => "def f(x) = Order.new(customer: x, customer: CUSTOMER)",
  "a later double splat" => "def f(x, **rest) = Order.new(customer: x, **rest, **{ customer: CUSTOMER })",
  "defined?" => "def f(x) = defined?(Order.new(customer: x))",
  "a call that may not write" => "def f(x) = Order.where(id: ORDER.id).first_or_create!(customer: x)",
  "a call that keeps it for later" => "def f(x) = Order.create_with(customer: x)",
  "a lazy relation" => "def f(x) = Order.where(customer: x)",
  "a job" => "def f(x) = Class.new(ActiveJob::Base) { def perform(x) = Order.new(customer: x) }.new(x)"
}.freeze

BODIES.each do |name, body|
  object = Object.new
  object.instance_eval(body)
  got = begin
    object.f(ORDER)
    "ends well"
  rescue StandardError => e
    "raises #{e.class}"
  end
  puts "#{name.ljust(40)} #{got}"
end
