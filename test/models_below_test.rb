# frozen_string_literal: true

require "test_helper"

# What a model below another answers in place of Rails's own methods, from the
# facts alone. test/probes/record-readers holds the same with Rails running.
class ModelsBelowTest < Minitest::Test
  PATTERNS = Sigfactory::Signatures::MADE_NAMES

  def facts = Shop.facts

  def order = facts.model("Order")

  def namespace(name, superclass: nil, kind: "class", methods: [], **rest)
    like = facts.namespaces.first
    like.with(name:, kind:, superclass:, includes: [], extends: [], prepends: [], generated_methods: [],
              defined_methods: methods.map { |each| Sigfactory::Facts::Method.new(name: each.delete_prefix("self."), singleton: each.start_with?("self."), visibility: "public", parameters: [], attribute_writer: false) }, **rest)
  end

  def test_same_named_methods_can_meet_on_a_shared_host_or_a_subclass
    spaces = %w[First Second].map { namespace(_1, kind: "module", methods: %w[total]) }
    spaces << namespace("Together", includes: %w[First Second])
    spaces << namespace("Apart", methods: %w[total])
    spaces << namespace("Parent", methods: %w[total])
    spaces << namespace("Child", superclass: "Parent", methods: %w[total])
    writer = Sigfactory::Signatures::Writer.new(facts.with(namespaces: spaces), Shop.declarations, [], [], files: false)
    spaces.each { |space| space.defined_methods.each { writer.from_body(space.name, _1) } }
    assert_equal({ "::First" => ["::Second"], "::Second" => ["::First"], "::Parent" => ["::Child"],
                   "::Child" => [], "::Apart" => [] }, writer.own_methods.to_h { [_1.owner, _1.ahead] })
  end

  # The names that Kid, below Order, answers on the one side or the other.
  def names(kid: order, singleton: false, spaces: [], **rest)
    models = [order, kid&.with(name: "Kid", superclass: "Order")].compact
    held = [namespace("Order", superclass: "ApplicationRecord", includes: %w[Printable]), namespace("Kid", superclass: "Order", **rest), *spaces]
    answers = Sigfactory::ModelsBelow.new(models, held, PATTERNS).answers
    (answers.keys - [["Order", false], ["Order", true]]).each { flunk _1.inspect }
    answers.fetch(["Order", singleton], {}).tap { |found| found.each_value { assert_equal "Kid", _1 } }.keys
  end

  def test_a_model_below_that_changes_nothing_answers_nothing
    assert_empty names
    assert_empty names(kid: nil)
    assert_empty names(includes: %w[Printable])
  end

  def test_its_own_methods_and_those_of_its_own_modules_are_named
    assert_equal %w[total], names(methods: %w[total self.recent])
    assert_equal %w[recent], names(methods: %w[total self.recent], singleton: true)
    spaces = [namespace("Loud", kind: "module", methods: %w[note], includes: %w[Deep]), namespace("Deep", kind: "module", methods: %w[total self.go])]
    assert_equal %w[note total], names(includes: %w[Loud], spaces:)
    assert_equal %w[note total], names(prepends: %w[Loud], spaces:)
    assert_equal %w[note total], names(extends: %w[Loud], singleton: true, spaces:)
  end

  def test_a_module_that_no_fact_lists_may_answer_any_name
    assert_equal [nil], names(includes: %w[Gem::Loud])
  end

  def test_an_attribute_that_reads_another_type_or_nil_is_named_with_all_that_rails_makes_of_it
    total = order.attributes.find { _1.name == "total" }
    swap = ->(row) { order.with(attributes: order.attributes.map { _1.name == "total" ? row : _1 }) }
    made = PATTERNS.fetch(:attribute).map { format(_1, "total") }
    assert_equal made, names(kid: swap.(total.with(reads: "::String")))
    assert_equal made, names(kid: swap.(total.with(reads: nil, writes: nil, untyped: "why")))
    assert_equal made, names(kid: swap.(total.with(null: true)))
    assert_equal made, names(kid: order.with(attributes: order.attributes - [total]))
    note = order.attributes.find { _1.name == "note" }
    assert note.null
    assert_empty names(kid: order.with(attributes: order.attributes.map { _1 == note ? note.with(null: false) : _1 }))
  end

  def test_an_alias_of_another_attribute_is_named
    assert_equal %w[remark remark= remark?], names(kid: order.with(aliases: order.aliases.merge("remark" => "total")))
    assert_equal %w[cost cost= cost?], names(kid: order.with(aliases: order.aliases.merge("cost" => "total")))
  end

  def test_an_association_of_another_model_is_named_and_one_with_another_key_is_not
    change = ->(name, **to) { order.with(associations: order.associations.map { _1.name == name ? _1.with(**to) : _1 }) }
    assert_empty names(kid: change.("customer", foreign_key: "buyer_id"))
    found = names(kid: change.("customer", model: "Coupon"))
    assert_equal %w[customer customer= build_customer create_customer create_customer! reload_customer reset_customer], found.compact.first(7)
    assert_equal %w[line_item_ids line_item_ids=], names(kid: change.("line_items", model: "Coupon")).last(2)
  end
end
