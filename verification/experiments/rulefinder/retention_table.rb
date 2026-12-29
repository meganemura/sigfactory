# frozen_string_literal: true

# Label only the length on training inputs, then check the entire payload sequence.
def infer_retention(producer)
  rows = [nil, 0].product([false, true])
  fits = (0...16).to_a
  [:balanced, :all].each do |stage|
    rows.repeated_permutation(2) do |pairs|
      next if stage == :balanced && pairs.first.last == pairs.last.last
      flags = pairs.map(&:last).each
      length = pairs.map(&:first).public_send(producer) { flags.next }.length
      fits.select! { |bits| pairs.sum { bits[rows.index(_1)] } == length }
    end
    warn "#{producer} #{stage} #{fits}"
  end
  raise unless fits.one?
  bits = fits.first
  held = [nil, false, 0, ""].product([nil, []]).repeated_permutation(5)
  held.each do |pairs|
    flags = pairs.map(&:last).each
    actual = pairs.map(&:first).public_send(producer) { flags.next }
    predicted = pairs.select { |x, b| bits[(x ? 2 : 0) + (b ? 1 : 0)] == 1 }.map(&:first)
    raise unless predicted == actual
  end
  # Emit the full learned table. Discharge its equivalence to the separate
  # dispatch model before proving the downstream rules.
  terms = (0...4).select { bits[_1] == 1 }.map do |i|
    "(#{i < 2 ? '!' : ''}t && #{i.even? ? '!' : ''}p)"
  end
  semantics = { select: "p", reject: "!p" }.fetch(producer)
  puts <<~LEAN
    def table_#{producer} (t p : Bool) := #{terms.join(" || ")}
    theorem retention_#{producer} (t p : Bool) : table_#{producer} t p = #{semantics} := by
      cases t <;> cases p <;> rfl
    #print axioms retention_#{producer}
  LEAN
  semantics.sub("p", "b a")
end
