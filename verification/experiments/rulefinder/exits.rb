# frozen_string_literal: true

# Each exit carries alternative local ways to establish a fact.
# Missing facts permit arbitrary outcomes. Explore every exit still possible.
both = ARGV == ["--both"]
features = %i[normalArray normalDispatch noBreak breakArray breakDispatch]
features += [:noNormal] if both
worlds = [true, false].repeated_permutation(features.size).map { features.zip(_1).to_h }
def outcomes(w)
  paths = []
  paths << [w[:normalArray], w[:normalDispatch]] unless w[:noNormal]
  paths << [w[:breakArray], w[:breakDispatch]] unless w[:noBreak]
  paths.flat_map { |array, dispatch| array && dispatch ? [:target] : %i[target other] }.uniq
end

safe, unsafe = worlds.partition { !outcomes(_1).include?(:other) }
# A guard must hit the false facts of every adverse world.
guards = [[]]
unsafe.each do |w|
  missing = features.reject { w.fetch(_1) }
  candidates = guards.flat_map { |g| missing.map { |f| features & (g + [f]) } }.uniq
  guards = candidates.reject { |g| candidates.any? { |h| h != g && (h - g).empty? } }
end
matches = ->(g, w) { g.all? { w.fetch(_1) } }
raise unless safe == worlds.select { |w| guards.any? { matches.call(_1, w) } }
guards.each do |g|
  g.each do |f|
    raise unless unsafe.any? { |w| matches.call(g - [f], w) }
  end
end
warn "#{safe.size}/#{worlds.size} safe, #{guards.inspect}"
warn "Unreachable: #{safe.count { outcomes(_1).empty? }}"
warn "Ignoring break dispatch admits #{unsafe.count { |w| w[:normalArray] && w[:normalDispatch] && w[:breakArray] }} bad worlds"

puts "-- Generated with ruby exits.rb#{both ? " --both" : ""}"
puts "def inferred (#{features.join(' ')} : Bool) : Bool :="
puts "  " + guards.map { |g| "(#{g.join(' && ')})" }.join(" || ")
if both
  puts File.read(File.join(__dir__, "Both.txt"))
else
  puts DATA.read
end
__END__

-- Independent relational semantics. No constraint on a missing contract.
inductive Exit where
  | normal
  | escaped

def Run (a d n b e : Bool) (path : Exit) (array result : Bool) : Prop :=
  match path with
  | .normal => (a = true → array = true) ∧ (d = true → array = true → result = true)
  | .escaped => n = false ∧ (b = true → array = true) ∧
      (e = true → array = true → result = true)

theorem sound (a d n b e : Bool) (path : Exit) (array result : Bool)
    (guard : inferred a d n b e = true)
    (run : Run a d n b e path array result) : result = true := by
  simp only [inferred, Bool.or_eq_true, Bool.and_eq_true] at guard
  cases path <;> simp only [Run] at run <;> rcases guard with h | h <;> grind

theorem complete (a d n b e : Bool)
    (safe : ∀ path array result, Run a d n b e path array result → result = true) :
    inferred a d n b e = true := by
  have normal := safe .normal a (a && d)
  have escaped := safe .escaped b (b && e)
  simp only [Run, Bool.and_eq_true] at normal escaped
  simp only [inferred, Bool.or_eq_true, Bool.and_eq_true]
  grind

#print axioms sound
#print axioms complete
