# frozen_string_literal: true

# Abstract dispatch contracts. Unknown calls can return any tag.
tags = %i[array string integer other]
sources = { map: true, select: true, rotate: false }
sinks = { join: :string, length: :integer }
features = %i[sourceOK sinkOK ordinary nonempty]
worlds = [true, false].repeated_permutation(features.size).map { features.zip(_1).to_h }
puts "-- Generated with ruby search.rb"
sources.to_a.product(sinks.to_a).each do |(source, yields), (sink, result)|
  outcomes = worlds.to_h do |w|
    mid = w[:sourceOK] && (!yields || w[:ordinary] || !w[:nonempty]) ? [:array] : tags
    [w, mid.flat_map { |t| w[:sinkOK] && t == :array ? [result] : tags }.uniq]
  end

  # Learn positive conjunctions around the all-true training point.
  examples = [worlds.first]
  loop do
    guards = (0..features.size).flat_map { features.combination(_1).to_a }
    covers = ->(g, w) { g.all? { w.fetch(_1) } }
    guard, tag = guards.product(tags).find do |g, t|
      examples.all? { |w| !covers.call(g, w) || outcomes[w] == [t] }
    end
    bad = worlds.select { |w| covers.call(guard, w) && outcomes[w] != [tag] }
    if bad.empty?
      name = "#{source}_#{sink}"
      warn "#{name} #{guard} => #{tag}, #{examples.size - 1} refinements"
      args = guard.map { "(h#{_1} : #{_1} = true)" }.join(" ")
      puts <<~LEAN
        theorem #{name} {V : Type} (array #{result} : V → Prop)
            (sourceOK sinkOK ordinary nonempty : Bool) #{args}
            (x y : V)
            (produce : sourceOK = true → (#{yields} = true → nonempty = true → ordinary = true) → array x)
            (consume : sinkOK = true → array x → #{result} y) : #{tag} y := by
          apply consume hsinkOK
          apply produce hsourceOK
          #{yields ? "exact fun _ _ => hordinary" : "intro h; cases h"}
        #print axioms #{name}
      LEAN
      break
    end
    witness = bad.max_by { _1.values.count(false) }
    features.each do |f|
      trial = witness.merge(f => true)
      witness = trial if bad.include?(trial)
    end
    warn "  reject #{guard} => #{tag} when false: #{witness.reject { |_, v| v }.keys}"
    examples << witness
  end
end
