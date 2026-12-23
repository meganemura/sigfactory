# frozen_string_literal: true

# Ways a method hands its parameter to a belongs_to, for the rule that gives
# such a parameter the class of the association since Active Record raises
# for any other value (AssociationWrites). Each form has models of its own
# on the shop's tables, so that none hides another. It runs in a booted copy
# of the shop with thirteen values, and sigfactory says which parameters it
# gives the class. "WRONG" is a class where another value comes back.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby forms.rb APP [GROUP]
#
# GROUP is `own` (the default) or the name of a form of APART. Those change
# what holds for the whole app, so each one runs in an app of its own. ONLY,
# a pattern, picks some of the others by their names.
require "fileutils"
require "json"
require "open3"

MODEL = "class ORDER < ApplicationRecord\n  self.table_name = \"orders\"\n  self.inheritance_column = nil\n  belongs_to :customer\n  attribute :total, :integer, default: 1\n  attribute :customer_id, Customer::Id.type\nMOREend\n"
# Name => [what the model holds besides, the class with self.give(x), more classes]
FORMS = {
  "create!" => ["", "def self.give(x) = ORDER.create!(customer: x)"],
  "new" => ["", "def self.give(x) = ORDER.new(customer: x)"],
  "the writer" => ["", "def self.give(x)\n  ORDER.new.customer = x\nend"],
  "update" => ["", "def self.give(x) = ORDER.create!(customer: Customer.first!, total: 1).update(customer: x)"],
  "on the model" => ["  def self.give(x) = create!(customer: x)\n", "def self.give(x) = ORDER.give(x)"],
  # What a call holds beside the association.
  "a splat after" => ["", "def self.give(x) = made(x, customer: Customer.first!)\ndef self.made(x, **more) = ORDER.create!(customer: x, **more)"],
  "a splat ahead" => ["", "def self.give(x) = made(x, customer: Customer.first!)\ndef self.made(x, **more) = ORDER.create!(**more, customer: x)"],
  "a literal splat after" => ["", "def self.give(x) = ORDER.create!(customer: x, **{ customer: Customer.first! })"],
  "a string key after" => ["", "def self.give(x) = ORDER.create!(customer: x, \"customer\" => Customer.first!)"],
  "a string key ahead" => ["", "def self.give(x) = ORDER.create!(\"customer\" => Customer.first!, customer: x)"],
  "a return beside" => ["", "def self.give(x) = ORDER.create!(customer: x, total: (return 1 if x))"],
  "a return in a block beside" => ["", "def self.give(x) = ORDER.create!(customer: x, total: [1].each { return 1 })"],
  "a throw beside" => ["", "def self.give(x) = catch(:done) { ORDER.create!(customer: x, total: throw(:done, 1)) }"],
  "a block that breaks" => ["", "def self.give(x) = ORDER.create!(customer: x) { |row| break row }"],
  "a hash in braces" => ["", "def self.give(x) = ORDER.create!({ customer: x })"],
  "a list of hashes" => ["", "def self.give(x) = ORDER.create!([{ customer: x }])"],
  "merged" => ["", "def self.give(x) = ORDER.create!({ customer: x }.merge(customer: Customer.first!))"],
  "the key and the id" => ["", "def self.give(x) = ORDER.create!(customer: x, customer_id: Customer.first!.id)"],
  # What is caught, and by whom.
  "rescued" => ["", "def self.give(x)\n  ORDER.create!(customer: x)\nrescue ActiveRecord::ActiveRecordError\n  nil\nend"],
  "rescued beside" => ["", "def self.give(x) = (ORDER.create!(customer: x) rescue nil)"],
  "ensure returns" => ["", "def self.give(x)\n  ORDER.create!(customer: x)\nensure\n  return 1\nend"],
  "rescued by a method" => ["", "def self.give(x) = quietly { ORDER.create!(customer: x) }\ndef self.quietly\n  yield\nrescue StandardError\n  nil\nend"],
  "suppress" => ["", "def self.give(x) = suppress(StandardError) { ORDER.create!(customer: x) }"],
  "suppress of the model" => ["", "def self.give(x) = ORDER.suppress { ORDER.create!(customer: x) }"],
  "a transaction" => ["", "def self.give(x) = ORDER.transaction { ORDER.create!(customer: x) }"],
  "a transaction rolled back ahead" => ["", "def self.give(x) = ORDER.transaction { raise ActiveRecord::Rollback if x.nil? || true; ORDER.create!(customer: x) }"],
  "a thread" => ["", "def self.give(x) = Thread.new { ORDER.create!(customer: x) }.tap { _1.report_on_exception = false }"],
  "a lambda kept" => ["", "def self.give(x) = -> { ORDER.create!(customer: x) }"],
  "lazily" => ["", "def self.give(x) = [1].lazy.map { ORDER.create!(customer: x) }"],
  # Another model answers for it.
  "a model below with another class" => ["  def self.give(x) = new(customer: x)\n", "def self.give(x) = ORDERBelow.give(x)", "class ORDERBelow < ORDER\n  belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id\nend\n"],
  "a model below, polymorphic" => ["  def self.give(x) = new(customer: x)\n", "def self.give(x) = ORDERBelow.give(x)", "class ORDERBelow < ORDER\n  attribute :customer_type, :string\n  belongs_to :customer, polymorphic: true\nend\n"],
  "a model below with a has_one" => ["  def self.give(x) = new(customer: x)\n", "def self.give(x) = ORDERBelow.give(x)", "class ORDERBelow < ORDER\n  has_one :customer, class_name: \"Coupon\", foreign_key: :id\nend\n"],
  "a model below, the writer" => ["  def give(x)\n    self.customer = x\n  end\n", "def self.give(x) = ORDERBelow.new.give(x)", "class ORDERBelow < ORDER\n  belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id\nend\n"],
  "a model below, passed" => ["", "def self.give(x) = put(ORDERBelow.new, x)\ndef self.put(order, x)\n  order.customer = x\nend", "class ORDERBelow < ORDER\n  belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id\nend\n"],
  "a class below" => ["", "def self.give(x) = ORDER.create!(customer: x)", "class ORDERCustomer < Customer\nend\n"],
  # The model has the name from something else.
  "composed_of" => ["  composed_of :customer, class_name: \"String\", mapping: { note: :to_s }, allow_nil: true, converter: ->(value) { value.to_s }\n", "def self.give(x) = ORDER.new(customer: x)"],
  "alias_attribute" => ["  alias_attribute :customer, :note\n", "def self.give(x) = ORDER.new(customer: x)"],
  "has_many" => ["  has_many :customer, class_name: \"LineItem\", foreign_key: :order_id\n", "def self.give(x) = ORDER.new(customer: x)"],
  "class_attribute" => ["  class_attribute :customer\n", "def self.give(x) = ORDER.new(customer: x)"],
  "a macro of the app" => ["  extend ORDERMacro\n  taken :customer\n", "def self.give(x) = ORDER.new(customer: x)", "module ORDERMacro\n  def taken(name) = define_method(\"\#{name}=\") { |value| value }\nend\n"],
  "attribute_method_suffix" => ["  attribute_method_suffix \"er=\", parameters: \"value\"\n  define_attribute_method :custom\n  def attributeer=(value)\n    value\n  end\n", "def self.give(x) = ORDER.new(customer: x)"],
  "attribute" => ["  attribute :customer, :string\n", "def self.give(x) = ORDER.new(customer: x)"],
  "attr_accessor" => ["  attr_accessor :customer\n", "def self.give(x) = ORDER.new(customer: x)"],
  "attr_writer in a module" => ["  include ORDERWriter\n", "def self.give(x) = ORDER.new(customer: x)", "module ORDERWriter\n  attr_writer :customer\nend\n"],
  "prepended module" => ["  prepend ORDERWriter\n", "def self.give(x) = ORDER.new(customer: x)", "module ORDERWriter\n  attr_writer :customer\nend\n"],
  "store_accessor" => ["  attribute :extra, :json, default: {}\n  store_accessor :extra, :customer\n", "def self.give(x) = ORDER.new(customer: x)"],
  "delegate" => ["  attr_reader :held\n  after_initialize { @held = 1 }\n  delegate :customer=, to: :holder\n  def holder = @holder ||= Struct.new(:customer).new\n", "def self.give(x) = ORDER.new(customer: x)"],
  "a writer by a computed name" => ["  %w[customer].each { |name| define_method(\"\#{name}=\") { |value| value } }\n", "def self.give(x) = ORDER.new(customer: x)"],
  "a writer that checks" => ["  def customer=(value)\n    super if value.is_a?(Customer)\n  end\n", "def self.give(x) = ORDER.new(customer: x)"],
  "alias_method" => ["  def take(value) = value\n  alias_method :customer=, :take\n", "def self.give(x) = ORDER.new(customer: x)"],
  "has_one after" => ["  has_one :customer, class_name: \"Coupon\", foreign_key: :id\n", "def self.give(x) = ORDER.new(customer: x)"],
  "belongs_to twice" => ["  belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id\n", "def self.give(x) = ORDER.new(customer: x)"],
  "class_name" => ["  belongs_to :owner, class_name: \"Customer\", foreign_key: :customer_id\n", "def self.give(x) = ORDER.new(owner: x)"],
  "nested attributes" => ["  accepts_nested_attributes_for :customer\n", "def self.give(x) = ORDER.new(customer: x)"],
  # What stands between.
  "initialize that drops it" => ["  def initialize(attributes = {}, &) = super(attributes.except(:customer), &)\n", "def self.give(x) = ORDER.new(customer: x)"],
  "assign_attributes that drops it" => ["  def assign_attributes(attributes) = super(attributes.except(:customer))\n", "def self.give(x) = ORDER.new(customer: x)"],
  "own create!" => ["  def self.create!(attributes) = attributes\n", "def self.give(x) = ORDER.create!(customer: x)"],
  "own new" => ["  def self.new(*) = 1\n", "def self.give(x) = ORDER.create(customer: x) rescue 1"],
  "own writing of one" => ["  private def _assign_attribute(key, value) = key == \"customer\" ? nil : super\n", "def self.give(x) = ORDER.new(customer: x)"],
  "own association" => ["  def association(name) = Struct.new(:writer).new(1)\n", "def self.give(x) = ORDER.new.customer = x"],
  "extended object" => ["", "def self.give(x)\n  order = ORDER.new\n  order.extend(ORDERWriter)\n  order.customer = x\nend", "module ORDERWriter\n  def customer=(value)\n    value\n  end\nend\n"],
  "a def on the object" => ["", "def self.give(x)\n  order = ORDER.new\n  def order.customer=(value)\n    value\n  end\n  order.customer = x\nend"],
  # Objects that only look like one.
  "a delegator" => ["", "def self.give(x) = ORDER.new(customer: x.is_a?(Customer) ? SimpleDelegator.new(x) : x)"],
  "two associations" => ["  belongs_to :coupon, optional: true\n", "def self.give(x) = ORDER.new(customer: x, coupon: x)"],
  # The association is declared again once the app runs.
  "later: control" => ["", "def self.give(x) = ORDER.new(customer: x)"],
  "later: belongs_to" => ["", "def self.give(x)\n  ORDER.belongs_to(:customer, class_name: \"Coupon\", foreign_key: :coupon_id)\n  ORDER.new(customer: x)\nend"],
  "later: by send" => ["", "def self.give(x)\n  ORDER.send(:belongs_to, :customer, class_name: \"Coupon\", foreign_key: :coupon_id)\n  ORDER.new(customer: x)\nend"],
  "later: in class_eval" => ["", "def self.give(x)\n  ORDER.class_eval { belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id }\n  ORDER.new(customer: x)\nend"],
  "later: by a kind" => ["", "KIND = :belongs_to\ndef self.give(x)\n  ORDER.public_send(KIND, :customer, class_name: \"Coupon\", foreign_key: :coupon_id)\n  ORDER.new(customer: x)\nend"],
  "later: polymorphic" => ["", "def self.give(x)\n  ORDER.belongs_to(:customer, polymorphic: true, foreign_key: :customer_id, foreign_type: :note)\n  ORDER.new(customer: x)\nend"],
  "later: has_one" => ["", "def self.give(x)\n  ORDER.has_one(:customer, class_name: \"Coupon\", foreign_key: :id)\n  ORDER.new(customer: x)\nend"],
  "later: composed_of" => ["", "def self.give(x)\n  ORDER.composed_of(:customer, class_name: \"String\", mapping: { note: :to_s }, allow_nil: true, converter: ->(value) { value.to_s })\n  ORDER.new(customer: x)\nend"],
  "later: a method of the model" => ["  def self.turn = belongs_to(:customer, class_name: \"Coupon\", foreign_key: :coupon_id)\n", "def self.give(x)\n  ORDER.turn\n  ORDER.new(customer: x)\nend"],
  "later: a concern" => ["", "def self.give(x)\n  ORDER.include(ORDERLate)\n  ORDER.new(customer: x)\nend", "module ORDERLate\n  extend ActiveSupport::Concern\n  included { belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id }\nend\n"],
  "later: names from a list" => ["", "def self.give(x)\n  { customer: \"Coupon\" }.each { |name, one| ORDER.belongs_to(name, class_name: one, foreign_key: :coupon_id) }\n  ORDER.new(customer: x)\nend"],
  "later: attr_accessor" => ["", "def self.give(x)\n  ORDER.attr_accessor(:customer)\n  ORDER.new(customer: x)\nend"],
  "later: a class below, handed on" => ["", "def self.give(x) = passed(Class.new(ORDER) { def self.name = \"Order\"; belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id }, x)\ndef self.passed(model, x) = model.new(customer: x)"],
  "later: a class below, of its own" => ["  def self.give(x) = new(customer: x)\n", "def self.give(x) = Class.new(ORDER) { def self.name = \"Order\"; belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id }.give(x)"],
  "later: a class below, a def" => ["  def give(x)\n    self.customer = x\n  end\n", "def self.give(x) = Class.new(ORDER) { def self.name = \"Order\"; def customer=(one); end }.new.give(x)"],
}.freeze
# These say something of the whole app.
APART = {
  "is_a? of a class" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand\n  def is_a?(_) = true\nend\n", "ORDERStand.new"],
  "is_a? by delegate" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand\n  delegate :is_a?, to: :held\n  def held = Customer.first!\nend\n", "ORDERStand.new"],
  "is_a? by a name" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand\n  %w[is_a?].each { |name| define_method(name) { |_| true } }\nend\n", "ORDERStand.new"],
  "is_a? by an alias" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand\n  def yes(_) = true\n  alias is_a? yes\nend\n", "ORDERStand.new"],
  "is_a? by def_delegators" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand\n  extend Forwardable\n  def_delegators :held, *%i[name is_a?]\n  def held = Customer.first!\nend\n", "ORDERStand.new"],
  "a deprecated object" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand\n  def self.made = ActiveSupport::Deprecation::DeprecatedObjectProxy.new(Customer.first!, \"old\", ActiveSupport::Deprecation.new.tap { _1.silenced = true })\nend\n", "ORDERStand.made"],
  "a proxy of its own" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand < ActiveSupport::ProxyObject\n  def method_missing(name, *given) = Customer.first!.public_send(name, *given)\nend\n", "ORDERStand.new"],
  "a delegator that hands is_a? on" => ["", "def self.give(x) = ORDER.new(customer: x)", "class ORDERStand < SimpleDelegator\n  def self.made = new(Customer.first!)\n  instance_method(:name) rescue nil\n  private_class_method def self.opened = remove_method(:is_a?)\nend\n", "ORDERStand.made"],
}.freeze

