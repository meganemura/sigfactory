# frozen_string_literal: true

require "test_helper"
require "sigfactory/default_values"

# The page in which the checker reads the defaults that are no literal, and
# what is taken from its answers.
class DefaultValuesTest < Minitest::Test
  PATH = "app/models/crate.rb"
  PAGE = "app/models/crate.defaults"

  def lines(text) = Sigfactory::DefaultValues.new({ PATH => text }).pages.flat_map { _1.text.lines(chomp: true) }

  def call(line, type, path: PAGE, name: "format")
    Sigfactory::Parameters::Call.new(path:, line:, name:, kind: "typed", receiver: "const", receiver_type: "singleton(::Kernel)", reached: ["::Kernel.format"],
                                     arguments: [["str", "::String"], ["send", type]], keywords: {}, spread: nil)
  end

  def test_a_default_stands_in_a_method_of_its_class
    text = "module Kit\n  class Crate\n    def rows(size, user = Current.user, limit: read_limit, count: 1) = user\n    def self.open(on = today) = on\n    class << self\n      def shut(on: today) = on\n    end\n  end\nend\n"
    assert_equal [
      'module Kit; class Crate; def sigfactory_default = ::Kernel.format("", (Current.user)); end; end',
      'module Kit; class Crate; def sigfactory_default = ::Kernel.format("", (read_limit)); end; end',
      'module Kit; class Crate; def self.sigfactory_default = ::Kernel.format("", (today)); end; end',
      'module Kit; class Crate; def self.sigfactory_default = ::Kernel.format("", (today)); end; end'
    ], lines(text)
  end

  # A block may run on another object, and a constant is found by the classes
  # around the text whoever runs it.
  def test_a_default_in_a_block_that_asks_nothing_of_self
    text = "module Crate::Read\n  class_methods do\n    def rows(user: Current.user, limit: make, box: self, size: Shelf.size(make)) = user\n    def self.open(on = Date.current) = on\n  end\nend\n"
    assert_equal ['module Crate::Read; def sigfactory_default = ::Kernel.format("", (Current.user)); end',
                  'module Crate::Read; def sigfactory_default = ::Kernel.format("", (Date.current)); end'], lines(text)
  end

  # The page has no such parameter, block, or place to run in.
  def test_a_default_that_reads_more_than_its_object_is_left_out
    ["def rows(size, limit = size + 1) = limit", "def rows(limit = (@size = make)) = limit", "def rows(limit = (made = make)) = made", "def rows(size, limit = size.then { |size| size }) = limit", "def rows(limit = @limit) = limit", "def rows(limit = pick(@limit)) = limit", "def rows(limit = yield) = limit", "def rows(limit = super()) = limit",
     "def rows(limit = binding) = limit", "def rows(limit = block_given?) = limit", "def rows(limit = make(<<~TEXT)) = limit\n  text\nTEXT", "included do\n  def rows(limit = make) = limit\nend",
     "def crate.rows(limit = make) = limit", "class << crate\n  def rows(limit = make) = limit\nend"].each { |body| assert_empty lines("class Crate\n#{body}\nend\n"), body }
    assert_empty lines("def rows(limit = make) = limit\n")
    assert_equal 1, lines("class Crate\n  def rows(pick = ->(size) { [1].map { size } }) = pick\nend\n").size
    # A type that the text gives itself is no evidence.
    refute_includes lines("class Crate\n  def rows(limit = make(1, #: String\n    2)) = limit\nend\n").join, "String"
  end

  def test_the_types_that_stand
    text = "class Crate\n  def rows(first = pick(1,\n    2), last = make) = first\nend\n"
    defaults = Sigfactory::DefaultValues.new({ PATH => text })
    first, last = text.index("pick"), text.index("make")
    # The first expression takes two lines of the page.
    assert_equal({ [PATH, first] => "::Integer", [PATH, last] => "::String | nil" }, defaults.types([call(1, "::Integer"), call(3, "::String | nil"), call(1, "::Symbol", name: "pick")]))
    assert_empty defaults.types([call(1, "untyped"), call(2, "::Integer"), call(1, "::Integer", path: PATH)])
    assert defaults.own?(call(1, "::Integer"))
    refute defaults.own?(call(1, "::Integer", path: "app/models/crate"))
  end

  def test_a_method_defined_twice_takes_either_default
    text = "class Crate\n  def rows(size = make) = size\n  def rows(size = 1) = size\nend\n"
    defs = Sigfactory::Needs.new({ PATH => text }, ->(_, _) { [] }).methods
    key = ["::Crate", "rows", "size"]
    assert_equal({ key => "::Integer | ::String" }, Sigfactory::Parameters.defaults(defs, { [PATH, text.index("make")] => "::String" }))
    assert_empty Sigfactory::Parameters.defaults(defs)
  end
end
