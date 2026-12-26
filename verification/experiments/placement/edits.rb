# frozen_string_literal: true

require "sigfactory"

EDITS = {
  "overwrite" => [Sigfactory::PlacedArguments, :read, ".take_while { !_1.nil? }", ""],
  "dynamic" => [Sigfactory::PlacedArguments, :read, "key.unescaped : nil", 'key.unescaped : "unknown"'],
  "position" => [Sigfactory::PlacedArguments, :read, "plain.take_while", "plain.select"],
  "shared" => [Sigfactory::PlacedArguments, :of, "one.keywords & other.keywords", "one.keywords | other.keywords"],
  "owner" => [Sigfactory::Results, :reader, "variables.fetch([method.owner, variable], nil)", "variables.values.find { _1.name == variable }"],
  "arm" => [Sigfactory::CalledEnds, :same?, "plain.to_set == others.to_set", "plain.to_set >= others.to_set"],
  "empty" => [Sigfactory::PlacedArguments, :read, "behind = pairs.reverse", <<~'RUBY'.strip]
    pairs = pairs.reject do |pair|
      pair.is_a?(Prism::AssocSplatNode) && (value = pair.value).is_a?(Prism::HashNode) && value.elements.empty?
    end
    behind = pairs.reverse
  RUBY
}.freeze
