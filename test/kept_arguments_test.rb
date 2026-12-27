# frozen_string_literal: true

require "test_helper"
require "sigfactory/kept_arguments"
require "sigfactory/results"

# Which attribute writers give back the argument they are handed. Names are
# invented.
class KeptArgumentsTest < Minitest::Test
  WRITERS = {
    "attr_writer :label" => [false],
    "attr_accessor :label" => [false],
    "attr_accessor :note, :label" => [false],
    "private attr_writer(:label)" => [false],
    "class << self\n attr_writer :label\n end" => [true],
    "mattr_writer :label" => [false, true],
    "mattr_accessor :label" => [false, true],
    "cattr_accessor(:label) { 1 }" => [false, true],
    "cattr_accessor :label, default: 1" => [false, true]
  }.freeze

  # What stands beside `attr_accessor :label` in Box, or in another file.
  REPLACED = [
    "class Box\n def label=(value)\n end\nend",
    "class Box\n define_method(:label=) { |value| }\nend",
    "class Box\n alias_method :label=, :note\nend",
    "class Box\n def self.make(name) = define_method(name) { |value| }\nend",
    "class Late\n def self.go(name) = Box.define_method(name) { |value| }\nend",
    "module Over\n def label=(value)\n end\nend\nBox.prepend(Over)",
    "module Over\n def label=(value)\n end\nend\nclass Box\n def initialize = extend(Over)\nend",
    "class Late\n def go(box)\n def box.label=(value)\n end\n end\nend",
    "Box.class_eval(text)",
    # The macro of the class body is another method.
    "class Box\n def self.attr_accessor(name) = nil\nend",
    "module Macro\n def attr_accessor(name) = nil\nend",
    "module Macro\n define_method(name) { |value| }\nend",
    "class Module\n alias_method :attr_accessor, :odd\nend",
    "Class.define_method(name) { |value| }"
  ].freeze

  KEPT = [
    "class Box\n def note=(value)\n end\nend",
    "class Box\n attr_writer :label\nend",
    "class Tin\n def label=(value)\n end\nend",
    "class Tin\n def self.make(name) = define_method(name) { |value| }\nend",
    "module Over\n def note=(value)\n end\nend\nBox.prepend(Over)"
  ].freeze

  def test_each_macro_that_stores_its_argument
    WRITERS.each do |line, sides|
      found = decide({ "box.rb" => "class Box\n #{line}\nend\n" })
      assert_equal sides.map { ["::Box", "label=", _1] }, found, line
    end
  end

  # Whenever the macro runs, the writer it leaves returns its argument, so
  # a class that a load hook opens counts as one at the top of a file. A def
  # beside it may be the one Ruby keeps.
  def test_a_macro_that_runs_later
    hooked = "ActiveSupport.on_load(:record) do\n class Box\n  attr_accessor :label\n end\nend\n"
    assert_equal [["::Box", "label=", false]], decide({ "box.rb" => hooked })
    assert_empty decide({ "box.rb" => "class Box\n def label=(value) = nil\nend\n#{hooked}" })
  end

  def test_what_may_take_the_writers_place
    REPLACED.each { assert_empty decide(beside(_1)), _1 }
    KEPT.each { assert_equal [["::Box", "label=", false]], decide(beside(_1)), _1 }
  end

  def test_a_name_the_text_does_not_give_is_no_writer
    ["attr_writer name", "attr_writer(*names)", "mattr_accessor name", "thread_mattr_accessor :label", "other.attr_writer :label"].each do |line|
      assert_empty decide({ "box.rb" => "class Box\n #{line}\nend\n" }), line
    end
  end

  # The last definition in a class body stands, and a prepended module
  # answers wherever its prepend is written.
  def test_a_def_before_the_writer
    assert_equal [["::Box", "label=", false]], decide({ "box.rb" => "class Box\n def label=(value)\n end\n attr_writer :label\nend\n" })
    assert_empty decide({ "box.rb" => "module Over\n def label=(value)\n end\nend\nclass Box\n prepend Over\n attr_writer :label\nend\n" })
  end

  # The booted app says whether Ruby made the method that stands there, so
  # no text needs to say whose macro ran.
  def test_the_booted_app_settles_the_macro
    texts = beside("module Macro\n def attr_accessor(name) = super\nend")
    key = ["::Box", "label="]
    assert_empty decide(texts)
    assert_empty decide(texts, booted: { key => false })
    assert_equal [[*key, false]], decide(texts, booted: { key => true })
    assert_empty decide(beside("class Late\n def self.go(name) = Box.define_method(name) { |value| }\nend"), booted: { key => true })
  end

  # The values that the checker reads the same way under `untyped` and under
  # a type of its own, and those that it reads in another way.
  READ_THE_SAME = [
    "box.label = 1", "box&.label = nil", "self.label = params[:label] || \"none\"", "box.label = [1, *names]", "box.label = { a: 1, **rest }",
    "box.label = (ready? ? :a : \"a#{name}\")", "box.label = Time.zone.now", "box.label = box.note = @size", "box.label ||= []",
    "box.note = {}", "other = {}\nbox.label = other", "label = {}", "box[:label] = {}", "box.send(:label=, {})", "use(label: {})"
  ].freeze
  READ_ANOTHER_WAY = [
    "box.label = {}", "box&.label = {}", "box.label = { **rest }", "box.label = [1, {}]", "box.label = given || {}", "box.label = box.note = {}",
    "box.label ||= {}", "box.label &&= {}", "box.label += {}", "box.label = -> { 1 }", "box.label = lambda { 1 }", "box.label = names.map { |name| name.size }",
    "box.label = names.inject(&:+)", "box.label = (size = [])", "box.label = (while ready? do break 1 end)", "box.label, size = pair",
    "for box.label in names do end", "Box.new.tap { |box| box.label = {} }", "def fill(box) = box.label = {}"
  ].freeze

  def test_a_value_that_the_parameters_type_reads_in_another_way
    READ_THE_SAME.each { assert_equal [["::Box", "label=", false]], decide(beside(_1)), _1 }
    READ_ANOTHER_WAY.each { assert_empty decide(beside(_1)), _1 }
  end

  # A macro inherited from a class counts below that class alone.
  def test_a_macro_of_a_class_above
    texts = beside("class Base\n define_singleton_method(name) { |field| }\nend")
    assert_equal [["::Box", "label=", false]], decide(texts, above: [])
    assert_empty decide(texts, above: ["::Base"])
  end

  def beside(text) = { "app/box.rb" => "class Box\n attr_accessor :label\nend\n", "app/late.rb" => "#{text}\n" }

  def decide(texts, above: [], booted: {})
    methods = [false, true].map do |singleton|
      Sigfactory::Results::Method.new(owner: "::Box", name: "label=", singleton: singleton, overloaded: false, declared: false, family: [], library: nil, replaced: nil, taken: nil)
    end
    classes = %w[::Box ::Tin ::Late ::Base].to_h { [_1, []] }.merge("::Box" => above)
    Sigfactory::KeptArguments.decide(methods, Sigfactory::Redefined.definitions(texts), open: Sigfactory::KeptArguments.open(texts.values), ancestors: classes, booted: booted).to_a
  end

  # The row of the parameter says what the signature says.
  def test_the_parameter_of_such_a_writer_has_its_type
    writers = [["::Order", false, "Value"], ["::Order", true, nil]].map { |owner, singleton, type| Sigfactory::Results::Decision.new(owner:, name: "label=", singleton:, type:, reason: nil, pure: false) }
    rows = %w[label= self.label= mark=].map { Sigfactory::Parameters::Decision.new(owner: "::Order", method: _1, parameter: "val", type: nil, reason: "no call") }

    assert_equal ["Value", nil, nil], Sigfactory::KeptArguments.taken(writers, rows, []).map(&:type)
    assert_equal [nil, "no call", "no call"], Sigfactory::KeptArguments.taken(writers, rows, []).map(&:reason)
  end

  def test_a_writer_takes_what_its_variable_holds
    decision = ->(name, type, singleton: false) { Sigfactory::Results::Decision.new(owner: "::Box", name:, singleton:, type:, reason: nil, pure: false) }
    variable = ->(name, type) { Sigfactory::Results::Variable.new(owner: "::Box", name:, type:, reason: nil) }
    methods = [decision["size=", "Value"], decision["note=", "Value"], decision["size=", "Value", singleton: true], decision["same", "Value"]]
    variables = [variable["@size", "::Integer?"], variable["@note", nil], variable["@same", "::String"]]
    assert_equal ["::Integer?", "Value", "Value", "Value"], Sigfactory::KeptArguments.held(methods, variables).map(&:type)

    rows = %w[size= note= self.size=].map { Sigfactory::Parameters::Decision.new(owner: "::Box", method: _1, parameter: "value", type: nil, reason: "no call") }
    assert_equal ["::Integer?", "Value", "Value"], Sigfactory::KeptArguments.taken(methods, rows, variables).map(&:type)

    # Ruby names no parameter of its own writer, so the calls gave no row.
    added = Sigfactory::KeptArguments.taken(methods, [], variables)
    assert_equal [["::Box", "size=", "", "::Integer?"]], added.map { [_1.owner, _1.method, _1.parameter, _1.type] }
  end
end
