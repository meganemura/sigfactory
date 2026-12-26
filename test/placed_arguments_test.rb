# frozen_string_literal: true

require_relative "test_helper"

class PlacedArgumentsTest < Minitest::Test
  def placed(text, name) = Sigfactory::PlacedArguments.of(text).fetch([1, name]).to_h.values

  def test_an_empty_hash_splat_cannot_overwrite_a_keyword
    assert_equal [0, ["k"], false], placed("pack(k: 1, **{})", "pack")
    assert_equal [0, ["k"], false], placed("pack(**opts, k: 1, **{})", "pack")
    assert_equal [0, [], false], placed("pack(k: 1, **{}, **opts)", "pack")
    assert_equal [0, [], false], placed("pack(k: 1, **{k: value})", "pack")
    assert_equal [0, [], false], placed("pack(k: 1, **{}); pack(k: 1, **opts)", "pack")
  end

  def test_what_stands_in_front_of_a_splat_and_behind_a_keyword_splat_keeps_its_place
    assert_equal [1, ["label"], true], placed("pack(size, *rest, 2, first: 1, **options, label: name)\n", "pack")
    assert_equal [2, [], false], placed("pack(1, 2, a: 1, **options)\n", "pack")
  end

  # `...` may hold any keyword, and so may a key that the text does not spell.
  def test_what_may_hold_any_key_moves_the_ones_before_it
    assert_equal [1, [], true], placed("def go(...) = pack(1, ...)\n", "pack")
    assert_equal [0, ["b"], false], placed("pack(a: 1, name => 2, b: 3)\n", "pack")
  end

  def test_two_calls_on_one_line_keep_what_both_keep
    assert_equal [1, ["b"], true], placed("pack(1, 2, **o, a: 1, b: 2); pack(1, *r, b: 3)\n", "pack")
  end

  def call(text, arguments, keywords, spread)
    Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "pack", kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments: arguments.map { ["send", _1] }, keywords:, spread:,
                                     placed: Sigfactory::PlacedArguments.of(text).fetch([1, "pack"]))
  end

  def parameters(*rows) = rows.map { |kind, name| Sigfactory::Facts::Parameter.new(kind:, name:) }

  def test_the_parameters_that_a_splat_cannot_reach
    given = call("pack(size, a: 1, **options, label: name)\n", ["::Integer"], { "a" => "::Integer", "label" => "::String" }, "a keyword splat")
    keyed = parameters(%w[req size], %w[opt more], %w[key a], %w[keyreq label])
    assert_equal({ "size" => "::Integer", "more" => nil, "label" => "::String" }, Sigfactory::Parameters.in_place(keyed, given))
    # With no keyword parameter, the splat is one more plain argument or none.
    assert_equal({ "size" => "::Integer" }, Sigfactory::Parameters.in_place(parameters(%w[req size], %w[opt options]), given))
    assert_empty Sigfactory::Parameters.in_place(parameters(%w[opt size], %w[req options]), given)
    assert_empty Sigfactory::Parameters.in_place(keyed, given.with(placed: nil))
  end

  def test_a_splat_moves_what_stands_behind_it
    given = call("pack(size, *rest, 2, label: name)\n", ["::Integer", "::Integer"], { "label" => "::String" }, "a splat")
    assert_equal({ "size" => "::Integer", "label" => "::String" }, Sigfactory::Parameters.in_place(parameters(%w[req size], %w[req other], %w[key label]), given))
  end

  def test_a_call_with_a_splat_types_what_it_surely_passes
    method = Sigfactory::Parameters::Method.new(owner: "::Crate", name: "pack", parameters: parameters(%w[req size], %w[key a], %w[keyreq label]), callers: ["::Crate"], open: nil)
    given = call("pack(size, a: 1, **options, label: name)\n", ["::Integer"], { "a" => "::Integer", "label" => "::String" }, "a keyword splat")
    found = Sigfactory::Parameters.types(method, [given]).to_h
    assert_equal ["::Integer", "::String"], %w[size label].map { found.fetch(_1).first }
    assert_match(/passes a keyword splat/, found.fetch("a").last)
  end
end
