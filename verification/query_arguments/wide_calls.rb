# frozen_string_literal: true

# Calls whose argument has a type wider than what a query or a write takes,
# to ask of a checkout: does it still say something where the call is wrong,
# and nothing where it runs?
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile SIGFACTORY=<checkout> SHOP=<booted shop> \
#     bundle exec ruby wide_calls.rb <new folder>
#
# RIGHT calls run on the shop's tables. WRONG calls raise, or name a value
# that no row can have. Each stands alone in a method, and `text` is a
# String that the text does not show ("paid"). CASES=reach_calls.rb takes the
# calls of that file.
require "bundler"
require "fileutils"
require "json"
require "open3"

RIGHT = {
  # A Hash with symbol keys, and where it comes from.
  given_create: "Customer.create!(given)",
  given_splat: "Customer.create!(**given)",
  given_splat_more: "Customer.create!(**given, email: text)",
  given_more_splat: "Customer.create!(email: text, **given)",
  given_slice: "Customer.create!(given.slice(:name))",
  given_except: "Customer.create!(given.except(:email))",
  given_strip: "Customer.create!(given.transform_values(&:to_s))",
  given_merge: "Customer.create!({ email: text }.merge(given))",
  given_or: "attributes = given || {}\nCustomer.create!(attributes)",
  local_or_write: "attributes = nil\nattributes ||= { name: text }\nCustomer.create!(attributes)",
  local_index_or: "attributes = { name: text }\nattributes[:email] ||= text\nCustomer.create!(attributes)",
  local_update: "attributes = { name: text }\nattributes.update(email: text)\nCustomer.create!(attributes)",
  local_merge_bang: "attributes = { name: text }\nattributes.merge!(email: text)\nCustomer.create!(attributes)",
  local_case: "attributes = case text\nwhen \"paid\" then { name: text }\nelse { name: \"b\", email: text }\nend\nCustomer.create!(attributes)",
  local_if_grown: "attributes = { name: text }\nattributes = attributes.merge(email: text) if text\nCustomer.create!(attributes)",
  local_mixed: "attributes = { name: text, created_at: Time.current, email: nil }\nCustomer.create!(attributes)",
  local_deleted: "attributes = { name: text, extra: text }\nattributes.delete(:extra)\nCustomer.create!(attributes)",
  local_sliced: "attributes = { name: text, extra: text }\nCustomer.create!(attributes.slice(:name))",
  local_excepted: "attributes = { name: text, extra: text }\nCustomer.create!(attributes.except(:extra))",
  local_rejected: "attributes = { name: text, extra: nil }\nCustomer.create!(attributes.reject { |_, value| value.nil? })",
  local_compact_extra: "attributes = { name: text, email: nil }\nCustomer.create!(attributes.compact)",
  local_renamed: "attributes = { title: text }\nCustomer.create!(attributes.transform_keys { :name })",
  local_shadow: "attributes = { extra: text }\n[1].each { |_; attributes| attributes = { name: text }; Customer.create!(attributes) }",
  local_reused: "attributes = { sku: text }\nattributes.size\nattributes = { name: text }\nCustomer.create!(attributes)",
  local_reused_later: "attributes = { name: text }\nCustomer.create!(attributes)\nattributes = { sku: text }\nattributes.size",
  local_other_branch: "if text == \"none\"\n  attributes = { sku: text }\n  LineItem.new(attributes)\nelse\n  attributes = { name: text }\n  Customer.create!(attributes)\nend",
  local_two_blocks: "[1].each do\n  attributes = { name: text }\n  Customer.create!(attributes)\nend\n[1].each do\n  attributes = { sku: text, unit_price: 3 }\n  LineItem.new(attributes)\nend",
  local_two_lambdas: "one = -> { attributes = { name: text }; Customer.new(attributes) }\ntwo = -> { attributes = { code: text }; Coupon.new(attributes) }\n[one, two].each(&:call)",
  local_ended_branch: "if text == \"none\"\n  attributes = { sku: text }\n  return LineItem.new(attributes)\nend\nattributes = { name: text }\nCustomer.create!(attributes)",
  local_grown_after: "attributes = { name: text }\nCustomer.create!(attributes)\nattributes[:sku] = text\nattributes.size",
  local_grown_removed: "attributes = { name: text, sku: text }\nsku = attributes.delete(:sku)\nCustomer.create!(attributes)\nsku.to_s",
  local_way_reused: "way = \"left\"\nway.size\nway = \"DESC\".downcase\nOrder.order(total: way).to_a",
  local_status_reused: "status = \"Paid\"\nstatus = status.downcase\nOrder.where(status: status).to_a",
  local_status_cleaned: "status = \"done\"\nstatus = \"paid\" if status == \"done\"\nOrder.where(status: status).to_a",
  local_status_mapped: "status = \" paid \"\nOrder.where(status: status.strip).to_a",
  local_two_steps: "attributes = { full_name: text }\nattributes = { name: attributes[:full_name] }\nCustomer.create!(attributes)",
  local_by_kind: "model = text ? Customer : Order\nattributes = text ? { name: text } : { note: text }\nmodel.new(attributes)",
  pairs_to_h: "Customer.create!([[:name, text]].to_h)",
  zipped: "Customer.create!(%i[name email].zip([text, text]).to_h)",
  indexed: "Customer.create!(%i[name email].index_with { text })",
  built_up: "attributes = {}\n%i[name email].each { |key| attributes[key] = text }\nCustomer.create!(attributes)",
  with_object: "Customer.create!(%i[name email].each_with_object({}) { |key, held| held[key] = text })",
  parsed: "Customer.create!(JSON.parse('{\"name\":\"a\"}', symbolize_names: true))",
  struct_to_h: "Customer.create!(Struct.new(:name).new(text).to_h)",
  in_ivar: "@attributes = { name: text }\nCustomer.create!(@attributes)",
  accessor_key: "attributes = { address: Address.new(\"a\", \"b\"), name: text }\nattributes.delete(:address)\nCustomer.new(attributes)",
  owner_id: "attributes = { customer_id: Customer.first!.id, total: 3 }\nOrder.create!(attributes)",
  owner_record: "attributes = { customer: Customer.first!, total: 3, status: text }\nOrder.create!(attributes)",
  owner_lines: "attributes = { customer: Customer.first!, line_items: [LineItem.new(sku: \"a\", unit_price: 1)] }\nOrder.create!(attributes)",
  # The methods that take one.
  find_or_initialize: "Customer.find_or_initialize_by(given)",
  find_or_create: "Customer.find_or_create_by!(given)",
  create_or_find: "Customer.create_or_find_by!(given)",
  first_or_create: "Customer.where(given).first_or_create!(given)",
  create_with: "Customer.create_with(given).first",
  find_by_given: "Customer.find_by!(given)",
  exists: "Customer.exists?(given)",
  not_given: "Customer.where.not(given).to_a",
  rewhere: "Customer.where(given).rewhere(given).to_a",
  destroy_by: "Customer.destroy_by(given)",
  delete_by: "Customer.delete_by(given)",
  sole: "Customer.find_sole_by(given)",
  update_all: "Customer.update_all(given)",
  update_all_text: "changes = { status: text }\nOrder.update_all(changes)",
  owned_build: "changes = { total: 3 }\nCustomer.first!.orders.build(changes)",
  owned_create: "changes = { total: 3 }\nCustomer.first!.orders.create!(changes)",
  owned_where: "changes = { total: 3 }\nCustomer.first!.orders.where(changes).to_a",
  owned_scope: "Order.where(total: 3).create!(owned(Customer.first!))",
  update_soft: "Customer.first!.update(given)",
  update_columns: "Customer.first!.update_columns(given)",
  attributes_writer: "Customer.first!.attributes = given",
  assign: "Customer.first!.assign_attributes(given)",
  insert: "Coupon.insert!({ code: text, percent: 3 }.merge({}))",
  insert_rows: "rows = [1, 2].map { |one| { code: one.to_s, percent: one } }\nCoupon.insert_all!(rows)",
  create_rows: "rows = [1, 2].map { |one| { code: one.to_s, percent: one } }\nCoupon.create!(rows)",
  create_rows_flat: "rows = [{ code: text, percent: 3 }]\nrows << { code: \"b\", percent: 4 }\nCoupon.create!(rows)",
  create_block: "Customer.create!(given) { |made| made.email = text }",
  joined: "filters = { customers: { name: text } }\nOrder.joins(:customer).where(filters).to_a",
  joined_dotted: "filters = { \"customers.name\": text }\nOrder.joins(:customer).where(filters).to_a",
  # An enum and a direction.
  enum_where: "Order.where(status: text).to_a",
  enum_list: "Order.where(status: [text, \"pending\"]).to_a",
  enum_not: "Order.where.not(status: text).to_a",
  enum_find: "Order.find_by(status: text)",
  enum_create: "Order.create!(status: text, customer: Customer.first!)",
  enum_new_or: "Order.new(status: text || \"paid\")",
  enum_presence: "Order.where(status: text.presence).to_a",
  enum_env: "Order.where(status: ENV.fetch(\"NO_SUCH_STATUS\", \"paid\")).to_a",
  enum_each: "%w[paid shipped].each { |status| Order.where(status: status).to_a }",
  enum_each_symbol: "%i[paid shipped].map { |status| Order.new(status: status) }",
  enum_keys: "Order.where(status: Order.statuses.keys).to_a",
  enum_minus: "Order.where(status: Order.statuses.keys - [\"paid\"]).to_a",
  enum_sample: "Order.new(status: Order.statuses.keys.sample)",
  enum_writer: "Order.first!.status = text",
  enum_columns: "Order.first!.update_columns(status: text)",
  enum_interpolated: "Order.where(status: \"p\#{\"aid\"}\").to_a",
  enum_case: "status = case text\nwhen \"paid\" then \"shipped\"\nelse \"paid\"\nend\nOrder.where(status: status).to_a",
  enum_total: "Order.where(status: text, total: 1..3).to_a",
  enum_with_wide_hash: "Order.where(given_status(text)).to_a",
  order_column: "Order.order(column => :desc).to_a",
  order_column_text: "Order.order(column.to_s => :desc).to_a",
  order_both: "Order.order(column => way).to_a",
  order_way: "Order.order(total: way).to_a",
  order_way_text: "Order.order(total: way.to_s).to_a",
  order_reorder: "Order.reorder(column => :desc).to_a",
  order_two: "Order.order(:status, column => :desc).to_a",
  order_pick: "Order.order((text == \"paid\" ? :total : :status) => :desc).to_a",
  order_fetch: "Order.order({ \"a\" => :total }.fetch(\"a\") => :desc).to_a",
  order_owned: "Customer.first!.orders.order(column => :desc).to_a",
  order_shouted: "Order.order(total: \"DESC\").to_a"
}.freeze

