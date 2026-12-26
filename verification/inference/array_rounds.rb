# frozen_string_literal: true

# Exhaustive bounded model of the scheduling change. Check both directions
# on three result slots, including losses that coincide with a new link.
require "sigfactory"

r = Sigfactory::Results
types = [nil, "::Integer", "::String", "::Array[untyped]", "::Array[::String]", "::Array[::Integer]"]
states = types.repeated_permutation(3).to_h do |state|
  rows = state.each_with_index.map do |type, i|
    r::Decision.new(owner: "::Sample", name: "f#{i}", singleton: false, type: type, reason: nil, pure: false)
  end
  [state, r::Decisions.new(methods: rows, variables: [], parameters: [])]
end
added = 0
states.each do |a, prev|
  states.each do |b, curr|
    changes = a.zip(b).reject { _1 == _2 }
    ordinary = changes.any? && changes.all? { |old, _| old.nil? }
    extra = !ordinary && changes.any? { |old, _| old.nil? } && changes.all? do |old, value|
      old.nil? || (old == types[3] && types.last(2).include?(value))
    end
    raise [a, b].inspect unless r.grown?(prev, curr) == (ordinary || extra) && r.grew?(prev, curr) == ordinary
    added += 1 if extra
  end
end
puts "#{states.size**2} transitions, #{added} bounded extensions"
