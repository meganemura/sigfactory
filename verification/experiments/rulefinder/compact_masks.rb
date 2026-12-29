# frozen_string_literal: true

require_relative "map_predicates"

puts <<~LEAN
  def nonNil {V : Type} : Value V → Bool
    | .nilVal => false
    | _ => true
LEAN

def category(x)
  x.nil? ? 0 : (x ? 2 : 1)
end

def holds(xs, mask, test)
  n = xs.count { |x| mask[category(x)] == 1 }
  [n.zero?, n.positive?, n == 1, n > 1].fetch(test)
end

words = (0..3).flat_map { |n| [nil, false, 0].repeated_permutation(n).to_a }
grammar = (0...8).to_a.product((0..3).to_a)
%w[empty any none all one].each_with_index do |op, j|
  m = "#{op}?"
  rows = words.map { |xs| [xs, xs.compact.public_send(m)] }
  collision = rows.group_by { |xs, _| xs.map { !!_1 } }.values.find { |rs| rs.map(&:last).uniq.size > 1 }
  fits = grammar.select { |r| rows.all? { |xs, y| holds(xs, *r) == y } }
  raise unless fits.one?
  mask, test = fits.first
  raise unless (mask[0] != mask[1]) == !!collision
  held = [nil, false, 0, "", []].repeated_permutation(6)
  changed = held.count do |xs|
    y = xs.compact.public_send(m)
    raise unless holds(xs, mask, test) == y
    y != xs.filter_map(&:itself).public_send(m)
  end
  warn "#{op} #{fits} witness=#{collision.inspect} differences=#{changed}/#{held.size}"
  cmp = ["= 0", "≥ 1", "= 1", "> 1"].fetch(test)
  target = ["nonNil", "(fun x => truthy x && nonNil x)", "(fun x => truthy x && nonNil x)",
            "(fun x => !truthy x && nonNil x)", "(fun x => truthy x && nonNil x)"][j]
  puts <<~LEAN
    def mask_#{op} {V : Type} : Value V → Bool
      | .nilVal => #{mask[0] == 1}
      | .falseVal => #{mask[1] == 1}
      | .other _ => #{mask[2] == 1}

    theorem compact_#{op} {V : Type} (xs : List (Value V)) :
        eval_#{op} (xs.filter nonNil) = true ↔
        (xs.filter mask_#{op}).length #{cmp} := by
      have h : @mask_#{op} V = #{target} := by
        funext x
        cases x <;> rfl
      rw [h]
      unfold eval_#{op}
      simp [#{["List.isEmpty_iff", "anyCount, List.filter_filter", "anyCount, List.filter_filter", "allCount, List.filter_filter", "List.filter_filter"][j]}] <;> grind
    #print axioms compact_#{op}
  LEAN
  next unless collision
  puts <<~LEAN
    theorem insufficient_#{op} :
        ¬ ∃ f : List Bool → Bool, ∀ xs : List (Value Unit),
          f (xs.map truthy) = eval_#{op} (xs.filter nonNil) := by
      rintro ⟨f, h⟩
      have bad := (h [.nilVal]).symm.trans (h [.falseVal])
      contradiction
    #print axioms insufficient_#{op}
  LEAN
end
