# frozen_string_literal: true

# Independent exhaustive control for the signed grammar.
bits = %w[sourceOK sinkOK ordinary nonempty skipsEmpty]
worlds = [true, false].repeated_permutation(bits.size).to_a
cubes = [true, false, nil].repeated_permutation(bits.size).to_a
puts "-- Generated with ruby split.rb"
%w[map select rotate].product(%w[join length]).each do |source, sink|
  yields = source != "rotate"
  result = sink == "join" ? "string" : "integer"
  good = worlds.select { |p, q, o, n, skips| p && q && (!yields || o || (!n && skips)) }
  matches = ->(cube) { worlds.select { |w| cube.zip(w).all? { |a, b| a.nil? || a == b } } }
  valid = cubes.select { (matches.call(_1) - good).empty? }
  primes = valid.reject do |cube|
    cube.each_index.any? { |i| !cube[i].nil? && valid.include?(cube.dup.tap { _1[i] = nil }) }
  end
  raise unless primes.flat_map { matches.call(_1) }.uniq.sort_by(&:inspect) == good.sort_by(&:inspect)
  warn "#{source}_#{sink} #{good.size} worlds #{primes.inspect}"
  primes.each_with_index do |cube, i|
    args = bits.zip(cube).filter_map { |k, v| "(h#{k} : #{k} = #{v})" unless v.nil? }
    name = "split_#{source}_#{sink}_#{i}"
    puts <<~LEAN
      theorem #{name} {V : Type} (array #{result} : V → Prop)
          (sourceOK sinkOK ordinary nonempty skipsEmpty : Bool) #{args.join(" ")}
          (x y : V)
          (called : Prop) (_shape : called → #{yields} = true)
          (_skip : skipsEmpty = true → nonempty = false → ¬called)
          (produce : sourceOK = true → (called → ordinary = true) → array x)
          (consume : sinkOK = true → array x → #{result} y) : #{result} y := by
        apply consume hsinkOK
        apply produce hsourceOK
        intro hc
        first | assumption | exact False.elim (_skip hskipsEmpty hnonempty hc) | cases _shape hc
      #print axioms #{name}
    LEAN
  end
end
