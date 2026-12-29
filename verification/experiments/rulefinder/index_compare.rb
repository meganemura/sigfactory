# frozen_string_literal: true

class ShopEqual
  def initialize(answer)
    @answer = answer
  end

  def ==(_)
    @answer
  end
end

# Each row describes the observed branch, with an adversarial override on
# non-nil values. The only protected case in the model is NilClass#==.
def observations(keys, values, targets)
  keys.product(values, targets).map do |key, x, target|
    value = { key => x }[key]
    answer = value == target
    [[target.nil?, !!answer], !value.nil?]
  end
end

controls = [true, false].map { ShopEqual.new(_1) }
train = observations([:tea], [nil, false, "tea", *controls], [nil, "tea"])
held = observations(["order", 0], [nil, [], {}, 0, ShopEqual.new(:yes), ShopEqual.new(nil)], [nil, [], "coffee", 1])
def signature(rows)
  rows.group_by(&:first).transform_values { |group| group.all?(&:last) }
end
grammar = (0...16).to_a
def select_masks(grammar, rows)
  grammar.select do |mask|
    signature(rows).all? do |(nil_rhs, branch), safe|
      (mask[(nil_rhs ? 2 : 0) + (branch ? 1 : 0)] == 1) == safe
    end
  end
end
fits = select_masks(grammar, train)
raise unless fits.one? && select_masks(fits, held) == fits
warn "train=#{train.size} held=#{held.size} masks=#{fits} certified=#{held.count { signature(held)[_1.first] }}"
raise unless (ShopEqual.new(:yes) == "tea") == :yes
raise unless ({}[:absent] == nil)
raise unless (0 == 0.0) && !0.eql?(0.0)
terms = (0..3).filter_map do |i|
  "(rhsNil = #{i[1] == 1} ∧ branch = #{i[0] == 1})" if fits.first[i] == 1
end
puts <<~LEAN
  def comparison (lhsNil rhsNil otherAnswer : Bool) :=
    if lhsNil then rhsNil else otherAnswer
  theorem nonNilBranch (rhsNil branch : Bool) :
      (∀ lhsNil otherAnswer, comparison lhsNil rhsNil otherAnswer = branch → lhsNil = false)
      ↔ #{terms.join(" ∨ ")} := by
    cases rhsNil <;> cases branch <;> simp [comparison] <;> grind
  #print axioms nonNilBranch
LEAN
