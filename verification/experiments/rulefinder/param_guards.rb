# frozen_string_literal: true

# Shop's model of blank on the chosen value domain.
def checks(x)
  blank = !x || (x.respond_to?(:empty?) && x.empty?) || (x.is_a?(String) && x.strip.empty?)
  [!!x, !blank, blank, x.nil?, !x]
end

# Every read comes from a key-normalizing store. Mutate the queried slot or a neighbor.
class ShopParams
  def initialize
    @data = {}
  end

  def [](key) = @data[key.to_s]
  def []=(key, value)
    @data[key.to_s] = value
  end
end

def world_rows(values)
  values.product(values, [true, false], [true, false], [true, false]).map do |old, new_value, same, write, symbol|
    params = ShopParams.new
    params[:item] = old
    params[:other] = new_value
    guards = checks(params[:item])
    params["item"] = new_value if write
    key = same ? :item : :other
    result = params[symbol ? key : key.to_s]
    [guards, same, write, symbol, result]
  end
end

train = world_rows([nil, false, 0, "", :tea])
held = world_rows([nil, false, [], {}, " ", "cup", 1])
cubes = [nil, true, false].repeated_permutation(4).to_a
def accepts(cube, row, i)
  facts = [row[0][i], *row[1..3]]
  cube.zip(facts).all? { |v, b| v.nil? || v == b }
end

puts <<~LEAN
  inductive Param where | missing | falsity | blank | other
  theorem every (p : Param → Prop) : (∀ x, p x) ↔ p .missing ∧ p .falsity ∧ p .blank ∧ p .other := by
    constructor
    · intro h; exact ⟨h _, h _, h _, h _⟩
    · rintro ⟨a,b,c,d⟩ x; cases x <;> assumption
  def reread (old next : Param) (same write : Bool) :=
    if write then next else if same then old else next
LEAN
ops = %w[direct present blank nilTest negated]
ops.each_with_index do |op, i|
  good = cubes.select do |c|
    selected = train.select { accepts(c, _1, i) }
    selected.any? && selected.none? { _1.last.nil? }
  end
  minimal = good.reject do |c|
    c.each_index.any? { |j| !c[j].nil? && good.include?(c.dup.tap { _1[j] = nil }) }
  end
  raise unless minimal.one?
  cube = minimal.first
  covered = held.select { accepts(cube, _1, i) }
  raise unless covered.any? && covered.none? { _1.last.nil? }
  warn "#{op} #{cube} train=#{train.size} held=#{held.size} covered=#{covered.size} false=#{covered.count { _1.last == false }}"
  conditions = cube.zip(%w[branch same write symbol]).filter_map { |v, n| "#{n} = #{v}" unless v.nil? }
  expr = ["_truth", "!_empty", "_empty", "_absent", "!_truth"][i]
  puts <<~LEAN
    def guard_#{op} (x : Param) : Bool :=
      let _truth := match x with | .missing | .falsity => false | _ => true
      let _empty := match x with | .other => false | _ => true
      let _absent := match x with | .missing => true | _ => false
      #{expr}
    theorem safe_#{op} (branch same write _symbol : Bool) :
        (∀ old next, guard_#{op} old = branch → reread old next same write ≠ .missing) ↔
        #{conditions.join(' ∧ ')} := by
      cases branch <;> cases same <;> cases write <;>
        simp [every, reread, guard_#{op}]
    #print axioms safe_#{op}
  LEAN
end