app = File.expand_path(ARGV.fetch(0))
group = ARGV[1] || "own"
forms = group == "own" ? FORMS.select { |name, _| name.match?(ENV.fetch("ONLY", "")) } : { group => APART.fetch(group) }
tree = ENV.fetch("SIGFACTORY")
raise "#{app} is there" if File.exist?(app)

system("cp", "-a", ENV.fetch("SHOP"), app) or raise
forms.each_with_index do |(_, (more, body, other)), at|
  text = ->(source) { source.gsub("ORDER", "Case#{at}Order") }
  File.write(File.join(app, "app/models/case#{at}_order.rb"), text.(MODEL.sub("MORE") { more.gsub('\#', "#") }))
  File.write(File.join(app, "app/models/case#{at}_giver.rb"), "class Case#{at}Giver\n#{text.(body).gsub(/^(?=.)/, "  ")}\nend\n")
  next unless other

  text.(other).scan(/^(?:class|module) .*?^end\n/m) { |one| File.write(File.join(app, "app/models/#{one[/(?:class|module) (\w+)/, 1].gsub(/(?<=[a-z0-9])(?=[A-Z])/, "_").downcase}.rb"), one) }
end
File.write(File.join(app, "config/sigfactory.rb"), "#{File.read(File.join(app, "config/sigfactory.rb"))}\nSigfactory.infer_types = true\n")
File.write(File.join(app, "go.rb"), <<~R)
  load "db/schema.rb"
  require "delegate"
  customer = Customer.create!(name: "a")
  coupon = Coupon.create!(code: "a", percent: 3)
  values = { nil: nil, false: false, customer: customer, text: "x", number: 3, coupon: coupon, id: customer.id, empty: {}, hash: { "name" => "a" }, list: [customer], class: Customer, delegator: SimpleDelegator.new(customer), object: Object.new }
  #{"values[:stand] = #{forms.values.first[3].gsub("ORDER", "Case0Order")}" if forms.values.first[3]}
  #{forms.size}.times do |at|
    back = values.select do |_, value|
      ended = false
      ApplicationRecord.transaction do
        Object.const_get("Case\#{at}Giver").give(value)
        ended = true
        raise ActiveRecord::Rollback
      end
      ended
    rescue StandardError, NotImplementedError
      false
    end
    puts "RUBY \#{at} \#{back.keys.join(",")}"
  end
