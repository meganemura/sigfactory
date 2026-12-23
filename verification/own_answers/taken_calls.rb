# frozen_string_literal: true

# Calls that hand a record attributes, on models where something else than
# Rails takes part in it. Ruby runs each call in the booted app; one that
# runs there and that `sigfactory check` refuses is a false finding.
#
#   SIGFACTORY=<checkout> ruby taken_calls.rb APP [PATTERN]    # APP: a copy of the shop with its database
require "fileutils"
require "json"
require "open3"
require "tmpdir"

FOUND = "value.is_a?(Integer) ? Customer.find(value) : value"
WRITER = "def customer=(value)\n    super(#{FOUND})\n  end"
# What the model's body holds. LATE is a text of a test, which no boot runs.
MODELS = {
  "Plain" => "", "Writer" => WRITER, "Concern" => "include FindsCustomer",
  "Missing" => "def attribute_writer_missing(name, value) = nil",
  "MissingConcern" => "include TakesAll",
  "Method" => "def method_missing(name, *given) = name.end_with?(\"=\") ? nil : super\n  def respond_to_missing?(name, all = false) = name.end_with?(\"=\") || super",
  "Attributes" => "def attributes=(given)\n    super(given.merge(customer: Customer.first!))\n  end",
  "Write" => "def _write_attribute(name, value) = super",
  "Send" => "def public_send(name, value = nil, *) = name.to_s == \"customer=\" ? super(name, #{FOUND}) : (value.nil? ? super(name) : super(name, value))",
  "Update" => "def update!(given)\n    value = given[:customer]\n    super(given.merge(customer: #{FOUND}))\n  end",
  "UpdateConcern" => "include UpdatesFound",
  "NewConcern" => "extend MakesFound",
  "Build" => "def self.create!(given)\n    value = given[:customer]\n    super(given.merge(customer: #{FOUND}))\n  end",
  "Id" => "def customer_id=(value)\n    super(value.to_s.sub(\"no \", \"\").to_i)\n  end",
  "Total" => "include TakesWords",
  "Status" => "def status=(value)\n    super(value.is_a?(Integer) ? \"paid\" : value)\n  end",
  "Normal" => "normalizes :note, with: ->(note) { note.to_s.strip }",
  "Accessor" => "attr_writer :memo",
  "Alias" => "alias_attribute :memo, :note",
  "Late" => "", "LateConcern" => "", "LateNew" => "", "LateMissing" => "", "LateObject" => ""
}.freeze
LATE = {
  "Late" => "class WayLate\n  #{WRITER}\nend\n",
  "LateConcern" => "WayLateConcern.include(FindsCustomer)\n",
  "LateNew" => "class WayLateNew\n  def initialize(given = nil)\n    value = given && given[:customer]\n    given = given.merge(customer: #{FOUND}) if value\n    super\n  end\nend\n",
  "LateMissing" => "class WayLateMissing\n  def attribute_writer_missing(name, value) = nil\nend\n"
}.freeze
CONCERNS = {
  "finds_customer" => "module FindsCustomer\n  #{WRITER}\nend\n",
  "takes_all" => "module TakesAll\n  def attribute_writer_missing(name, value) = nil\nend\n",
  "updates_found" => "module UpdatesFound\n  def update!(given)\n    value = given[:customer]\n    super(given.merge(customer: #{FOUND}))\n  end\nend\n",
  "makes_found" => "module MakesFound\n  def new(given = nil, &block)\n    value = given && given[:customer]\n    given = given.merge(customer: #{FOUND}) if value\n    super(given, &block)\n  end\nend\n",
  "takes_words" => "module TakesWords\n  def total=(value)\n    super(value.is_a?(Symbol) ? 5 : value)\n  end\nend\n"
}.freeze
SAVED = "Way%s.create!(customer: Customer.first!, total: 5)"
CALLS = {
  "create!" => "Way%s.create!(customer: 1, total: 5)", "create" => "Way%s.create(customer: 1, total: 5)", "new" => "Way%s.new(customer: 1, total: 5)", "build" => "Way%s.build(customer: 1)",
  "a list" => "Way%s.create!([{ customer: 1, total: 5 }])", "where" => "Way%s.where(total: 5).create!(customer: 1)", "all.new" => "Way%s.all.new(customer: 1)", "scoping" => "Way%s.where(total: 5).build(customer: 1)",
  "find_or_create_by!" => "Way%s.find_or_create_by!(note: \"a\", customer: Customer.first!, total: 5) { |it| it.customer = 1 }", "create_with" => "Way%s.create_with(customer: 1, total: 5).find_or_create_by!(note: \"b\")",
  "find_or_initialize_by" => "Way%s.where(note: \"zz\").first_or_initialize(customer: 1)", "first_or_create!" => "Way%s.where(note: \"zy\").first_or_create!(customer: 1, total: 5)",
  "update!" => "#{SAVED}.update!(customer: 1)", "update" => "#{SAVED}.update(customer: 1)", "assign" => "#{SAVED}.assign_attributes(customer: 1)", "attributes=" => "#{SAVED}.attributes = { customer: 1 }",
  "write" => "#{SAVED}.customer = 1", "update_attribute" => "#{SAVED}.update_attribute(:customer, 1)", "class update" => "(it = #{SAVED}; Way%s.update(it.id, customer: 1))", "class update!" => "(it = #{SAVED}; Way%s.update!(it.id, customer: 1))",
  "block" => "Way%s.new { |it| it.customer = 1 }", "block of create" => "Way%s.create!(total: 5) { |it| it.customer = 1 }", "dup" => "#{SAVED}.dup.assign_attributes(customer: 1)", "then" => "Way%s.new.tap { |it| it.update(customer: 1) }",
  "typo" => "Way%s.new(custmer: 1)", "typo in create!" => "Way%s.create!(customer: Customer.first!, total: 5, custmer: 1)", "typo in update!" => "#{SAVED}.update!(custmer: 1)", "typo written" => "#{SAVED}.custmer = 1", "typo in assign" => "#{SAVED}.assign_attributes(custmer: 1)", "typo in create_with" => "Way%s.create_with(custmer: 1, total: 5).new",
  "id" => "Way%s.create!(customer_id: \"no 1\", total: 5)", "id written" => "Way%s.new.customer_id = :one", "total" => "Way%s.new(total: :five)", "total written" => "Way%s.new.total = :five", "status" => "Way%s.new(status: 1)", "status written" => "Way%s.new.status = 1", "status update" => "#{SAVED}.update!(status: 1)",
  "memo" => "Way%s.new(memo: 1)", "memo written" => "Way%s.new.memo = \"a\"", "note" => "Way%s.new(note: 1)", "note written" => "Way%s.new.note = 5",
  "of a customer" => "Customer.first!.way_%u.create!(customer: 1, total: 5)", "of a customer, build" => "Customer.first!.way_%u.build(customer: 1)", "of a customer, new typo" => "Customer.first!.way_%u.new(custmer: 1)", "of a customer, assigned" => "Customer.first!.way_%u = [1]",
  "of a tag" => "WayTag.new.build_way_%o(customer: 1)", "of a tag, create" => "WayTag.new.create_way_%o!(customer: 1, total: 5)", "of a tag, typo" => "WayTag.new.build_way_%o(custmer: 1)"
}.freeze

