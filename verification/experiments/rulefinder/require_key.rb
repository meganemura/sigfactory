# frozen_string_literal: true

# Model the reviewed single-key branch. Keep container identity visible.
class ShopRequest
  Missing = Class.new(StandardError)
  def initialize(value)
    @values = { "item" => value }
  end

  def require(key)
    return key.map { require(_1) } if key.is_a?(Array)
    x = @values[key.to_s]
    blank = !x || (x.respond_to?(:empty?) && x.empty?) || (x.is_a?(String) && x.strip.empty?)
    return x if !blank || x == false
    raise Missing
  end
end

def classify(x)
  return :missing if x.nil?
  return :falsity if x.equal?(false)
  return :blankText if x.is_a?(String) && x.strip.empty?
  return x.empty? ? :emptyList : :items if x.is_a?(Array)
  return x.empty? ? :emptyBag : :bag if x.is_a?(Hash)
  :scalar
end

def observe(x, key)
  y = ShopRequest.new(x).require(key)
  raise unless x.equal?(y)
  classify(y)
rescue ShopRequest::Missing
  :raised
end

values = [nil, false, "", [], {}, :tea, [0], { tea: 1 }]
tags = values.map { classify(_1) }
# Alternative input sets are static possibilities, not simultaneous request values.
def panels(values, key)
  values.combination(1).to_a.then do |singles|
    (2..values.size).each { |n| singles.concat(values.combination(n).to_a) }
    singles.map { |xs| [xs.map { classify(_1) }, xs.map { observe(_1, key) }.uniq] }
  end
end
train = panels(values, :item)
held = panels([nil, false, "  ", [], {}, 0, [nil], { milk: false }], "item")
masks = (0..tags.size).flat_map { |n| tags.combination(n).to_a }
puts <<~LEAN
  inductive Input where
    #{tags.map { "| #{_1}" }.join(" ")}
    deriving DecidableEq
  def requireKey (x : Input) : Option Input :=
    match x with
    | .missing | .blankText | .emptyList | .emptyBag => none
    | _ => some x
LEAN
targets = { success: tags, container: %i[items bag emptyList emptyBag],
            scalar: %i[falsity blankText scalar], nilValue: [:missing],
            falseValue: [:falsity], failure: [:raised] }
targets.each do |name, group|
  exact = ->(mask, rows) { rows.all? { |xs, ys| xs.intersect?(mask) == ys.intersect?(group) } }
  fits = masks.select { exact.call(_1, train) }
  raise unless fits.one? && exact.call(fits.first, held)
  warn "#{name} #{fits} #{held.count { |_, ys| ys.intersect?(group) }}/#{held.size}"
  test = name == :failure ? "requireKey x = none" :
    "∃ y, requireKey x = some y ∧ y ∈ [#{group.map { ".#{_1}" }.join(', ')}]"
  puts <<~LEAN
    theorem result_#{name} (xs : List Input) :
        (∃ x ∈ xs, #{test}) ↔
        ∃ x ∈ xs, x ∈ [#{fits.first.map { ".#{_1}" }.join(', ')}] := by
      apply exists_congr
      intro x
      cases x <;> simp [requireKey]
    #print axioms result_#{name}
  LEAN
end

raise unless ShopRequest.new(false).require(:item) == false
raise unless ShopRequest.new(0).require([:item]) == [0]
raise unless ShopRequest.new(nil).require([]) == []
raise unless ShopRequest.new([nil]).require(:item) == [nil]
