# frozen_string_literal: true

ATOMS = {
  integer: "item.is_a?(Integer)", symbol: "item.is_a?(Symbol)",
  flag: "flag", change: "change.call", keep: "keep.call"
}.freeze

def source(tree)
  return ATOMS.fetch(tree) if Symbol === tree

  op, left, right = tree
  "(#{source(left)} #{op} #{source(right)})"
end

def paths(tree, fact, mode)
  case tree
  when :integer, :symbol then [[true, tree], [false, fact]]
  when :flag then [[true, fact], [false, fact]]
  when :change, :keep
    preserve = mode == :naive || (mode == :selective && tree == :keep)
    after = fact if preserve
    [[true, after], [false, after]]
  else
    op, left, right = tree
    paths(left, fact, mode).flat_map do |taken, state|
      taken == (op == "&&") ? paths(right, state, mode) : [[taken, state]]
    end.uniq
  end
end

def trials(tree)
  # The generator uses fixed tokens only. The callback can replace the
  # binding even when it returns false.
  probe = eval(<<~RUBY)
    ->(item, flag) do
      change = -> { item = "pear"; flag }
      keep = -> { flag }
      out = []
      out << item if #{source(tree)}
      out
    end
  RUBY
  [1, :pear, "pear", nil].product([true, false]).flat_map do |item, flag|
    probe.call(item, flag)
  end.map { |x| { Integer => :integer, Symbol => :symbol }.fetch(x.class, :other) }
end

counts = Hash.new(0)
ATOMS.keys.repeated_permutation(3) do |x, y, z|
  %w[&& ||].repeated_permutation(2) do |a, b|
    [[a, [b, x, y], z], [a, x, [b, y, z]]].each do |tree|
      observed = trials(tree)
      counts[:trees] += 1
      counts[:empty] += 1 if observed.empty?
      %i[naive conservative selective].each do |mode|
        tags = paths(tree, nil, mode).select(&:first).map(&:last).uniq
        next if tags.empty? || tags.include?(nil)

        counts[[mode, :typed]] += 1
        counts[[mode, :nonempty]] += 1 unless observed.empty?
        misses = observed.count { |tag| !tags.include?(tag) }
        counts[[mode, :wrong_trees]] += 1 if misses.positive?
        counts[[mode, :wrong_calls]] += misses
        raise source(tree) if mode != :naive && misses.positive?
      end
    end
  end
end
raise unless counts.fetch(:trees) == 1000 && counts.fetch([:naive, :wrong_calls]).positive?

p counts
