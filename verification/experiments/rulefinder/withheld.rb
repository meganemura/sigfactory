# frozen_string_literal: true

require_relative "query_space"

puts File.read(File.join(__dir__, "QueryModel.txt"))
worlds = QuerySpace::WORLDS
all = worlds.uniq
full = QuerySpace.infer(all)
checks = {}

def certificate(cube, target, witness, id)
  args = QuerySpace::FACTS.zip(cube).filter_map { |k, v| "#{k} = #{v}" unless v.nil? }
  goal = target.map { "answer = .#{_1}" }.join(" ∨ ")
  prop = (args + ["Run typed populated scalar zero answer", goal]).join(" → ")
  puts "def rule#{id} : Prop := ∀ (typed populated scalar zero : Bool) (answer : Tag), #{prop}"
  if witness
    bits, tag = witness
    run = "Run #{bits.join(' ')} .#{tag}"
    puts <<~LEAN
      theorem reject#{id} : ¬rule#{id} := by
        intro h
        have run : #{run} := by constructor <;> simp
        have bad := h #{bits.join(' ')} .#{tag} #{(['rfl'] * args.size).join(' ')} run
        grind
    LEAN
  else
    puts <<~LEAN
      theorem accept#{id} : rule#{id} := by
        unfold rule#{id}
        intros
        rename_i run
        cases run <;> grind
    LEAN
  end
end

{
  zero: ->(w) { w[3] },
  empty: ->(w) { !w[1] },
  both: ->(w) { w[3] || !w[1] },
  foreign: ->(w) { !w[0] }
}.each do |name, omit|
  held, train = worlds.partition { |w, _| omit.call(w) }
  rows = train.uniq
  warn "#{name} held=#{held.size} train=#{train.size}"
  loop do
    rules = QuerySpace.infer(rows)
    errors = []
    rules.each do |cube, target|
      witness = held.find { |w, t| QuerySpace.matches?(cube, w) && !target.include?(t) }
      errors << witness if witness
      key = [cube, target]
      next if checks.key?(key)

      certificate(cube, target, witness, checks.size)
      checks[key] = !witness
    end
    warn "  rows=#{rows.size} rules=#{rules.size} rejected=#{errors.size} add=#{errors.first.inspect}"
    break if errors.empty?
    raise if rows.include?(errors.first)
    rows << errors.first
  end
  raise unless QuerySpace.infer(rows) == full
end
warn "unique certificates #{checks.values.tally}"
