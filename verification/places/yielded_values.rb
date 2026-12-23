# frozen_string_literal: true

# Which methods of an Enumerator give a block with one parameter less than
# the element that RBS names. `each_with_index` yields two values, and RBS
# says the element is `[String, Integer]`. A block that names one parameter
# gets the first value alone where the method hands the values on as they
# are, and both in an Array where it packs them. The judge is the same call
# on a list that holds the pairs.
#
#   ruby yielded_values.rb
SOURCES = {
  "each_with_index" => -> { %w[a b].each_with_index }, "each.with_index(1)" => -> { %w[a b].each.with_index(1) }, "each_with_object" => -> { %w[a b].each_with_object(1) }, "map.with_index" => -> { %w[a b].map.with_index }, "each_char.with_index" => -> { "ab".each_char.with_index },
  "a hash's each_with_index" => -> { { k: 1 }.each_with_index }, "a hash's each" => -> { { k: 1 }.each }, "a hash's select" => -> { { k: 1 }.select }, "each_slice" => -> { %w[a b].each_slice(1) }, "each_entry" => -> { %w[a b].each_with_index.each_entry }
}.freeze
ARGUMENTS = { inject: [1], reduce: [1], each_slice: [1], each_cons: [1], each_with_object: [1], with_object: [1], zip: [[1]] }.freeze
NAMES = ((Enumerable.instance_methods + Enumerator.instance_methods(false)).uniq.sort - %i[cycle lazy to_set size rewind next peek next_values peek_values inspect + to_a entries]).freeze

def given(all, name)
  seen = []
  all.public_send(name, *ARGUMENTS[name]) { |*values| seen << values; 1 } if %i[inject reduce].include?(name)
  all.public_send(name, *ARGUMENTS[name]) { |one| seen << one; 1 } unless %i[inject reduce].include?(name)
  seen
rescue ArgumentError, NoMethodError, TypeError
  seen
end

SOURCES.each do |what, source|
  other = NAMES.reject { |name| given(source.call, name) == given(source.call.to_a.each, name) }
  puts "#{what}: element #{source.call.first.inspect}", "  a block with one parameter gets another value under #{other.empty? ? "none" : other.join(" ")}"
end