WRONG = {
  # A name that the text shows, on another way than the local's own write.
  key_or_write: "attributes = nil\nattributes ||= { nmae: text }\nCustomer.create!(attributes)",
  key_index_or: "attributes = { name: text }\nattributes[:emial] ||= text\nCustomer.create!(attributes)",
  key_update: "attributes = { name: text }\nattributes.update(emial: text)\nCustomer.create!(attributes)",
  key_store: "attributes = { name: text }\nattributes.store(:emial, text)\nCustomer.create!(attributes)",
  key_merge_bang: "attributes = { name: text }\nattributes.merge!(emial: text)\nCustomer.create!(attributes)",
  key_case: "attributes = case text\nwhen \"paid\" then { nmae: text }\nelse { name: text }\nend\nCustomer.create!(attributes)",
  key_begin: "attributes = begin\n  { nmae: text }\nend\nCustomer.create!(attributes)",
  key_and: "attributes = text && { nmae: text }\nCustomer.create!(attributes)",
  key_rescue: "attributes = ({ nmae: text } rescue {})\nCustomer.create!(attributes)",
  key_two_names: "attributes, _ = { nmae: text }, 3\nCustomer.create!(attributes)",
  key_two_writes: "attributes = other = { nmae: text }\nCustomer.create!(attributes)",
  key_tap: "attributes = { nmae: text }.tap { |held| held.size }\nCustomer.create!(attributes)",
  key_ivar: "@attributes = { nmae: text }\nCustomer.create!(@attributes)",
  key_after_delete: "attributes = { nmae: text, extra: text }\nattributes.delete(:extra)\nCustomer.create!(attributes)",
  key_after_change: "attributes = { nmae: text }\nattributes.compact!\nCustomer.create!(attributes)",
  key_slice: "Customer.create!({ nmae: text, extra: text }.slice(:nmae))",
  key_except: "Customer.create!({ nmae: text, extra: text }.except(:extra))",
  key_values: "Customer.create!({ nmae: text }.transform_values(&:to_s))",
  key_with_object: "Customer.create!(%i[nmae email].each_with_object({}) { |key, held| held[key] = text })",
  key_index_with: "Customer.create!(%i[nmae email].index_with { text })",
  key_literal_rows: "rows = [{ code: text, percent: 3 }]\nrows << { cdoe: \"b\", percent: 4 }\nCoupon.create!(rows)",
  key_rows_local: "rows = [1].map do |one|\n  row = { cdoe: one.to_s, percent: one }\n  row\nend\nCoupon.create!(rows)",
  key_other_writer: "attributes = { quantity: 3 }\nCustomer.new(attributes)",
  key_other_accessor: "attributes = { sku: \"a\", unit_price: 3 }\nCustomer.new(attributes)",
  key_where_typed: "filters = { nmae: text }\nCustomer.where(filters).to_a",
  key_accessor_elsewhere: "attributes = { quantity_text: \"3\" }\nCustomer.new(attributes)",
  key_literal: "Customer.create!(nmae: text)",
  key_literal_braces: "Customer.create!({ nmae: text })",
  key_one_local: "attributes = { nmae: text }\nCustomer.create!(attributes)",
  key_joined: "filters = { customers: { nmae: text } }\nOrder.joins(:customer).where(filters).to_a",
  key_owned: "changes = { totl: 3 }\nCustomer.first!.orders.create!(changes)",
  key_splat: "attributes = { nmae: text }\nCustomer.create!(**attributes)",
  # A value that no key of the model takes.
  value_all: "attributes = { code: text, percent: text }\nCoupon.create!(attributes.transform_values { :a..:b })",
  value_nil: "attributes = { name: nil, email: text }\nCustomer.create!(attributes)",
  value_record: "attributes = { customer: Coupon.new, total: 3 }\nOrder.create!(attributes)",
  # A name of an enum or a direction that the text shows.
  enum_literal: "Order.new(status: \"shippd\")",
  enum_one_local: "status = \"shippd\"\nOrder.new(status: status)",
  enum_case: "status = case text\nwhen \"paid\" then \"shippd\"\nelse \"paid\"\nend\nOrder.create!(status: status, customer: Customer.first!)",
  enum_each: "%w[shippd paid].each { |status| Order.new(status: status) }",
  enum_each_symbol: "%i[shippd paid].map { |status| Order.new(status: status) }",
  enum_or_write: "status = nil\nstatus ||= \"shippd\"\nOrder.new(status: status)",
  enum_begin: "status = begin\n  \"shippd\"\nend\nOrder.new(status: status)",
  enum_ivar: "@status = \"shippd\"\nOrder.new(status: @status)",
  enum_changed: "Order.new(status: \"shippd\".strip)",
  enum_up: "Order.new(status: \"paid\".upcase)",
  enum_fetch: "Order.new(status: { \"a\" => \"shippd\" }.fetch(\"a\"))",
  enum_first: "Order.new(status: %w[shippd paid].first)",
  enum_constant: "Order.new(status: Holder::STATE)",
  enum_method: "Order.new(status: state)",
  enum_writer: "status = \"\"\nstatus = \"shippd\" if text\nOrder.first!.status = status",
  enum_writer_case: "Order.first!.status = case text\nwhen \"paid\" then \"shippd\"\nelse \"paid\"\nend",
  order_way_case: "way = case text\nwhen \"paid\" then :dsc\nelse :asc\nend\nOrder.order(total: way).to_a",
  order_column_shown: "column = text == \"paid\" ? :totl : :status\nOrder.order(column => :desc).to_a",
  order_column_case: "column = case text\nwhen \"paid\" then :totl\nelse :status\nend\nOrder.order(column => :desc).to_a",
  order_way_literal: "Order.order(column => :dsc).to_a"
}.freeze

