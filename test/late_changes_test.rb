# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/late_changes"
require "sigfactory/signatures"

# Which calls may change a column or an association of a model. The names
# and the models are given, and each text stands alone. Whether the boot
# ran the call is the caller's question (replaced_readers_test.rb).
class LateChangesTest < Minitest::Test
  NAMES = Set["placed_at", "total", "customer", "markdown_body"].freeze
  MODELS = { "Order" => ["Order"], "Shop::Cart" => ["Shop::Cart"], "ApplicationRecord" => ["Order", "Shop::Cart"] }.freeze
  # A model that the text names, and any model.
  ORDER = ["Order"].freeze
  ANY = nil

  def found(text, more = {})
    rows = Sigfactory::LateChanges.new({ "app/services/late.rb" => text, **more }, names: NAMES, columns: %w[placed_at total], models: MODELS).definitions
    rows.select { _1.path == "app/services/late.rb" }.map { [_1.owners, _1.names] }
  end

  def test_a_signed_finder_changes_nothing
    assert_empty found("def go(id) = Order.find_signed!(id, purpose: :total)")
    refute_empty found("def go(id) = Order.find_other!(id, purpose: :total)")
  end

  def test_delegate_reads_the_instance_of_the_declaring_class
    call = "delegate :present?, to: :@attributes"
    plain = "class ShipmentReply; #{call}; end"
    assert_empty found(plain)
    refute_empty found(plain, "app/custom.rb" => "def self.delegate(*args); end")
    ["Reply = Order; class Reply; #{call}; end", "class Object; #{call}; end",
     "class Order; #{call}; end", "class Reply < Order; #{call}; end",
     "module Info; #{call}; end", "class Reply; Order.#{call}; end",
     "class Reply; Order.class_eval { #{call} }; end",
     "class Reply; delegate :present?, to: :@attributes, **options; end",
     "class Reply; #{call}; Order.new.instance_variable_get(:@attributes); end"].each do |text|
      assert_includes found(text), [ANY, %w[placed_at total]], text
    end
  end

  # A file that is loaded later may write a class below a model, which the
  # booted app does not hold: a variable of the model holds its objects too.
  def test_a_class_below_a_model_reaches_the_model
    again = "belongs_to :customer, class_name: \"Coupon\""
    assert_equal [[ORDER, ["customer"]]], found("class Below < Order\n  #{again}\nend")
    assert_equal [[ORDER, ["customer"]]], found("module Late\n  class Below < ::Order; end\n  class Lower < Below\n    #{again}\n  end\nend")
    assert_equal [[ORDER, ["customer"]]], found("Below.#{again}", "app/below.rb" => "class Below < Order\nend")
    # A class that the texts write in the namespace stands ahead of the model.
    assert_empty found("module Late\n  class Order; end\n  class Below < Order\n    #{again}\n  end\nend")
    # Only a model's own objects are in a variable of the model.
    assert_empty found("class Below < ApplicationRecord\n  #{again}\nend")
    assert_empty found("class Apart < Struct.new(:a)\n  #{again}\nend")
  end

  def go(code) = "class Late\n  def go(any, name) = #{code}\nend"

  def test_a_call_on_a_model_that_spells_the_name_counts
    ["Order.enum(:placed_at, { a: 0 })", "Order.enum(placed_at: { a: 0 })", "Order.serialize(\"placed_at\", coder: JSON)", "Order.decorate_attributes([:placed_at]) { Whole.new }",
     "Order.composed_of(:placed_at, class_name: \"String\")", "Order.monetize(:placed_at)", "Order.of_a_gem(of: { it: [\"placed_at\"] })", "Order.of_a_gem(\"placed_at=\")",
     "Order.send(:enum, :placed_at, { a: 0 })", "Order.public_send(name, :placed_at)", "::Order.enum(:placed_at, { a: 0 })", "Order.class_eval { of_a_gem :placed_at }",
     "Order.class_eval(\"of_a_gem :placed_at\")", "Order.itself && Order.of_a_gem(:placed_at)"].each { |code| assert_includes found(go(code)), [ORDER, ["placed_at"]], code }
    assert_equal [[ORDER, ["customer"]]], found(go("Order.belongs_to(:customer, class_name: \"Coupon\")"))
    assert_equal [[%w[Order Shop::Cart], ["placed_at"]]], found(go("ApplicationRecord.of_a_gem(:placed_at)"))
  end

  # Self is the model in its class methods, and in what an object calls its
  # class.
  def test_self_is_the_model_in_its_class_methods
    ["def self.go = of_a_gem(:placed_at)", "class << self\n    def go = of_a_gem(:placed_at)\n  end", "def go = self.class.of_a_gem(:placed_at)",
     "def self.go = [1].each { of_a_gem(:placed_at) }"].each { |code| assert_equal [[ORDER, ["placed_at"]]], found("class Order\n  #{code}\nend"), code }
    assert_empty found("class Order\n  def go = of_a_gem(:placed_at)\nend")
    assert_empty found("class Late\n  def self.go = of_a_gem(:placed_at)\nend")
    assert_equal [[["Shop::Cart"], ["total"]]], found("module Shop\n  class Late\n    def go = Cart.of_a_gem(:total)\n  end\nend")
    # The constant is the class of the name that stands nearest.
    assert_empty found("class Late\n  class Order\n  end\n  def go = Order.enum(:placed_at)\nend")
  end

  # Such a block or module may stand in any model.
  def test_a_concern_counts_for_any_model
    ["module Labelled\n  included do\n    of_a_gem :placed_at\n  end\nend", "module Labelled\n  class_methods do\n    def go = of_a_gem(:placed_at)\n  end\nend",
     "module Labelled\n  module ClassMethods\n    def go = of_a_gem(:placed_at)\n  end\nend", "module Labelled\n  def go = enum(:placed_at, { a: 0 })\nend"].each { assert_equal [[ANY, ["placed_at"]]], found(_1), _1 }
    assert_empty found("module Labelled\n  def go = of_a_gem(:placed_at)\nend")
  end

  def test_a_call_that_reads_writes_or_queries_changes_nothing
    ["Order.where(placed_at: nil)", "Order.create!(placed_at: any)", "Order.order(:placed_at)", "Order.upsert_all([{ placed_at: 1 }])", "Order.send(:pluck, :placed_at)", "Order.reflect_on_association(:customer)",
     "Order.class_eval { where(placed_at: 1) }", "any.of_a_gem(:placed_at)", "Late.enum(:placed_at)", "\"x\".store(:placed_at)", "Order.of_a_gem(:other)", "Order.of_a_gem { :placed_at }",
     # These give the reader another body, which Redefined reads.
     "Order.define_method(:placed_at) { 7 }", "Order.include(any)"].each { assert_empty found(go(_1)), _1 }
  end

  # On an object whose class the text does not show, the macros of Rails
  # alone count.
  def test_a_macro_on_any_object_counts
    ["any.enum(:placed_at, { a: 0 })", "[Order].each { |one| one.serialize(:placed_at) }", "any.send(:composed_of, :placed_at)", "any.then { _1.enum(placed_at: {}) }",
     "any.tap { enum(:placed_at) }"].each { assert_equal [[ANY, ["placed_at"]]], found(go(_1)), _1 }
    # A table's definition names columns of the same words.
    assert_empty found("class Late\n  def change\n    create_table(:orders) { |t| t.belongs_to :customer }\n  end\nend")
  end

  # A name that the text computes may be any, or any of its shape.
  def test_a_name_that_the_text_computes
    ["%i[placed_at].each { |one| Order.enum(one, { a: 0 }) }", "Order.attribute(%w[placed at].join(\"_\"), :integer)", "Order.enum(:\"\#{KEYS.first}\", { a: 0 })", "Order.enum(\"placed\" + name, { a: 0 })",
     "Order.method(:enum).call(name, { a: 0 })"].each { |code| assert_equal [[ORDER, NAMES.to_a]], found(go(code)), code }
    assert_includes found(go("Order.public_send(any, name, :integer)")), [ORDER, NAMES.to_a]
    assert_equal [[ORDER, NAMES.to_a]], found("class Late\n  NAMES = %w[placed_at]\n  def go = Order.enum(*NAMES)\nend")

    assert_equal [[ORDER, ["markdown_body"]]], found(go("%i[body placed_at].each { |one| Order.has_one(:\"markdown_\#{one}\") }"))
    assert_empty found(go("Order.public_send(any)"))
    # `serializer.serialize(order)` spells the word of a macro too, so on
    # any object it is a name that the file spells.
    assert_empty found(go("any.serialize(name)"))
    assert_equal [[ANY, ["placed_at"]]], found(go("%i[placed_at].each { |one| any.serialize(one) }"))
    # The app's own `store` is as likely as the one of Rails.
    own = { "app/models/shelf.rb" => "class Shelf\n  def store(one) = one\nend" }
    text = go("any.store(LIST.first, by: :placed_at)")
    assert_equal [[ANY, ["placed_at"]]], found(text)
    assert_empty found(text, own)
  end

  # A method of the app's own is read where it is written. One that hands
  # the name it is given to a macro is a macro itself.
  def test_a_method_of_the_app_counts_where_it_hands_the_name_on
    own = ->(body) { { "app/models/order.rb" => "class Order\n  #{body}\nend" } }
    text = go("Order.turn!(:placed_at)")
    assert_empty found(text, own.("def self.turn!(name) = where(name => 1)"))
    ["def self.turn!(name) = enum(name, { a: 0 })", "def self.turn!(*names) = enum(*names)", "def self.turn!(name) = define_method(name) { 7 }",
     "def self.turn!(name) = twist!(name)\n  def self.twist!(name) = send(:enum, name)", "define_singleton_method(:turn!) { |name| enum(name) }"].each { assert_equal [[ANY, ["placed_at"]]], found(text, own.(_1)), _1 }
    # What stands above the app's method is not in the texts.
    assert_equal [[ORDER, ["placed_at"]]], found(text, own.("def self.turn!(name) = super"))
    assert_equal [[ANY, ["markdown_body"]]], found(go("Order.has_markdown(:body)"), own.("def self.has_markdown(name) = has_one(:\"markdown_\#{name}\")"))
    # The caller gives the name, so the macro in the method says nothing.
    assert_empty found("class Order\n  def self.turn!(name) = enum(name, { placed_at: 0 })\nend")
    ["def self.turn!(name = :placed_at) = enum(name)", "def self.turn!(name)\n    name = :placed_at\n    enum(name)\n  end", "def self.turn!(name) = has_many(name.to_s.pluralize)",
     "def self.turn!(*names) = enum(names.join)"].each { |body| assert_equal [[ORDER, NAMES.to_a]], found("class Order\n  #{body}\nend"), body }

  end

  # What a class keeps of its columns says how each is read.
  def test_a_change_of_what_the_class_keeps_reaches_every_column
    all = [[ORDER, %w[placed_at total]]]
    ["Order.attribute_types[\"placed_at\"] = any", "Order.attribute_types.merge!(any)", "any.go(Order.columns_hash)", "Order.table_name = \"coupons\"", "Order.ignored_columns += [\"note\"]",
     "Order.public_send(:table_name=, \"coupons\")"].each { assert_equal all, found(go(_1)), _1 }
    ["Order.attribute_types[\"placed_at\"]", "Order.columns_hash.keys", "Order.table_name"].each { assert_empty found(go(_1)), _1 }
  end

  # The name of the model is then the name of another class.
  # A default scope may group the relation or extend it with a module.
  # Redefined takes a def of a name that the text does not give for one of
  # no object. On a model it may be of any column.
  def test_code_on_a_model_that_the_text_does_not_show
    ["Order.define_method(ENV.fetch(\"READER\")) { 7 }", "Order.class_eval(File.read(\"a.txt\"))", "Order.class_eval(\"def \#{KEY} = 7\")", "Order.attr_accessor(*KEYS)"].each do |code|
      assert_includes found(go(code)), [ORDER, NAMES.to_a], code
    end
    assert_equal [[ORDER, ["placed_at"]]], found(go("Order.define_method(:\"placed_\#{KEY}\") { 7 }"))
    assert_equal [[ORDER, NAMES.to_a]], found("class Order\n  def self.go = add(ENV.fetch(\"READER\"))\n  def self.add(name) = define_method(name) { 7 }\nend")
    ["Order.class_eval(\"def total = 7\")", "Order.define_method(:total) { 7 }", "Late.class_eval(File.read(\"a.txt\"))"].each { assert_empty found(go(_1)), _1 }
  end

  def test_another_default_scope
    scope = [Sigfactory::LateChanges::DEFAULT_SCOPE]
    ["Order.default_scope { extending(Local) }", "Order.send(:default_scope) { extending(Local) }", "Order.class_eval { default_scope { group(:id) } }", "Order.default_scopes = []",
     "Order.default_scopes += [any]", "Order.default_scopes << any", "Order.method(:default_scope).call(any)", "Order.class_eval(\"default_scope { group(:id) }\")"].each { |code| assert_equal [[ORDER, scope]], found(go(code)), code }
    assert_includes found(go("Order.public_send(name) { group(:id) }")), [ORDER, scope]
    assert_equal [[ANY, scope]], found(go("any.default_scope { group(:id) }"))
    assert_equal [[ORDER, scope]], found("class Order\n  def self.default_scope = group(:id)\nend")
    assert_empty found(go("Order.default_scopes.any?"))
    assert_empty found("class Late\n  def default_scope = 1\nend")
  end

  # The relation is the same object under any name, so the change counts on
  # every model. The boot does not settle it: the relation outlives the boot.
  def test_a_relation_that_gets_other_columns_in_place
    ["rows.reselect!(:id)", "Order.all._select!(:id)", "rows.select_values = [:id]", "rows.select_values += [:id]", "rows.from!(\"orders\")", "rows.public_send(:reselect!, :id)",
     "%w[reselect! limit!].each { rows.send(_1, 1) }", "rows.method(:reselect!).call(:id)", "rows.merge!(Order.select(:id))", "rows.send(:merge!, Order.where(id: 1).select(:id).order(:id))",
     "(thin = Order.reselect(:id); rows.merge!(thin))", "rows.merge!(few ? Order.all : Order.select(:id))", "rows.merge!(select: [:id])", "rows.merge(limit: 1, \"select\" => [:id])"].each do |code|
      assert_includes found(go(code)), [ANY, %w[placed_at total]], code
    end
    assert_includes found("class Order\n  scope :thin, -> { select(:id) }\n  def self.go(rows) = rows.merge!(thin)\nend"), [ANY, %w[placed_at total]]
    ["rows.where!(id: 1)", "rows.merge!(Order.where(id: 1))", "rows.merge!(any)", "rows.merge!(limit: 1)", "rows.merge!(select: 1, label: 2)", "rows.merge!(**any)", "rows.merge!(Order.all.select { any })",
     "Webhook.from!(any)", "any.start_with?(\"\\xFF\\xD8\")"].each { |code| assert_empty found(go(code)), code }
    own = "class Late\n  def from!(text) = text\n  def go = from!(1)\n  def names = %i[from!]\nend"
    assert_empty found(own)
    assert_includes found("#{own}\nclass Later\n  def go(rows) = rows.from!(\"orders\")\nend"), [ANY, %w[placed_at total]]
  end

  # What a record keeps its values in takes one with no cast and no check.
  def test_a_write_of_what_a_record_keeps_its_values_in
    columns = [ANY, %w[placed_at total]]
    associations = [ANY, %w[customer markdown_body]]
    ["any.instance_variable_set(:@attributes, name)", "any.instance_variable_get(:@attributes)[name]", "any.instance_eval { @attributes = 1 }", "any.instance_eval(\"@attributes = 1\")",
     "any.instance_variable_set(name, 1)", "any.instance_variable_set(\"@\#{name}\", 1)", "any.allocate.init_with(name)"].each { |code| assert_includes found(go(code)), columns, code }
    ["any.instance_variable_get(:@association_cache)[name] = 1", "any.association_instance_set(name, 1)", "any.send(:association_instance_set, :customer, 1)",
     "(kept = any.association(name); kept.target = 1)", "any.association(name).target = 1", "any.association(name).add_to_target(1)", "any.association(name).target << 1"].each { |code| assert_includes found(go(code)), associations, code }
    ["any.association(:customer).target = 1", "any.association(:customer).inversed_from(1)", "any.association(:customer).public_send(:target=, 1)",
     "(any.association(:customer).target, name = 1, 2)"].each { |code| assert_includes found(go(code)).map(&:last).flatten, "customer", code }
    assert_equal [[ORDER, %w[placed_at total]]], found("class Order\n  def go = @attributes = nil\nend")
    # A class that stands alone takes the columns of another table.
    assert_equal [[ORDER, %w[placed_at total]]], found(go("any.becomes(Order)"))
  end

  # A record of the class that the association holds is what it would take.
  def test_a_record_that_puts_itself_into_an_association
    held = lambda do |code, holding = { "customer" => ["Order"] }|
      Sigfactory::LateChanges.new({ "a.rb" => code }, names: NAMES, columns: %w[placed_at total], models: MODELS, holding:).definitions.flat_map(&:names).include?("customer")
    end
    own = ->(code) { "class Order\n  #{code}\nend" }

    ["def go(any) = any.association(:customer).target = self", "def go = super&.tap { it.association(:customer).target ||= self }"].each { |code| refute held.(own.(code)), code }
    ["def self.go(any) = any.association(:customer).target = self", "def go(any) = any.association(:customer).target = any", "def go(any) = any.association(:customer).add_to_target(self)",
     "def go(any) = any.run { any.association(:customer).target = self }", "def go(any) = any.instance_eval { association(:customer).target = self }",
     "def go(any, name) = any.association(name).target = self"].each { |code| assert held.(own.(code)), code }
    assert held.(own.("def go(any) = any.association(:customer).target = self"), { "customer" => ["Shop::Cart"] })
    assert held.("class Order\n  module Late\n    def go(any) = any.association(:customer).target = self\n  end\nend")
  end

  def test_what_leaves_the_values_of_a_record_as_they_are
    ["any.target = 1", "any.association(:customer).target", "any.association(:customer).reload", "instance_variable_set(\"@\#{name}\", any)", "any.instance_variable_set(:@other, 1)",
     "any.instance_variable_set(\"@is_\#{name}\", 1)", "any.becomes(ApplicationRecord)", "@attributes = any"].each { |code| assert_empty found(go(code)), code }
    assert_empty found("FactoryBot.define { factory(:order) { association :customer } }\nclass Late\n  def go(any) = any.target = 1\nend")
  end

  def test_another_class_under_the_name_of_a_model
    ["Object.const_set(:Order, any)", "Object.send(:remove_const, :Order)"].each { assert_equal [[ORDER, nil]], found(go(_1)), _1 }
    assert_equal [[["Shop::Cart"], nil]], found(go("Shop.const_set(\"Cart\", any)"))
    assert_equal [[ORDER, nil]], found("Order = Struct.new(:placed_at)")
    ["Shop.const_set(:Order, any)", "Object.const_set(:Other, any)"].each { assert_empty found(go(_1)), _1 }
  end

  # A query takes and gives the column's type too, so it goes with the
  # reader's.
  def test_a_column_that_later_code_changes_is_untyped_in_the_queries
    keys = %w[placed_at customer].to_h { [Sigfactory::Signatures.changed_key("Order", _1), "app/services/late.rb:1"] }
    lines = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, written: keys).fetch("order.rbs").lines.map(&:strip)
    assert_includes lines.join("\n"), "(:placed_at column) -> ::Array[untyped]"
    # What `select(placed_at: :other)` names is the alias, whatever the column holds.
    assert_empty lines.grep_v(/\Atype sigfactory_selects/).grep(/placed_at: \(?::/)
    assert_includes lines, "def customer: () -> untyped"
    assert_includes lines, "%a{pure} def note: () -> ::String?"
  end
end
