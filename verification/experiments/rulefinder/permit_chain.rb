# frozen_string_literal: true

require_relative "require_key"

class ShopBag < Hash
  def permit(*filters)
    ShopBag[select { |k, _| filters.include?(k) }]
  end
end

def outcome(x, key, fields)
  y = ShopRequest.new(x).require(key)
  return :wrong unless y.is_a?(ShopBag)
  result = y.permit(*fields)
  raise unless result.is_a?(ShopBag)
  :normal
rescue ShopRequest::Missing
  :early
end

def possibilities(values, key, fields)
  (1..values.size).flat_map do |n|
    values.combination(n).map do |xs|
      outcomes = xs.map { outcome(_1, key, fields) }
      [values.map { |v| xs.include?(v) }, outcomes.include?(:normal) && !outcomes.include?(:wrong)]
    end
  end
end

values = [nil, false, "", [], ShopBag.new, :tea, [0], ShopBag[tea: 1]]
train = possibilities(values, :item, [:tea])
held = possibilities([nil, false, " ", [], ShopBag.new, 0, [nil], ShopBag[milk: false]], "item", [:cup, :size])
def exact?(cube, rows)
  rows.all? { |facts, label| cube.zip(facts).all? { |v, b| v.nil? || v == b } == label }
end
fits = [true, false, nil].repeated_permutation(8).select { exact?(_1, train) }
raise unless fits.one? && exact?(fits.first, held)
warn "fits=#{fits} panels=#{held.size} safe=#{held.count(&:last)}"
raise unless outcome(false, :item, [:tea]) == :wrong
raise unless outcome([1], :item, [:tea]) == :wrong
raise unless ShopRequest.new(ShopBag[tea: 1]).require(:item).permit(:cup).empty?

terms = fits.first.zip(values).filter_map do |v, x|
  ".#{classify(x)} #{v ? '∈' : '∉'} xs" unless v.nil?
end
puts <<~LEAN
  theorem usablePermit (xs : List Input) :
      ((∃ x ∈ xs, requireKey x = some .bag) ∧
       (∀ x ∈ xs, ∀ y, requireKey x = some y → y = .bag)) ↔
      #{terms.join(" ∧ ")} := by
    have ok : ∀ x, requireKey x = some .bag ↔ x = .bag := by
      intro x; cases x <;> simp [requireKey]
    have bad : ∀ x, (∀ y, requireKey x = some y → y = .bag) ↔
        x ≠ .falsity ∧ x ≠ .scalar ∧ x ≠ .items := by
      intro x; cases x <;> simp [requireKey]
    simp only [ok, bad]
    grind
  #print axioms usablePermit
  theorem permitReturn {A : Type} (P : A → Prop) (run : Input → A → Prop)
      (contract : ∀ v, run .bag v → P v) (xs : List Input)
      (h : #{terms.join(" ∧ ")}) (x : Input) (hx : x ∈ xs)
      (y : Input) (hy : requireKey x = some y) (v : A) (hv : run y v) : P v := by
    rw [(usablePermit xs).mpr h |>.2 x hx y hy] at hv
    exact contract v hv
  #print axioms permitReturn
LEAN
