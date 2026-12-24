# frozen_string_literal: true

require "test_helper"
require "sigfactory/new_lines"
require "sigfactory/workspace"

# Which of the types written last a new line of the checker takes back, as
# Workspace asks it.
class NewLinesTest < Minitest::Test
  N = Sigfactory::NewLines

  def found(name, *values) = N::Written.new(owner: "::A", name: name, singleton: false, type: values.join(" | "), values: values)

  def test_a_new_line_takes_back_the_methods_its_def_calls_that_it_names
    way, side = found("way", ":asc", ":desc"), found("side", ":left", ":right")
    scope = ->(*names) { N::Scope.new(lines: 1..2, names: names.to_set, at: { 2 => names.first(1).to_set }, name: "mine", silent: false) }
    said = "Cannot pass a value of type `:other` as an argument of type `(:asc | :desc)`"
    assert_equal [way], N.blamed(said, 1, scope.("way", "side"), [way, side])
    assert_equal [side], N.blamed("Type `bot` does not have method `x`", 1, scope.("side"), [way, side])
    assert_equal [way], N.blamed(said, 1, nil, [way, side])
    assert_equal [way, side], N.blamed("no", 1, scope.("other"), [way, side])
    assert_equal [way, side], N.blamed("no", 1, scope.("way", "side"), [way, side])
    assert_equal [way], N.blamed("no", 2, scope.("way", "side"), [way, side])
    assert_equal [found("mine")], N.blamed("no", 1, scope.("other"), [way, found("mine")])
  end

  def test_a_scope_with_a_for_or_an_ensure_is_silent
    scopes = N.scopes("way\ndef a = way\ndef b\n  for x in [side] do end\nend\ndef c\n  side\nensure\n  1\nend\n")
    assert_equal [[1, false], [2, false], [3, true], [6, true]], scopes.map { [_1.lines.begin, _1.silent] }.sort
    assert_equal [[1, %w[map method way]], [2, %w[other]]], N.scopes("[1].map(&method(:way))\nother").flat_map { |each| each.at.map { |line, names| [line, names.sort] } }
    assert_equal [%w[way], %w[way], %w[side], %w[side]], scopes.sort_by { _1.lines.begin }.zip([1, 2, 3, 6]).map { |each, _| each.names.to_a }
  end

  # `page` has a type only since a body gave load one, which a check then
  # took back, and the line it brings is in the def that takes the page. The
  # void of that def is another rule's, which came after.
  def test_a_type_that_followed_a_body_goes_with_the_line_it_brings
    decision = ->(name, type) { Sigfactory::Results::Decision.new(owner: "::Desk", name: name, singleton: false, type: type, reason: nil, pure: false, steady: false, takes: nil) }
    parameter = ->(name, type) { Sigfactory::Parameters::Decision.new(owner: "::Desk", method: name, parameter: "page", type: type, reason: type ? nil : "untyped") }
    before = Sigfactory::Results::NONE.with(methods: [decision.("load", nil), decision.("title", nil), decision.("attach", nil)], parameters: [parameter.("attach", nil), parameter.("count", nil)])
    ruled = before.with(methods: [decision.("load", nil), decision.("title", "::String"), decision.("attach", nil)], parameters: [parameter.("attach", "::Page?"), parameter.("count", "::Page")])
    after = ruled.with(methods: ruled.methods.map { _1.name == "attach" ? _1.with(type: "void") : _1 })
    text = "class Desk\n  def attach(page) = page.body\n  def count(page) = page.size\nend\n"
    line = Sigfactory::Diagnostic.new(path: "a.rb", line: 2, column: 26, severity: "error", id: "Ruby::NoMethod", message: "Type `(::Page | nil)` does not have method `body`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    bodied = [N::Written.new(owner: "::Desk", name: "load", singleton: false, type: "::Page?", values: [])]
    given = Sigfactory::Workspace.allocate.without_followers(after, before, ruled, bodied, { "a.rb" => N.scopes(text) }) do |tried|
      tried.parameters.any? { _1.method == "attach" && _1.type } ? [line] : []
    end
    assert_equal [nil, "::String", "void", nil, "::Page"], given.methods.map(&:type) + given.parameters.map(&:type)
  end
end
