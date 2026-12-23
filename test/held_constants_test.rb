# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/redefined"

# Which names of the texts may stand for a class of another name, and what
# the readers of definitions make of a body that opens one.
class HeldConstantsTest < Minitest::Test
  def held(*texts) = Sigfactory::HeldConstants.new(texts.map { Prism.parse(_1).value })

  ALIASES = ["Top = Kit::Base", "Top ||= Kit::Base", "Top, REST = Kit::Base, 1", "Top = [Kit::Base].first", "Top = pick", "Top = open? ? Kit::Base : Kit::Low", "Top = Object.const_get(:Kit)", "Object.const_set(:Top, Kit::Base)",
             "Object.send(:const_set, \"Top\", kind)", "eval(\"Top = Kit::Base\")", "::Top = Kit::Base", "begin; rescue => Top; end", "Object.const_set(name, Kit::Base)", "Kit.method(:const_set).call(name, Kit)"].freeze #: Array[String]

  def test_a_constant_that_holds_a_class_of_another_name
    ALIASES.each do |text|
      assert held(text).opened?("Top", []), text
      assert held(text).opened?("::Top", ["Out"]), text
      assert held(text).opened?("Top::Low", ["Out"]), text
      assert held(text).held?("Top"), text
      assert held(text).held?("Top::Low"), text
    end
  end

  def test_a_constant_that_is_the_name_of_its_class
    ["Top = Class.new(Kit::Base)", "Top = Struct.new(:size) do\nend", "Top = Data.define(:size)", "Top = Module.new", "Top = %w[a b].freeze", "Top = 5", "Top = { a: 1 }.freeze", "Top::LIMIT = 1", "class Top\nend"].each do |text|
      refute held(text).opened?("Top", []), text
      refute held(text).held?("Top"), text
    end
  end

  # A header finds its last name in the module around it alone.
  def test_a_header_in_another_module
    names = held("module Out\n  Top = Kit::Base\nend\n")
    assert names.opened?("Top", ["Out"])
    assert names.opened?("Out::Top", [])
    refute names.opened?("Top", [])
    refute names.opened?("Top", ["Other"])
    refute names.opened?("::Top", ["Out"])
    refute names.opened?("Low", ["Out"])
  end

  BASE = "class Kit::Base\n  def request = 1\nend\n"

  def replaced(text) = Sigfactory::Redefined.places({ "kit.rb" => BASE, "top.rb" => text }).keys.map(&:first)

  def test_a_body_that_opens_another_class
    ["Top = Kit::Base\nclass Top\n  def request = 2\nend\n", "module Out\n  Top = Kit::Base\nend\nclass Out::Top\n  def request = 2\nend\n", "KI = Kit\nclass KI::Base\n  def request = 2\nend\n",
     "KI = Kit\nmodule KI\n  class Base\n    def request = 2\n  end\nend\n", "KI = Kit\nmodule KI\n  class Base\n    attr_reader :request\n  end\nend\n", "KI = Kit\nmodule KI\n  Base.class_eval { def request = 2 }\nend\n",
     "Object.const_set(:Top, Kit::Base)\nclass Top\n  define_method(:request) { 2 }\nend\n", "KI = Kit\nKI::Base.class_eval { def request = 2 }\n"].each do |text|
      assert_includes replaced(text), "kit.rb", text
    end
    ["Top = Class.new(Kit::Low)\nclass Top\n  def request = 2\nend\n", "module Out\n  Top = Kit::Base\nend\nclass Top\n  def request = 2\nend\n", "Top = Kit::Base\nclass ::Low\n  def request = 2\nend\n"].each do |text|
      refute_includes replaced(text), "kit.rb", text
    end
  end

  NAMES = "NAMES = [%w[pri vate].join].freeze\n"
  BODY = "\n  attr_accessor(*NAMES)\nend\n"

  # An instance method called private answers a class body only where the
  # class's objects are modules.
  def test_who_answers_private
    directive = ->(text) { Sigfactory::ClosedWorld.directive({ "a.rb" => NAMES + text }) }
    ["class Kit#{BODY}", "class Kit < Object#{BODY}", "class Low < StandardError\nend\nclass Kit < Low#{BODY}", "Low = Struct.new(:size)\nclass Low#{BODY}"].each { assert_nil directive.(_1), _1 }
    ["Top = Object\nclass Top#{BODY}", "Kind = Module\nclass Kit < Kind#{BODY}", "Kit = Class.new(Module)\nclass Kit#{BODY}", "class Kit < Gem::Kind#{BODY}", "class Mid < Module\nend\nTop = Mid\nclass Kit < Top#{BODY}"].each { refute_nil directive.(_1), _1 }
    known = Sigfactory::GivenNames::Known.new(sent: {}, libraries: Set.new, plain: Set["Gem::Kind"])
    Sigfactory::GivenNames.knowing(known) { assert_nil directive.("class Kit < Gem::Kind#{BODY}") }
  end
end
