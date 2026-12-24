# frozen_string_literal: true

# Calls presence, presence_in, and in? with the bundle's own Active
# Support on values of several classes, and hands the contract whether the
# same object came back. It loads Active Support alone, and no application.

require_relative "../../../conformance"

Contracts::Conformance.run("kept_values", application: false, plan: :required) do |check|
  require "set"
  require "active_support/core_ext/object/blank"
  require "active_support/core_ext/object/inclusion"

  values = {
    "text" => "a", "empty text" => "", "spaces" => "  ", "list" => [1], "empty list" => [], "zero" => 0,
    "nil" => nil, "false" => false, "true" => true, "a bare object" => Object.new
  }
  back = lambda do |value, given|
    next "nil" if given.nil?

    given.equal?(value) ? "self" : "another"
  end
  kept = check.observing { values.transform_values { back.(_1, _1.presence) } }
  # Each asks a text about something that holds it and something that does not.
  asked = {
    "Array" => [%w[a b], %w[b]], "Range" => ["a".."c", "b".."c"], "Hash" => [{ "a" => 1 }, { "b" => 1 }],
    "Set" => [Set["a"], Set["b"]], "String" => %w[cart b]
  }
  text = "a"
  inside = check.observing { asked.transform_values { |others| others.map { text.in?(_1) } } }
  kept_inside = check.observing { [%w[a b], %w[b]].map { back.(text, text.presence_in(_1)) } }
  root = Gem.loaded_specs.fetch("activesupport").full_gem_path
  files = check.observing { %w[presence presence_in in?].to_h { [_1, text.method(_1).source_location.first.delete_prefix("#{root}/")] } }
  check.holds("each method is Object's") { %i[presence presence_in in?].all? { text.method(_1).owner == Object } }
  check.saw(kept:, inside:, kept_inside:, files:)
end
