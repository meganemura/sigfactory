# frozen_string_literal: true

require "test_helper"

# "Does not have method" says nothing of an object that answers names no
# signature holds. Each refusal that goes has one beside it that stays.
class AnsweredNamesTest < Minitest::Test
  # Each call of app/models/proxied.rb, with whether it stays refused.
  CALLS = {
    "Row.new(order).total" => false,
    "Copy.new(order).label" => false,
    "Forward.new.total" => false,
    "Miss.new.total" => false,
    "Hidden.new.total" => false,
    "Sub.new.total" => false,
    "Mixed.new.total" => false,
    "Side.total" => false,
    "(order.total ? Miss.new : Sub.new).total" => false,
    "Order.select(\"orders.*, 3 AS extra\").first&.extra" => false,
    "Order.joins(:customer).select(\"orders.*, customers.*\").first&.email" => false,
    "OpenStruct.new(id: 1).id" => false,
    "OpenStruct.new({ id: 1 }).id" => false,
    "Miss.total" => true,
    "Side.new.total" => true,
    "Plain.new.total" => true,
    "Row.nwe(order)" => true,
    "(order.total ? Miss.new : Plain.new).total" => true,
    "Order.first&.extraa" => true,
    "Order.first&.totl" => true,
    "Order.new.extra" => true,
    "Order.extra" => true,
    "Order.all.amount" => true,
    "OpenStruct.new(1)" => true,
    "OpenStruct.nwe(id: 1)" => true,
    "Current.totl" => true
  }.freeze

  PROXIED = <<~RUBY
    class Proxied
      class Row < SimpleDelegator; end
      class Copy < DelegateClass(Customer); end
      class Forward
        delegate_missing_to :inner
        def inner = Order.new
      end
      class Miss
        def method_missing(name, *) = name
      end
      class Hidden
        private def method_missing(name, *) = name
      end
      class Sub < Miss; end
      module Answers
        def method_missing(name, *) = name
      end
      class Mixed
        include Answers
      end
      class Side
        def self.method_missing(name, *) = name
      end
      class Plain; end
      class Current < ActiveSupport::CurrentAttributes
        attribute :total
      end
      def run(order)
    #{CALLS.keys.map { "    #{_1}\n" }.join}  end
    end
  RUBY

  def test_a_class_that_answers_any_name_is_refused_none
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/proxied.rb"), PROXIED)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/proxied.rb")

      first = PROXIED.lines.index { _1.include?("def run") } + 2
      refused = out.lines.filter_map { Integer($1) if _1 =~ /\Aapp\/models\/proxied\.rb:(\d+):/ }.uniq
      found = CALLS.keys.each_with_index.to_h { |call, index| [call, refused.include?(first + index)] }
      assert_equal CALLS, found, out + err
    end
  end

  def answered?(message, texts = {}, facts = Shop.facts, id: "Ruby::NoMethod", at: [1, 0])
    diagnostic = Sigfactory::Diagnostic.new(path: "app/models/order.rb", line: at[0], column: at[1], severity: "error", id: id, message: message,
                                            model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    Sigfactory::AnsweredNames.new(-> { facts }, -> { texts }).answered?(diagnostic)
  end

  # Whether a record is refused a name that the text may give it.
  def given?(name, text) = answered?("Type `::Order` does not have method `#{name}`", { "app/models/report.rb" => text })

  def test_a_query_of_the_app_gives_a_record_the_names_it_spells
    ["Order.select(\"orders.*, count(*) AS extra\")", "Order.select(\"id\", \"count(*) extra\")", "SQL = \"SELECT 1 AS extra\"", "Order.find_by_sql(\"SELECT * FROM (\#{inner}) x WHERE extra\")",
     "Order.select(Order.arel_table[:id].count.as(\"extra\"))", "Order.select(Order.arel_table[:id].count.as(:extra))", "Order.from(<<~SQL)\n  (SELECT id, 1 AS extra FROM orders) orders\nSQL\n",
     "Order.select(id: :extra)", "Order.select({ id: :extra })"].each do |text|
      assert given?("extra", text), text
      refute given?("extraa", text), text
    end
    assert given?("extra=", "Order.select(\"1 AS extra\")")
    assert given?("email", "Order.joins(:customer).select(\"orders.*\", \"customers.*\")")
    refute given?("email", "Order.joins(:customer).select(\"orders.*\")")
    ["puts \"count as extra\"", "Order.select(:extra)", "Order.where(\"extra = 1\")", "Order.order(\"extra\")", "# select extra\nOrder.first"].each { |text| refute given?("extra", text), text }
  end

  def test_only_a_record_has_the_names_a_query_gives
    texts = { "app/models/report.rb" => "Order.select(\"1 AS extra\")" }
    ["singleton(::Order)", "::Order::ActiveRecord_Relation", "(::Order & ::Order::_Unsaved)", "::Integer", "(::Order | nil)"].each do |type|
      refute answered?("Type `#{type}` does not have method `extra`", texts), type
    end
    assert answered?("Type `(::Order | ::Customer)` does not have method `extra`", texts)
  end

  # The names that Rails and RSpec answer in a method_missing are known.
  def test_a_library_s_method_missing_counts_where_its_names_are_not_known
    missing = Sigfactory::Facts::Method.new(name: "method_missing", singleton: false, visibility: "public", parameters: [])
    base = Shop.facts.namespaces.find { _1.name == "PriceCalculator" } || Shop.facts.namespaces.find { _1.kind == "class" }
    rows = { "hashie" => "Hashie::Mash", "rspec-expectations" => "RSpec::Matchers", "activesupport" => "ActiveSupport::Duration" }
    outside = rows.map { |library, name| Sigfactory::Facts::Outside.new(library: library, namespace: base.with(name: name, superclass: nil, includes: [], defined_methods: [missing])) }
    facts = Shop.facts.with(outside: outside)
    assert answered?("Type `::Hashie::Mash[::String]` does not have method `total`", {}, facts)
    refute answered?("Type `::RSpec::Matchers` does not have method `total`", {}, facts)
    refute answered?("Type `::ActiveSupport::Duration` does not have method `total`", {}, facts)
  end

  def test_the_parts_of_a_type
    assert_equal ["::A[(::B | ::C)]", "nil"], Sigfactory::AnsweredNames.split("(::A[(::B | ::C)] | nil)", " | ")
    assert_equal ["(::A & ::B)", "::C"], Sigfactory::AnsweredNames.split("((::A & ::B) | ::C)", " | ")
    assert_equal ["::A", "::B"], Sigfactory::AnsweredNames.split("(::A & ::B)", " & ")
    assert_equal ["::A"], Sigfactory::AnsweredNames.split("::A", " | ")
  end
end
