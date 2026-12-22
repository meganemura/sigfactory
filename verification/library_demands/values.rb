# frozen_string_literal: true

# Which places of a library's methods refuse every value that is no T, where T
# is the type that the signature gives the place.
#
#   cd <booted copy of the shop> && bin/rails runner <this file>
#
# A parameter handed to such a place holds a T on every run that ends without
# an exception, whoever called. At any other place only the callers can say
# what the parameter holds, and a caller that the signature refuses may work.
require "delegate"
require "digest"
require "ipaddr"
require "openssl"
require "tmpdir"

ActiveRecord::Base.logger = nil
ActiveRecord::Schema.verbose = false
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
load Rails.root.join("db/schema.rb")

ToPath = Struct.new(:to_path)
ToStr = Struct.new(:to_str)

CUSTOMER = Customer.create!(name: "Ann")
ORDER = Order.create!(customer: CUSTOMER)
COUPON = Coupon.create!(code: "A", percent: 3)
SHIPMENT = Tracking::Shipment.create!(number: "1")
DIR = Dir.mktmpdir
at_exit { FileUtils.remove_entry(DIR) }

VALUES = {
  "nil" => nil, "false" => false, "true" => true, "1" => 1, "1.5" => 1.5, ":paid" => :paid,
  "\"a\"" => "a", "\"::1\"" => "::1", "\"127.0.0.1\"" => "127.0.0.1", "\"1\"" => "1", "\"2026-01-02\"" => "2026-01-02", "[1]" => [1], "[\"a\"]" => ["a"], "[]" => [], "{}" => {},
  "Date" => Date.new(2026, 1, 2), "Time" => Time.utc(2026, 1, 2), "Pathname" => Pathname("a"),
  "to_str" => ToStr.new("a"), "to_path" => ToPath.new("a"), "Object" => Object.new,
  "customer" => CUSTOMER, "order" => ORDER, "coupon" => COUPON, "shipment" => SHIPMENT,
  "a Set of orders" => Set[ORDER], "[order]" => [ORDER], "orders" => Order.all,
  "delegator" => SimpleDelegator.new(CUSTOMER)
}.freeze

text = ->(v) { v.is_a?(String) }
string = ->(v) { v.is_a?(String) || v.respond_to?(:to_str) }
path = ->(v) { string[v] || v.respond_to?(:to_path) }
maybe = ->(*types) { ->(v) { v.nil? || types.any? { _1 === v } } }
column = ->(*types) { ->(v) { types.any? { _1 === v } } }
listed = lambda do |*types|
  one = maybe[*types]
  ->(v) { one[v] || v.is_a?(ActiveRecord::Relation) || (v.is_a?(Array) && v.all?(&one)) }
end
orders = ->(v) { v.is_a?(ActiveRecord::Relation) || (v.is_a?(Array) && v.all?(Order)) }

# The place, what the signature takes there, and the call.
PLACES = {
  "Coupon.create!(percent:)" => [column[Integer], ->(v) { Coupon.create!(code: "B", percent: v) }],
  "Coupon.new(percent:)" => [column[Integer], ->(v) { Coupon.new(percent: v) }],
  "Coupon.create!(expires_on:)" => [maybe[Date], ->(v) { Coupon.create!(code: "B", percent: 1, expires_on: v) }],
  "Shipment.create!(number:)" => [column[String], ->(v) { Tracking::Shipment.create!(number: v) }],
  "Order.create!(note:)" => [maybe[String], ->(v) { Order.create!(customer: CUSTOMER, note: v) }],
  "Order.create!(placed_at:)" => [maybe[Time, ActiveSupport::TimeWithZone], ->(v) { Order.create!(customer: CUSTOMER, placed_at: v) }],
  "coupon.update!(percent:)" => [column[Integer], ->(v) { COUPON.update!(percent: v) }],
  "Order.create!(customer:)" => [maybe[Customer], ->(v) { Order.create!(customer: v) }],
  "Order.new(customer:)" => [maybe[Customer], ->(v) { Order.new(customer: v) }],
  "Order.create!(coupon:)" => [maybe[Coupon], ->(v) { Order.create!(customer: CUSTOMER, coupon: v) }],
  "order.update!(coupon:)" => [maybe[Coupon], ->(v) { ORDER.update!(coupon: v) }],
  "Customer.new(last_order:)" => [maybe[Order], ->(v) { Customer.new(last_order: v) }],
  "Customer.new(orders:)" => [orders, ->(v) { Customer.new(orders: v) }],
  "Comment.new(commentable:)" => [maybe[ActiveRecord::Base], ->(v) { Comment.new(commentable: v) }],
  "Coupon.where(percent:)" => [listed[Integer, Range], ->(v) { Coupon.where(percent: v).to_a }],
  "Coupon.find_by(expires_on:)" => [listed[Date, Range], ->(v) { Coupon.find_by(expires_on: v) }],
  "Scan.where(shipment:)" => [listed[Tracking::Shipment], ->(v) { Tracking::Scan.where(shipment: v).to_a }],
  "Coupon.find_or_create_by!(percent:)" => [column[Integer], ->(v) { Coupon.create_with(code: "C").find_or_create_by!(percent: v) }],
  "Order.first_or_create!(customer:)" => [maybe[Customer], ->(v) { Order.where(id: ORDER.id).first_or_create!(customer: v) }],
  "File.join(x, \"b\")" => [path, ->(v) { File.join(v, "b") }],
  "IO.write(x, \"\")" => [path, ->(v) { Dir.chdir(DIR) { IO.write(v, "") } }],
  "Digest::SHA256.hexdigest(x)" => [string, ->(v) { Digest::SHA256.hexdigest(v) }],
  "OpenSSL::HMAC.hexdigest(\"SHA256\", x, \"a\")" => [text, ->(v) { OpenSSL::HMAC.hexdigest("SHA256", v, "a") }],
  "IPAddr.new(x)" => [text, ->(v) { IPAddr.new(v) }],
  "IPAddr.new(x, Socket::AF_INET)" => [text, ->(v) { IPAddr.new(v, Socket::AF_INET) }]
}.freeze

def runs?(call, value)
  ActiveRecord::Base.transaction(requires_new: true) do
    call.call(value)
    @ran = true
    raise ActiveRecord::Rollback
  end
  @ran
rescue Exception # rubocop:disable Lint/RescueException
  false
ensure
  @ran = false
  [ORDER, COUPON].each(&:reload)
end

guards = 0
PLACES.each do |name, (type, call)|
  outside = VALUES.reject { |_, value| type.call(value) }
  ran = outside.select { |_, value| runs?(call, value) }.keys
  inside = VALUES.any? { |_, value| type.call(value) && runs?(call, value) }
  guards += 1 if ran.empty?
  verdict = ran.empty? ? "refuses all #{outside.size}" : "#{ran.size} of #{outside.size} run: #{ran.join(", ")}"
  puts "#{name.ljust(44)} #{verdict}#{" (NO T RUNS)" unless inside}"
end
puts "\n#{guards} of #{PLACES.size} places refuse every value that is no T"