HELPERS = <<~RUBY
  STATE = "shippd"
  def text = "PAID".downcase
  def state = "shippd"
  def column = "total".to_sym
  def way = "DESC".downcase.to_sym
  def owned(customer) = { customer: customer }
  def given_status(text) = { status: text }
  def trim(all) = all.delete(:sku)
  def keep(&block) = block
RUBY

root = File.expand_path(ARGV.fetch(0))
abort "#{root} exists" if File.exist?(root)
FileUtils.cp_r(ENV.fetch("SHOP"), root)
FileUtils.rm_rf("#{root}/sig/sigfactory")
place = {}
text = +"class Holder\n#{HELPERS}"
lists = { right: RIGHT, wrong: WRONG }
if (file = ENV["CASES"])
  more = Module.new.tap { _1.module_eval(File.read(File.join(__dir__, file)), file) }
  lists = { right: more::RIGHT, wrong: more::WRONG }
end
lists.each do |kind, calls|
  calls.each do |name, body|
    from = text.lines.size + 1
    text << "def #{kind}_#{name}(**given)\n#{body.gsub("\\\#{", "\#{")}\nend\n"
    (from..text.lines.size).each { place[_1] = "#{kind}_#{name}" }
  end
end
File.write("#{root}/app/models/holder.rb", "#{text}end\n")
File.write("#{root}/run_holder.rb", <<~RUBY)
  ran = Holder.instance_methods(false).grep(/\\A(right|wrong)_/).to_h do |name|
    said = "runs"
    ActiveRecord::Base.transaction do
      Customer.delete_all; Order.delete_all
      customer = Customer.create!(name: "a", email: "b")
      Order.create!(customer: customer, total: 3)
      Holder.new.public_send(name, name: "a", email: "b")
      raise ActiveRecord::Rollback
    rescue ActiveRecord::Rollback then raise
    rescue Exception => e
      said = "\#{e.class}: \#{e.message.lines.first.to_s.strip[0, 80]}"
      raise ActiveRecord::Rollback
    end
    [name, said]
  end
  File.write("ran.json", JSON.dump(ran))
