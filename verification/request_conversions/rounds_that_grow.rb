# frozen_string_literal: true

# Whether Results.grew? can go on for ever. A round counts as growing where no type is lost and
# fewer rows are without one, and a row that goes away counts as one of those.
# Run from a checkout of the branch: `bundle exec ruby -Ilib rounds_that_grow.rb`.
require "sigfactory"

def round(**types)
  rows = types.map { |name, type| Sigfactory::Results::Variable.new(owner: "::Chain", name: "@#{name}", type:, reason: nil) }
  Sigfactory::Results::Decisions.new(methods: [], variables: rows, parameters: [], interfaces: [], blocks: [], answers: [])
end

ring = [round(a: nil), round(b: nil), round(c: nil)]
steps = ring.each_cons(2).to_a << [ring.last, ring.first]
puts "three rounds in a ring, no type at all: #{steps.map { |before, after| Sigfactory::Results.grew?(before, after) }.inspect}"
puts "a row that goes away: #{Sigfactory::Results.grew?(round(a: nil, b: "::String"), round(b: "::String"))}"
