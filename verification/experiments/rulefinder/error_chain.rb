# frozen_string_literal: true

# Synthetic contract mutations. A wrong receiver or replaced add can return arbitrary data.
class ShopErrors
  Error = Struct.new(:attribute)
  attr_reader :entries
  def initialize(dispatch, factory, append)
    @dispatch, @factory, @append = dispatch, factory, append
    @entries = []
  end

  def add(attribute, strict:)
    return :foreign unless @dispatch
    item = @factory ? Error.new(attribute) : Object.new
    raise ArgumentError if strict
    @entries << (@append ? item : item.dup)
    item
  end
end

def examples(attributes, flags)
  [true, false].repeated_permutation(4).flat_map do |source, add, factory, append|
    attributes.product(flags).map do |attr, strict|
      bag = ShopErrors.new(source && add, factory, append)
      facts = [source, add, factory, append, !!strict, attr.is_a?(Symbol)]
      begin
        value = bag.add(attr, strict: strict)
        typed = value.is_a?(ShopErrors::Error)
        [facts, [typed, typed && value.equal?(bag.entries.last), false]]
      rescue ArgumentError
        [facts, [false, false, true]]
      end
    end
  end
end

train = examples([:tea, "tea"], [false, true])
held = examples([:base, "name", 7], [nil, 0, ArgumentError])
grammar = [nil, true, false].repeated_permutation(6).to_a
def matches(c, row)
  c.zip(row).all? { |v, b| v.nil? || v == b }
end

puts <<~LEAN
  inductive Result where
    | raised
    | returned (typed same : Bool)
  def model (source add factory append strict : Bool) :=
    if source && add then
      if strict then Result.raised else Result.returned factory append
    else Result.returned false false
LEAN
targets = { typed: "∃ s, result = .returned true s", identical: "result = .returned true true",
            raises: "result = .raised" }
targets.each_with_index do |(name, target), j|
  fits = grammar.select { |c| train.all? { |facts, y| matches(c, facts) == y[j] } }
  raise unless fits.one?
  cube = fits.first
  raise unless held.all? { |facts, y| matches(cube, facts) == y[j] }
  warn "#{name} #{cube} #{train.size} #{held.size} positives=#{held.count { _1.last[j] }}"
  terms = cube.zip(%w[source add factory append strict symbol]).filter_map { |v, n| "#{n} = #{v}" unless v.nil? }
  puts <<~LEAN
    theorem found_#{name} (source add factory append strict _symbol : Bool) :
        let result := model source add factory append strict
        (#{target}) ↔ #{terms.join(" ∧ ")} := by
      cases source <;> cases add <;> cases strict <;> simp [model]
    #print axioms found_#{name}
  LEAN
end
