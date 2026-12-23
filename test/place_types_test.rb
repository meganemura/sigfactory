# frozen_string_literal: true

require "test_helper"
require "sigfactory/place_types"

# What each place of a call takes, read from the overloads that the shape of
# the call may fit.
class PlaceTypesTest < Minitest::Test
  def of(overloads, positionals, *keywords)
    Sigfactory::PlaceTypes.of(overloads.map { RBS::Parser.parse_method_type(_1) }, positionals, keywords)
  end

  # As sigfactory writes create!: the keywords, the same as one record, and
  # the hashes that a request gives.
  CREATE = [
    "(?name: ::String, ?email: ::String?) -> void", "({ ?name: ::String, ?email: ::String? } attributes) -> void",
    "(::Hash[::String, untyped] attributes) -> void", "(::ActionController::Parameters attributes) -> void"
  ].freeze

  def test_keywords_fit_the_overloads_that_take_symbol_keys
    assert_equal({ "name" => "::String", "email" => "(::String | nil)" }, of(CREATE, 0, "name", "email"))
    assert_equal({ "name" => "::String" }, of(CREATE, 0, "name"))
    # A record that has to have another key takes no such call.
    assert_equal({ "name" => "::String" }, of([CREATE.first, "({ name: ::Integer, id: ::Integer }) -> void"], 0, "name"))
    assert_equal({ "name" => "::String" }, of([CREATE.first, "(::String | ::Array[untyped] | false | nil) -> void", "() -> void", "(id: ::Integer) -> void"], 0, "name"))
  end

  def test_the_types_of_every_overload_that_fits_stand_together
    finds = ["(::Integer | ::String id) -> void", "(::Array[::Integer] ids) -> void", "(::Integer, ::Integer, *::Integer) -> void", "() { () -> void } -> void"]
    assert_equal({ 0 => "(::Integer | ::String | ::Array[::Integer])" }, of(finds, 1))
    assert_equal({ 0 => "::Integer", 1 => "::Integer", 2 => "::Integer" }, of(finds, 3))
    assert_equal({ 0 => "(::Integer | nil)", 1 => "::String" }, of(["(::Integer, ?::Symbol, ::String) -> void", "(nil, ::String) -> void"], 2))
    assert_equal({ 0 => "::Set[(::Integer | nil)]" }, of(["(::Set[::Integer?]) -> void"], 1))
  end

  def test_an_overload_that_does_not_say_what_it_takes_leaves_the_place_open
    assert_empty of([*CREATE, "(untyped) -> void"], 0, "name")
    assert_empty of([*CREATE, "(::Hash[::Symbol, ::Integer]) -> void"], 0, "name")
    assert_empty of([*CREATE, "(::Object) -> void"], 0, "name")
    assert_empty of([*CREATE, "(::_Each[::String]) -> void"], 0, "name")
    assert_empty of([*CREATE, "(?) -> void"], 0, "name")
    assert_equal({ "email" => "(::String | nil)" }, of([*CREATE, "(name: untyped, ?email: nil) -> void"], 0, "name", "email"))
    assert_empty of(["[T] (T) -> T"], 1)
    assert_empty of(["(^() -> void) -> void"], 1)
    # Keywords that are one more argument beside others.
    assert_empty of(["(::String, ::Integer) -> void"], 1, "name")
    assert_empty of(["(::String) -> void"], 2)
  end
end
