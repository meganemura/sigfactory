# frozen_string_literal: true

require "test_helper"

# The names of instance variables that a method makes from the name of its
# object's class (Sigfactory::ClassNamed), read from the text alone. The
# booted app's part is in test/probes/class-named/.
class ClassNamedTest < Minitest::Test
  CONCERN = <<~'RUBY'
    module MarksCard
      private

      def mark
        instance_variable_set "@#{card_name}", 1
      end

      def card_name = plain_name.underscore

      def plain_name
        self.class.to_s.remove("Card").delete_prefix("Shop")
      end
    end
  RUBY

  def test_a_name_made_from_the_class_through_other_methods_is_followed
    write, second = Sigfactory::ClassNamed.writes(CONCERN)

    assert_nil second
    assert_equal ["MarksCard", "mark", 4, 5], [write.owner, write.method, write.defined, write.line]
    assert_equal({ "card_name" => 8, "plain_name" => 10 }, write.through)
    assert_equal %(mark > card_name > plain_name: "@" + to_s().remove("Card").delete_prefix("Shop").underscore()), write.wording
    assert_equal %w[to_s remove delete_prefix underscore], write.calls
  end

  def test_the_name_of_a_class_gives_one_variable_or_none
    write = Sigfactory::ClassNamed.writes("class Card\n  def mark = instance_variable_set(:\"@\#{self.class.name.delete_suffix(\"Card\").downcase}\", 1)\nend\n").first

    assert_equal "@gift", Sigfactory::ClassNamed.variable(write, "GiftCard")
    assert_nil Sigfactory::ClassNamed.variable(write, "Card"), "Ruby refuses a variable with no name"
    assert_nil Sigfactory::ClassNamed.variable(write, "#<Class:0x000078e1>"), "a class with no name writes nothing"
  end

  # Each of these may make any name, so none is read.
  UNREAD = {
    "a parameter" => "def mark(name) = instance_variable_set(\"@\#{name}\", 1)",
    "the name of another object's class" => "def mark(other) = instance_variable_set(\"@\#{other.class.name}\", 1)",
    "a call that is not listed" => "def mark = instance_variable_set(\"@\#{self.class.name.reverse}\", 1)",
    "an argument that is no literal" => "def mark(cut) = instance_variable_set(\"@\#{self.class.name.remove(cut)}\", 1)",
    "a method that is not in the body" => "def mark = instance_variable_set(\"@\#{own_name}\", 1)",
    "a method with two defs" => "def mark = instance_variable_set(\"@\#{own_name}\", 1)\n  def own_name = self.class.name\n  def own_name = self.class.to_s",
    "a method that calls itself" => "def mark = instance_variable_set(\"@\#{own_name}\", 1)\n  def own_name = own_name.downcase",
    "a block, which may run with another self" => "def mark = tap { instance_variable_set(\"@\#{self.class.name}\", 1) }",
    "another object" => "def mark(other) = other.instance_variable_set(\"@\#{self.class.name}\", 1)",
    "a name with no part of the class" => "def mark = instance_variable_set(\"@note\", 1)"
  }.freeze

  def test_every_other_name_is_left
    UNREAD.each { |what, source| assert_empty Sigfactory::ClassNamed.writes("class Card\n  #{source}\nend\n"), what }
  end

  # Whether a text may make a class with the method that the boot did not hold.
  def test_a_text_that_may_add_a_class_is_named
    adds = ->(text, booted) { Sigfactory::ClassNamed.adds?(text, "MarksCard", Set["GiftCard"], booted:) }

    assert adds.("class LateCard < GiftCard\nend", true)
    assert adds.("Class.new(Cards::GiftCard)", true)
    assert adds.("Class.new(parent)", true)
    assert adds.("GiftCard.dup", true)
    assert adds.("Other.include(MarksCard)", false)
    refute adds.("class GiftCard < Card\n  include MarksCard\nend", true)
    refute adds.("Class.new\nGiftCard.new\nclass OtherCard < Card\nend", false)
  end

  # A copy of the class takes the name of the constant that it is put in.
  def test_a_text_that_may_copy_the_class_or_the_module_is_named
    adds = ->(text, booted: true) { Sigfactory::ClassNamed.adds?(text, "MarksCard", Set["GiftCard"], booted:, aliases: Set["Base"]) }

    ["class GiftCard; def self.twin = clone; end", "def make; from = GiftCard; from.dup; end", "Twin = MarksCard.clone", "all.map(&:dup)", "GiftCard.public_send(:clone)",
     "Base.dup", "parcel.dup", "card.class.clone", "class LateCard < Base\nend", "Class.new(Base)"].each { |text| assert adds.(text), text }
    ["\"a\".dup", "Other.dup", "class LateCard < Other\nend"].each { |text| refute adds.(text), text }
  end

  # A private method that every caller hands a record copies a record.
  def test_a_copy_of_what_a_private_method_takes_is_followed_to_its_callers
    copies = ->(text, others = {}) { Sigfactory::ValueCopies.scan({ "a.rb" => text, **others }, { "parcel" => Set["Boxes", "Crate"] }) { |name| name == "twin_of" } }
    text = "module Boxes\n  def ship = twin_of(parcel)\n\n  private\n\n  def twin_of(one)\n    one.dup.tap { |two| two.send(name) }\n  end\nend\n"

    assert_equal({ "a.rb" => Set[text.index("one.dup")] }, copies.(text))
    { "a call with another value" => "class Late < Box\n  def make = twin_of(Box)\nend\n", "a call with a local" => "def make(parcel) = twin_of(parcel)",
      "a name handed on" => "box.send(:twin_of, Box)", "a computed name with a value" => "box.send(way, Box)", "a splat" => "def make = twin_of(*all)",
      "a method object" => "all.map(&method(:twin_of))", "another def that may call super" => "def twin_of(one) = super(Box)", "a name in a string" => "eval(\"twin_of(Box)\")" }.each do |what, other|
      assert_empty copies.(text, "b.rb" => other), what
    end
    assert_empty copies.(text.sub("one.dup", "one = Box\n    one.dup")), "a write of the parameter"
    assert_empty copies.(text.sub("one.dup.tap { |two|", "all.each { |one| one.dup }.tap { |two|")), "a parameter of a block"
    assert_empty copies.(text.gsub("twin_of", "twin")), "a method the app does not hold as private"
    assert_empty copies.(text.sub("module Boxes", "module Late")), "a class that holds no such association"
    assert_empty copies.("Late = Struct.new(:parcel) do\n#{text.lines[1..].join}"), "a def in the block of a Struct"
    assert_empty copies.("module Boxes\n  Late = Struct.new(:parcel) do\n#{text.lines[1..].join}end\n"), "such a block in the module"
  end

  def test_a_copy_of_the_records_own_association_is_none_of_a_class
    shown = ->(text) { Sigfactory::ValueCopies.scan({ "a.rb" => text }, { "parcel" => Set["Crate"] }) { true }.size }

    assert_equal 1, shown.("class Crate\n  def twin = parcel.dup\nend\n")
    ["class Report\n  def twin = parcel.dup\nend\n", "class Crate\n  def self.twin = parcel.dup\nend\n", "class Crate\n  def twin = all.instance_eval { parcel.dup }\nend\n",
     "class Crate\n  Late = Struct.new(:parcel) { def twin = parcel.dup }\nend\n", "parcel.dup\n"].each { |text| assert_equal 0, shown.(text), text }
  end

  def test_the_constants_that_say_nothing_of_their_class_are_named
    { "Base = GiftCard" => ["Base"], "Shop::Base ||= pick" => ["Base"], "Object.const_set(:Base, GiftCard)" => ["Base"], "Object.const_set(name, GiftCard)" => ["*"],
      "Base, Other = pair" => %w[Base Other], "LIMIT = 3\nNAMES = %w[a].freeze\nPair = Struct.new(:a)" => [] }.each do |text, names|
      assert_equal names.to_set, Sigfactory::ClassNamed.aliases(text), text
    end
  end

  def test_a_rule_of_the_inflections_counts_unless_the_boot_ran_it_with_no_condition
    inflects = ->(text, booted: true) { Sigfactory::ClassNamed.inflects?(text, booted:) }
    rule = "ActiveSupport::Inflector.inflections(:en) do |inflect|\n  inflect.irregular \"leaf\", \"leaves\"\n  inflect.uncountable %w[sheep]\nend\n"

    refute inflects.(rule)
    refute inflects.("def tax = 1")
    assert inflects.(rule, booted: false)
    ["#{rule.chomp} if Rails.env.test?", "if ENV[\"A\"]\n#{rule}end", "def learn\n#{rule}end", rule.sub("\"leaves\"", "ENV[\"A\"]"), rule.sub("\"leaves\"", "\"leaves\" if late?"),
     "ActiveSupport::Inflector::Inflections.instance_or_fallback(:en).plural(/a/, \"b\")", "ActiveSupport::Inflector.send(:inflections)"].each { |text| assert inflects.(text), text }
  end

  def test_a_copy_of_a_module_is_a_mixin_that_no_static_one_names
    assert_equal [["Marks", 1], ["Marks", 2], ["Marks", 3]], Sigfactory::Outline.dynamic_mixins("Twin = Marks.clone\nTwin = Marks.dup\nTwin = Marks.send(:clone)\nrow.dup\n")
  end
end
