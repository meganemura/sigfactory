# frozen_string_literal: true

require "test_helper"

# Presented keeps a refusal of Grape's present only where the text of the
# call settles the entity, and says it in the entity's words.
class PresentedTest < Minitest::Test
  REFUSED = Sigfactory::Diagnostic.new(
    path: "app/api/x.rb", line: 1, column: 0, severity: "error", id: "Ruby::UnresolvedOverloading",
    message: "Cannot find compatible overloading of method `present` of type `::Grape::Endpoint`", model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil
  )

  def read(name, type = nil, using: nil) = Sigfactory::Facts::EntityRead.new(name: name, using: using, type: type, record: false)

  # The message that is left of a refusal at the first present of the text,
  # nil where it is dropped. The checker counts its column in characters.
  def said(text, object: "::Order", receiver: "::Grape::Endpoint", reads: [read("sum"), read("nmae")], id: REFUSED.id, others: {}, answering: [], queried: [])
    facts = Shop.facts.with(endpoints: Sigfactory::Facts::Endpoints.new(helpers: [], places: [], files: [], scopes: [], inputs: [], entities: [], answering: answering))
    argument = Sigfactory::Argument.new(keyword: nil, symbol: nil, type: object, at: [1, 8], value_at: [1, 8], inside: [])
    call = Sigfactory::Call.new(method: "present", receiver: receiver, arguments: [argument])
    Sigfactory::Presented.of([[REFUSED.with(id: id, column: text.index(/(?:self\.)?present/) || 0), call]], text, { "Entities::OrderEntity" => reads, **others }, facts, -> { Sigfactory::QueryNames.of(queried, facts) }).dig(0, 0)&.message
  end

  def test_a_call_that_names_the_entity_is_said_in_its_words
    expected = "`Entities::OrderEntity` exposes `sum`, `nmae`, but `Order` has no such method"
    assert_equal expected, said("present order, with: Entities::OrderEntity")
    assert_equal expected, said("present order, with: ::Entities::OrderEntity, user: 1")
    assert_equal expected, said("present orders, with: Entities::OrderEntity", object: "::Array[::Order]")
    assert_equal expected, said("present order, with: Entities::OrderEntity", object: "(::Order | nil)")
    assert_equal expected, said("present order, with: Entities::OrderEntity", receiver: "::Sigfactory::Endpoints::Route1")
  end

  # A letter of three bytes in front of the call is one column.
  def test_a_call_behind_text_that_is_not_ascii
    expected = "`Entities::OrderEntity` exposes `sum`, `nmae`, but `Order` has no such method"
    assert_equal expected, said("\"注文\"; present order, with: Entities::OrderEntity")
    assert_equal expected, said("\"注文\"; present order, with: Entities::OrderEntity; present order, with: Other")
    assert_nil said("\"#{"注" * 20}\"; present order, with: Other; present order, with: Entities::OrderEntity")
  end

  def test_a_name_the_record_answers_is_not_named
    assert_equal "`Entities::OrderEntity` exposes `nmae`, but `Order` has no such method", said("present order, with: Entities::OrderEntity", reads: [read("customer"), read("id"), read("nmae")])
  end

  def test_a_call_that_does_not_settle_the_entity_or_its_arguments_is_dropped
    ["present order, with: entity", "present order, with: (a ? OrderEntity : Other)", "present order, with: Other", "present(*args, with: Entities::OrderEntity)",
     "present order, with: Entities::OrderEntity, **options", "present order", "present order, user: 1"].each { |text| assert_nil said(text), text }
  end

  def test_a_diagnostic_that_is_not_about_grapes_present_stays_as_it_is
    text = "present order, with: entity"
    assert_equal REFUSED.message, said(text, receiver: "::Slides")
    assert_equal REFUSED.message, said(text, id: "Ruby::NoMethod")
    assert_equal REFUSED.message, said("other(order)")
  end

  def test_a_documented_type_that_the_column_does_not_give
    assert_match(/\A`Entities::OrderEntity` documents `id` as `String`, but `Order#id` gives `/, said("present order, with: Entities::OrderEntity", reads: [read("id", "String")]))
  end

  def test_an_object_that_is_no_model
    assert_equal "`Entities::OrderEntity` cannot present `Parcel`: it reads `sum`, `nmae`, and one of them is missing or gives another type", said("present parcel, with: Entities::OrderEntity", object: "::Parcel")
  end

  # The checker took an overload for an untyped argument, as Order.find does.
  def test_an_object_whose_type_is_not_settled
    assert_equal "`Entities::OrderEntity` cannot present this object: it reads `sum`, `nmae`, and one of them is missing or gives another type", said("present order, with: Entities::OrderEntity", object: "untyped")
  end

  # A query gives a record columns that its table does not have, so a name
  # that some query of the app spells is no finding on a record.
  def test_a_name_that_a_query_gives_is_not_missing
    text = "present order, with: Entities::OrderEntity"
    ["Order.select(\"orders.*, 1 AS nmae, 2 AS sum\")", "Order.joins(:lines).select(:nmae, lines: [:sum])", "sql = <<~SQL\n  SELECT nmae, sum FROM orders\nSQL\nfind_by_sql(sql)"].each do |query|
      assert_nil said(text, queried: [query]), query
      assert_nil said(text, object: "untyped", queried: [query]), query
    end
    assert_equal "`Entities::OrderEntity` exposes `nmae`, but `Order` has no such method", said(text, queried: ["Order.select(\"SUM(price) AS sum\")"])
    assert_includes said(text, queried: ["log(\"the nmae of the sum\")\nitems.select { :nmae }"]), "`sum`, `nmae`"
    assert_includes said(text, object: "::Parcel", queried: ["Order.select(:sum, :nmae)"]), "cannot present `Parcel`"
  end

  def test_an_object_that_answers_any_name_is_dropped
    text = "present order, with: Entities::OrderEntity"
    assert_nil said(text, answering: ["Order"])
    assert_nil said(text, object: "::Array[::Wrapped]", answering: ["Wrapped"])
    refute_nil said(text, answering: ["Wrapped"])
  end

  # A star gives the columns of its table, and a name made of an expression
  # may be any.
  def test_a_query_that_does_not_spell_the_name
    text = "present order, with: Entities::OrderEntity"
    ["Order.joins(:customer).select(\"orders.*, customers.*\")", "Order.find_by_sql(\"SELECT c.* FROM customers c\")", "Order.find_by_sql(\"select * from orders, customers\")"].each do |query|
      assert_nil said(text, reads: [read("email")], queried: [query]), query
      assert_includes said(text, reads: [read("emial")], queried: [query]), "`emial`", query
    end
    assert_nil said(text, reads: [read("paid_count")], queried: ['Order.select("3 AS #{s}_count")'])
    assert_includes said(text, reads: [read("paid_cuont")], queried: ['Order.select("3 AS #{s}_count")']), "`paid_cuont`"
    [ 'Order.select("3 AS #{name}")', 'Order.select("other_things.*")', 'Order.select("c.*").joins("JOIN customers c")'].each { |query| assert_nil said(text, queried: [query]), query }
    ['Order.select("COUNT(*) AS c, #{table}.id")', 'log("saved as #{name}")'].each { |query| refute_nil said(text, queried: [query]), query }
  end

  # A select whose text does not show every name it gives leaves each name
  # possible, whatever it writes the name with.
  def test_a_name_of_a_query_that_the_text_does_not_show
    text = "present order, with: Entities::OrderEntity"
    ['Order.select("orders.*, 3 #{name}")', 'Order.select("3 `#{name}`, id")', 'Order.select("#{columns}, id")', 'Order.select(:id, name)', "Order.select(*names)",
     "def self.with(names) = select(names)", "names = [:id]\nnames << name\nOrder.select(names)", "names = [:id]\nids.each { |id| names = id }\nOrder.select(names)", "ids.each { |names| Order.select(names) }", "names = [:id]\nnames += others\nOrder.select(names)", "names = \"3 bonus\"\nnames << \"_count\"\nOrder.select(names)",
     'Order.select("orders.*, 3 #{name} /* count */")', 'Order.select("3 #{name} -- AS total")', "Order.select(\"3 '\#{name}'\")", 'Order.select("3 #{name} \n")', 'Order.select("(3) #{name}")',
     %q{Order.select("'(' AS a, 3 #{name}, ')' AS b")}, 'Order.find_by_sql("SELECT EXTRACT(YEAR FROM at) AS y, 3 #{name} FROM orders")', %q{Order.find_by_sql('SELECT 1 AS "from", 3 ' "#{name} FROM orders")},
     'Order.find_by_sql("SELECT * FROM (#{sql}) orders")',
     'Order.select("1 bonus" + suffix)', "Order.select(names.map { |name| next name if name; :id })", 'Order.find_by_sql("SELECT 3 #{name} FROM orders")',
     'Order.from("(SELECT COALESCE(a, 1) #{name} FROM orders) orders")', "Order.find_by_sql(sql)", "Order.select(price.as(name))", "Order.select(COLUMNS)", 'Order.select(:"#{name}")'].each do |query|
      assert_nil said(text, queried: [query]), query
    end
    ['Order.select("orders.id, CASE WHEN a = #{id} THEN 1 ELSE 0 END AS total")', 'Order.select("COALESCE(#{a}, 1) AS total, #{b} AS other, #{table}.id")', "names = [:id]\nOrder.select(*names)", "names = []\nnames << \"1 AS total\"\nOrder.select(*names)",
     "Order.where(\"a = 1 OR EXISTS (SELECT 1 FROM orders o WHERE \#{one} \" \\\n  \"AND b = 2)\")", "Order.select(\"(a + \#{one} \" \\\n  \"+ 1) AS total\")",
     %q{Order.select("CONCAT('(', #{a}, ',') AS total, (SELECT id FROM orders WHERE id IN (#{ids})) AS other")}, 'Order.find_by_sql("SELECT * FROM orders WHERE id = #{id}")',
     'Order.select(*ids.map { |id| "MAX(#{id}) AS total_#{id}" })', "COLUMNS = %i[id total].freeze\nOrder.select(COLUMNS)", 'Order.select(Arel.sql("#{a} AS total"))',
     'Order.find_by_sql(["SELECT id FROM orders WHERE id = ? AND a = #{a}", id])', "sql = <<~SQL\n  SELECT id FROM orders WHERE id = \#{id}\nSQL\nOrder.find_by_sql(sql)", "table = Order.arel_table\nOrder.select(table[:id])",
     "def a(names) = names\ndef b\n  names = [:id]\n  Order.select(names)\nend",
     "names = ids.map do |id|\n  row = []\n  row << :id\n  row\nend.flatten\nrow = other\nOrder.select(names)"].each do |query|
      refute_nil said(text, queried: [query]), query
    end
    assert_nil said(text, reads: [read("total_1")], queried: ['Order.select(*ids.map { |id| "MAX(#{id}) AS total_#{id}" })'])
  end

  # The objects of a list count each, and nothing says what a method gives
  # an entity under using.
  def test_an_object_inside_another
    text = "present order, with: Entities::OrderEntity"
    assert_nil said(text, object: "::Array[(::Wrapped | nil)]", answering: ["Wrapped"])
    assert_nil said(text, object: "::Array[(::Order | nil)]", queried: ["Order.select(:sum, :nmae)"])
    assert_equal "`Entities::OrderEntity` exposes `sum`, `nmae`, but `Order` has no such method", said(text, object: "::Array[(::Order | nil)]")
    others = { "Entities::CustomerEntity" => [read("nmae")] }
    assert_nil said(text, reads: [read("total", using: "Entities::CustomerEntity")], others: others)
    assert_nil said(text, object: "::Parcel", reads: [read("owner", using: "Entities::CustomerEntity")], others: others)
  end

  # The overloads type the block of a map, so its value is refused there.
  def test_the_value_of_a_block_in_an_argument
    text = "present orders.map { |o| Wrapped.new(o) }, with: Entities::OrderEntity\nother"
    refused = ->(type, column: 19, source: text, answering: []) do
      message = "Cannot allow block body have type `#{type}` because declared as type `(::Sigfactory::Entities::_Entities__OrderEntity | nil)`"
      facts = Shop.facts.with(endpoints: Sigfactory::Facts::Endpoints.new(helpers: [], places: [], files: [], scopes: [], inputs: [], entities: [], answering: answering))
      Sigfactory::Presented.of([[REFUSED.with(id: "Ruby::BlockBodyTypeMismatch", message: message, column: column), nil]], source, { "Entities::OrderEntity" => [read("nmae")] }, facts, -> { Set[] }).dig(0, 0)&.message
    end
    assert_nil refused.call("::Wrapped", answering: ["Wrapped"])
    assert_equal "`Entities::OrderEntity` exposes `nmae`, but `Order` has no such method", refused.call("::Order")
    assert_nil refused.call("::Order", source: text.sub("Entities::OrderEntity", "entity"))
  end

  def test_present_called_on_self
    assert_equal "`Entities::OrderEntity` exposes `sum`, `nmae`, but `Order` has no such method", said("self.present order, with: Entities::OrderEntity")
    assert_nil said("self.present order, with: Entities::OrderEntity, **options")
    assert_nil said("self.present order, with: Entities::OrderEntity, **options", receiver: "self")
    assert_nil said("endpoint.present order, with: Entities::OrderEntity")
  end

  # Ruby takes the nearest constant of the name, and Order here is a model.
  def test_a_nearer_constant_that_is_no_entity
    assert_nil said("present order, with: Order", others: { "Outer::Order" => [read("nmae")] })
    assert_equal({ [2, 2] => ["Order::Printable", "Printable"] }, Sigfactory::Presented.calls("class Order\n  present order, with: Printable\nend\n").transform_values(&:names))
    # The checker counts characters, and Prism bytes.
    assert_equal [[2, 7]], Sigfactory::Presented.calls("class Order\n  \"\u3042\"; present order, with: Printable\nend\n").keys
    entities = { "Printable" => [read("nmae")] }
    argument = Sigfactory::Argument.new(keyword: nil, symbol: nil, type: "::Order", at: [2, 10], value_at: [2, 10], inside: [])
    call = Sigfactory::Call.new(method: "present", receiver: "::Grape::Endpoint", arguments: [argument])
    refused = REFUSED.with(line: 2, column: 2)
    found = ->(owner) { Sigfactory::Presented.of([[refused, call]], "class #{owner}\n  present order, with: Printable\nend\n", entities, Shop.facts, -> { Set[] }) }
    assert_empty found.call("Order")
    assert_equal 1, found.call("Api").size
  end

  def test_a_name_missing_under_using
    reads = [read("customer", using: "Entities::CustomerEntity")]
    assert_equal "`Entities::OrderEntity` presents `customer` with `Entities::CustomerEntity`, which exposes `nmae`, but `Customer` has no such method",
      said("present order, with: Entities::OrderEntity", reads: reads, others: { "Entities::CustomerEntity" => [read("nmae")] })
  end

  def test_the_entity_is_looked_up_through_the_nesting
    text = "module Entities\n  class Api\n    present order, with: OrderEntity\n  end\nend\n"
    assert_equal({ [3, 4] => ["Entities::Api::OrderEntity", "Entities::OrderEntity", "OrderEntity"] }, Sigfactory::Presented.calls(text).transform_values(&:names))
  end
end
