# frozen_string_literal: true

# A candidate triple fixes its own three flags. Count the remaining emissions
# before, between and after those three sites.
zones = (0..3).to_a
edges = zones.repeated_combination(2).to_a
cuts = (1..3).flat_map { |k| zones.combination(k).to_a }

def demands(n, size)
  return [[n]] if size == 1

  (0..n).flat_map { |k| demands(n - k, size - 1).map { [k] + _1 } }
end

def panel(sizes, edges, cuts)
  stats = Hash.new(0)
  masks = {}
  sizes.each do |n|
    targets = demands(n, 4)
    edges.repeated_combination(n) do |es|
      actual = [[]].product(*es).map { |_, *out| (0..3).map { |j| out.count(j) } }.uniq
      forced = cuts.map { |cut| es.count { |a, b| cut.include?(a) && cut.include?(b) } }
      targets.each do |target|
        failed = cuts.each_index.select { |j| target.values_at(*cuts[j]).sum < forced[j] }
        safe = actual.include?(target)
        raise unless safe == failed.empty?
        stats[:cases] += 1
        stats[:realizable] += 1 if safe
        next if safe

        masks[failed] ||= [es, target]
        stats[:old_false_positive] += 1 if failed.all? { |j| cuts[j].size == 2 }
      end
    end
  end
  warn "#{sizes}: #{stats.inspect}"
  masks
end
train = panel(0..3, edges, cuts)
witness = train.find { |failed, _| failed.all? { |j| cuts[j].size == 2 } }
warn "witness #{witness.inspect}"
fits = (0...(1 << cuts.size)).select do |mask|
  train.keys.all? { |bad| bad.any? { |j| mask[j] == 1 } }
end
warn "fits #{fits.inspect}"
raise unless fits.one? && fits.first == (1 << cuts.size) - 1
panel(4..4, edges, cuts)

# Restore the three fixed sites and their unchosen partners in the witness.
pairs = [[0, 2], [4, 6], [1, 7], [3, 8], [5, 9]]
worlds = pairs.first.product(*pairs.drop(1)).map do |kept|
  (0..9).filter_map { |i| i if kept.include?(i) }
end
raise if worlds.any? { |xs| xs.values_at(0, 1, 3) == [1, 3, 5] }
raise unless worlds.any? { |xs| xs.values_at(1, 2, 4) == [1, 3, 5] }
warn "32 concrete worlds checked"
