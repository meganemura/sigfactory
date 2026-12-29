# frozen_string_literal: true

module CoreTemplates
  module_function

  COLORS = [1, 2, 4].freeze

  # One row owns a designated private slot. Only unassigned slots
  # can differ from the base elsewhere. Ignore the valid input.
  def options(base, private_slot, free)
    j, b = private_slot
    first = base.dup
    first[j] = b
    rows = [first]
    free.each do |k, x|
      rows += rows.select { |r| r[k] == base[k] }.map { |r| r.dup.tap { |s| s[k] = x } }
    end
    rows.filter_map do |r|
      next if r.uniq.size < 2
      unique = r.each_index.sum { |i| r.count(r[i]) == 1 ? 1 << i : 0 }
      [unique & ~(1 << j), free.map { |k, x| r[k] == x ? unique & ~(1 << k) : nil }]
    end
  end

  # Select row patterns and designated providers of free slots.
  # Each deletion must be witnessed outside its own column.
  def compatible?(patterns, d, n)
    lists = Array.new(n) { [] }
    patterns.each_with_index do |list, h|
      list.each do |private_loss, other|
        choices = [[1 << (h + d), private_loss]]
        other.each_with_index do |loss, i|
          next unless loss && loss != 0
          choices += choices.map { |used, mask| [used | (1 << i), mask | loss] }
        end
        choices.each do |used, mask|
          n.times { |i| lists[i] << [used, mask] if mask[i] == 1 }
        end
      end
    end
    lists.each(&:uniq!)
    cover?(lists, 0, 0)
  end

  def cover?(lists, covered, used)
    smallest = nil
    lists.each_with_index do |list, i|
      next if covered[i] == 1
      available = list.select { |u, _| (used & u).zero? }
      return false if available.empty?
      smallest = available if !smallest || smallest.size > available.size
    end
    !smallest || smallest.any? { |u, w| cover?(lists, covered | w, used | u) }
  end

  def screen(n, d)
    counts = Hash.new(0)
    COLORS.repeated_combination(n) do |base|
      sizes = COLORS.map { |x| base.count(x) }
      next unless sizes == sizes.sort.reverse
      slots = base.each_index.flat_map { |j| (COLORS - [base[j]]).map { |b| [j, b] } }
      slots.combination(d) do |free|
        counts[:total] += 1
        patterns = (slots - free).map { |slot| options(base, slot, free) }
        all = patterns.flatten(1)
        possible = all.reduce(0) { |v, (p, _)| v | p }
        lists = free.each_index.map { |i| all.filter_map { |_, q| q[i] }.uniq }
        full = (1 << n) - 1
        next unless lists.first.product(*lists.drop(1)).any? { |l| l.reduce(possible, :|) == full }
        counts[:loose] += 1
        next unless compatible?(patterns, d, n)
        counts[:remaining] += 1
        yield base, free if block_given?
      end
    end
    counts
  end
end

[2, 3].each { |d| p CoreTemplates.screen(8, d) } if $PROGRAM_NAME == __FILE__