RUBY
checkout = ENV.fetch("SIGFACTORY")
runs = Thread.new do
  log, = Bundler.with_unbundled_env { Open3.capture2e({ "RAILS_ENV" => "test" }, "bin/rails runner run_holder.rb", chdir: root) }
  File.exist?("#{root}/ran.json") ? JSON.parse(File.read("#{root}/ran.json")) : abort(log)
end
out, err, = Open3.capture3("ruby", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "check", "--no-baseline", "app/models/holder.rb", chdir: root)
lines = out.scan(%r{^app/models/holder\.rb:(\d+):\d+: \[\w+\] (.*)$})
abort "#{out.lines.last(5).join}#{err.lines.last(20).join}" if lines.empty?
said = lines.group_by { |line, _| place[line.to_i] }.transform_values { |rows| rows.map(&:last) }
ran = runs.value
counts = Hash.new(0)
place.values.uniq.each do |name|
  found = said[name]
  ok = ran.fetch(name) == "runs"
  word = if name.start_with?("right_") then found ? "FALSE" : "quiet"
         else found ? "said" : "SILENT"
         end
  counts[word] += 1
  note = ok == name.start_with?("right_") ? "" : " [#{ran.fetch(name)}]"
  puts "#{word.ljust(7)} #{name}#{note} #{found&.first.to_s[0, 140]}"
end
puts "elsewhere: #{said[nil].first(3)}" if said[nil]
puts counts.map { |word, count| "#{word} #{count}" }.join(", ")
