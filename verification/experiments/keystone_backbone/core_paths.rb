# frozen_string_literal: true

require_relative "core_bound"

module CorePaths
  module_function

  # Two left inputs, a chain of m inputs, then two right inputs.
  def build(m, links = (1...m).to_a + [nil])
    raise ArgumentError unless m.positive? && links.size == m
    links.each_with_index { |j, i| raise ArgumentError if j && (j == i || !(0...m).cover?(j)) }
    row = ->(prefix, fill, suffix) { prefix.digits.reverse + [fill] * m + suffix.digits.reverse }
    rows = [row.call(711, 1, 22), row.call(421, 4, 22), row.call(141, 1, 22),
            row.call(412, 4, 22), row.call(114, 1, 22)]
    links.each_with_index do |dest, i|
      r = row.call(dest ? 111 : 411, 1, 22)
      r[i + 3] = 2
      r[dest + 3] = 4 if dest
      rows << r
    end
    entry = row.call(111, 1, 12)
    entry[3] = 4
    rows + [entry, row.call(111, 1, 42), row.call(411, 1, 21), row.call(411, 4, 24)]
  end

  def self.orbit(links, i)
    path = []
    while i && !path.include?(i)
      path << i
      i = links[i]
    end
    i ? [true, path.drop(path.index(i))] : [false, path]
  end

  def self.minimum(links)
    cyclic, path = orbit(links, 0)
    sizes = cyclic ? [] : [8 + path.size]
    links.each_index do |i|
      looped, cycle = orbit(links, i)
      sizes << cycle.size if looped
    end
    sizes.min
  end

  def self.families(m, prefix = [], &block)
    return yield prefix if prefix.size == m
    ([nil] + (0...m).to_a - [prefix.size]).each do |dest|
      families(m, prefix + [dest], &block)
    end
  end

  def self.measure(m)
    counts = Hash.new(0)
    families(m) do |links|
      counts[minimum(links)] += 1
    end
    counts.sort.to_h
  end
end

(1..6).each { |m| p [m, CorePaths.measure(m)] } if $PROGRAM_NAME == __FILE__
