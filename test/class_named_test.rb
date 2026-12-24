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
    assert_equal %("@" + to_s().remove("Card").delete_prefix("Shop").underscore()), write.wording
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
end