tool = File.expand_path(ENV.fetch("SIGFACTORY"))
pattern = Regexp.new(ARGV[1] || "")
snake = ->(name) { name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase }
cases = MODELS.keys.product(CALLS.keys).select { |pair| pair.join(" ").match?(pattern) }
Dir.mktmpdir do |folder|
  FileUtils.cp_r("#{File.expand_path(ARGV.fetch(0))}/.", folder)
  put = lambda do |path, text|
    FileUtils.mkdir_p(File.dirname("#{folder}/#{path}"))
    File.write("#{folder}/#{path}", text)
  end
  CONCERNS.each { |name, text| put.("app/models/concerns/#{name}.rb", text) }
  MODELS.each { |name, body| put.("app/models/way_#{snake.(name)}.rb", "class Way#{name} < ApplicationRecord\n  self.table_name = \"orders\"\n  attribute :customer_id, Customer::Id.type\n  attribute :total, Money::Type.new\n  enum :status, { pending: \"pending\", paid: \"paid\" }\n  belongs_to :customer\n  #{body}\nend\n") }
  LATE.each { |name, text| put.("test/lib/#{snake.(name)}_test.rb", text) }
  put.("app/models/way_tag.rb", "class WayTag < ApplicationRecord\n  self.table_name = \"line_items\"\n#{MODELS.keys.map { "  belongs_to :way_#{snake.(_1)}, foreign_key: :order_id, optional: true\n" }.join}end\n")
  customer = "#{folder}/app/models/customer.rb"
  File.write(customer, File.read(customer).sub(/^class Customer.*\n/) { "#{_1}#{MODELS.keys.map { |name| "  has_many :way_#{snake.(name)}s, class_name: \"Way#{name}\"\n" }.join}" })
  lines = cases.map { |model, call| CALLS.fetch(call).gsub("%s", model).gsub("%u", "#{snake.(model)}s").gsub("%o", snake.(model)) }
  # A checker takes long over one file of a thousand calls.
  callers = lines.each_with_index.each_slice(150).map.with_index do |slice, part|
    path = "app/models/way_callers#{part}.rb"
    put.(path, "class WayCallers#{part}\n#{slice.map { |line, at| "  def c#{at} = (#{line})\n" }.join}end\n")
    path
  end
  put.("run.rb", <<~RUBY)
    require "json"
    #{LATE.keys.map { "load \"test/lib/#{snake.(_1)}_test.rb\"" }.join("\n")}
    Customer.create!(name: "Ann") unless Customer.first
    said = Array.new(#{cases.size}) do |at|
      it = nil
      ActiveRecord::Base.transaction do
        it = begin
          Object.const_get("WayCallers\#{at / 150}").new.public_send("c\#{at}")
          "ok"
        rescue StandardError, NotImplementedError => e
          e.class.to_s
        end
        raise ActiveRecord::Rollback
      end
      it
    end
    puts "SAID \#{JSON.generate(said)}"
  RUBY
  out, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil }, "bin/rails", "runner", "run.rb", chdir: folder)
  said = JSON.parse(out[/^SAID (.*)/, 1] || abort(out.lines.first(8).join))
  run = ->(*all) { Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tool}/Gemfile" }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", *all, chdir: folder) }
  written, status = run.("rbs")
  abort written unless status.success?
  checked, = run.("check", "--no-baseline", *callers)
  refused = Hash.new { |all, at| all[at] = [] }
  checked.scan(/way_callers(\d+)\.rb:(\d+)(.*)/) { |part, line, text| refused[part.to_i * 150 + line.to_i - 2] << text.strip.gsub(/\s+/, " ") }
  # What the shop refuses on a model that is Rails own in all, such as a
  # number for a text column, is a choice of the types and not about this.
  chosen = cases.each_with_index.filter_map { |(model, call), at| call if model == "Plain" && said[at] == "ok" && refused.key?(at) }
  counts = Hash.new(0)
  cases.each_with_index do |(model, call), at|
    verdict = if said[at] == "ok" then refused.key?(at) ? (chosen.include?(call) ? "as Plain" : "FALSE") : "runs" else refused.key?(at) ? "refused" : "let through" end
    counts[verdict] += 1
    puts "#{verdict.ljust(8)} #{model.ljust(14)} #{call.ljust(24)} #{refused[at].first.to_s[0, 130] if verdict == "FALSE"}" if verdict == "FALSE" || ENV["ALL"]
    puts "PLAIN let through: #{call} (#{said[at]})" if model == "Plain" && verdict == "let through"
  end
  puts counts.inspect
end
