# frozen_string_literal: true

require "test_helper"

# "Does not have method" says nothing of an object that answers names no
# signature holds. Each refusal that goes has one beside it that stays.
class AnsweredNamesTest < Minitest::Test
  # Each call of app/models/proxied.rb, with whether it stays refused.
  CALLS = {
    "Row.new(order).total" => true,
    "Copy.new(order).total" => true,
    "Forward.new.total" => true,
    "Miss.new.total" => false,
    "Miss.new.total(3)" => false,
    "Hidden.new.total" => false,
    "Sub.new.total" => false,
    "Mixed.new.total" => false,
    "Side.total" => false,
    "(order.total ? Miss.new : Sub.new).total" => false,
    "OpenStruct.new(id: 1).id" => false,
    "OpenStruct.new({ id: 1 }).id" => false,
    "OpenStruct.new(id: 1).paid = true" => false,
    "OpenStruct.new(id: 1).total(3)" => true,
    "Miss.total" => true,
    "Side.new.total" => true,
    "Plain.new.total" => true,
    "Bag.new.total" => true,
    "Bag.new.total(3)" => true,
    "Row.nwe(order)" => true,
    "(order.total ? Miss.new : Plain.new).total" => true,
    "Order.first&.extra" => true,
    "Customer.first&.extra" => true,
    "Row.new(order).totl" => true,
    "Forward.new.totl" => true,
    "plain = Order.where(id: 1).first!; plain.extra" => true,
    "Order.order(:id).each { |one| one.extra }" => true,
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
      class Bag < Miss
        delegate_missing_to :inner
        def inner = Order.new
      end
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

  # What a method_missing does with a name decides: a look-up takes any, and
  # any other call may refuse one, also one that another class has.
  def test_a_method_missing_that_may_refuse_a_name_passes_none
    missing = Sigfactory::Facts::Method.new(name: "method_missing", singleton: false, visibility: "public", parameters: [])
    bag = Shop.facts.namespaces.find { _1.kind == "class" }.with(name: "Bag", superclass: nil, includes: [], defined_methods: [missing])
    facts = Shop.facts.with(namespaces: [*Shop.facts.namespaces, bag])
    passes = lambda do |body, facts|
      answered?("Type `::Bag` does not have method `total`", { "app/models/bag.rb" => "class Bag\n  #{body}\nend" }, facts)
    end
    ["def method_missing(name, *) = name", "def method_missing(name, *) = @data[name]", "def method_missing(name, *args, **options, &block)\n    @data[name.to_s]\n  end",
     "def method_missing(name, *) = data.dig(\"all\", name.to_sym)", "def method_missing(name, *) = DATA.key?(name) ? DATA[name] : nil"].each do |body|
      assert passes.(body, facts), body
    end
    refuses = ["def method_missing(name, *) = @data.key?(name) ? @data[name] : super", "def method_missing(name, *) = name == :allowed ? 1 : super", "def method_missing(name, *) = super(name)",
               "def method_missing(name, *) = raise(NoMethodError, name)", "def method_missing(name, *) = @inner.public_send(name)", "def method_missing(name, *) = refuse(name)",
               "def method_missing(name, *) = self[name]", "def method_missing(name, *) = @data.fetch(name)", "def method_missing(name, *) = @data.fetch(name) { super }",
               "def method_missing(name) = @data[name]", "def method_missing(name, key) = @data[name]", "def method_missing(name, *, key:) = @data[name]",
               "def method_missing(name, *, limit: nil) = @data[name]", "def method_missing(name, *, limit: nil, **) = @data[name]", "def method_missing(name, *, **nil) = @data[name]",
               "def method_missing(name, first = refuse, *) = @data[name]",
               "define_method(:method_missing) { |name, *| @data[name] }", "class_eval \"def method_missing(name) = 1\"", "alias method_missing refuse",
               "def method_missing(name, *) = @data[name]\n  def self.method_missing(name, *) = super"]
    refuses.each { |body| refute passes.(body, facts), body }
    under = Shop.facts.with(namespaces: [*Shop.facts.namespaces, bag.with(superclass: "OpenStruct")])
    refute passes.(refuses.first, under), "a method_missing of its own stands before the one of OpenStruct"
  end

  # A library's method_missing answers a few names and refuses the rest; the
  # app's own, also one that it gives a library's class, counts.
  def test_only_a_method_missing_of_the_app_counts
    missing = Sigfactory::Facts::Method.new(name: "method_missing", singleton: false, visibility: "public", parameters: [])
    base = Shop.facts.namespaces.find { _1.kind == "class" }.with(name: "Papers::Sheet", superclass: nil, includes: [], defined_methods: [missing])
    sheet = Sigfactory::Facts::Outside.new(library: "papers", namespace: base)
    text = "Type `::Papers::Sheet[::String]` does not have method `total`"
    refute answered?(text, {}, Shop.facts.with(outside: [sheet]))
    assert answered?(text, {}, Shop.facts.with(outside: [sheet.with(app_methods: [missing])]))
  end

  # Which object a delegator holds is not followed, so its refusals stay.
  def test_a_holder_of_another_object_passes_none
    row = Shop.facts.namespaces.find { _1.kind == "class" }.with(name: "Row", superclass: "SimpleDelegator", includes: [], defined_methods: [])
    facts = Shop.facts.with(namespaces: [*Shop.facts.namespaces, row])
    %w[total total= customer upcase totl].each { refute answered?("Type `::Row` does not have method `#{_1}`", {}, facts), _1 }
  end

  def test_the_parts_of_a_type
    assert_equal ["::A[(::B | ::C)]", "nil"], Sigfactory::AnsweredNames.split("(::A[(::B | ::C)] | nil)", " | ")
    assert_equal ["(::A & ::B)", "::C"], Sigfactory::AnsweredNames.split("((::A & ::B) | ::C)", " | ")
    assert_equal ["::A", "::B"], Sigfactory::AnsweredNames.split("(::A & ::B)", " & ")
    assert_equal ["::A"], Sigfactory::AnsweredNames.split("::A", " | ")
  end
end