R
log, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "go.rb", chdir: app)
FileUtils.rm_f(File.join(app, "go.rb"))
back = log.scan(/^RUBY (\d+) (.*)$/).to_h { |at, names| [at.to_i, names.split(",")] }
warn log.lines.last(8).join if back.size < forms.size
rbs, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "SIGFACTORY_INTERFACES" => "1", "BUNDLER_VERSION" => nil },
                       "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn rbs.lines.last(3).join
rows = JSON.parse(File.read(File.join(app, ".sigfactory/results.json"))).fetch("interfaces")
counts = Hash.new(0)
forms.each_with_index do |(name, _), at|
  mine = rows.select { _1["owner"].match?(/\A::Case#{at}(?:Giver|Order(?:Below)?)\z/) && _1["parameter"] == "x" }
  classes = mine.flat_map { _1["asks"].grep(/\A::/) }.uniq
  other = back.fetch(at, ["?"]) - %w[nil false] - (classes == %w[::Coupon] ? %w[coupon] : %w[customer])
  verdict = classes.empty? ? (other.empty? ? "missed" : "fine") : other.empty? ? "right" : "WRONG"
  counts[verdict] += 1
  puts format("%-7s %-36s %-24s back: %s%s", verdict, name, classes.join(" "), (back[at] || []).join(","), classes.empty? && mine.any? ? "  (#{mine.filter_map { |row| row["reason"] }.first.to_s[0, 90]})" : "")
end
p counts
