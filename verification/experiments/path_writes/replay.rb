# frozen_string_literal: true

def basket
  { label: "pear", prices: [1], note: 2 }
end

def trial(mode, events, counts)
  source = basket
  other = case mode
          when :fresh then basket
          when :copy then source.dup
          when :alias then source
          end
  original = source.fetch(:prices)
  shared = original.equal?(other.fetch(:prices))
  same = source.equal?(other)
  points_to_original = shared
  touched = false
  # Keep all targets alive, even if a later assignment replaces them.
  writes = []
  events.each do |event|
    case event
    when :label
      writes << [other, :label]
      other[:label] = 7
    when :note
      writes << [other, :note]
      other[:note] = "green"
    when :replace
      points_to_original = false
      writes << [other, :prices]
      other[:prices] = [:apple]
    when :inside
      touched ||= points_to_original
      writes << [other.fetch(:prices), 0]
      other.fetch(:prices)[0] = :pear
    when :share
      points_to_original = true
      writes << [other, :prices]
      other[:prices] = original
    end
  end

  keys = writes.map(&:last)
  paths = {
    label: [[[source, :label]], source[:label] == "pear"],
    price: [[[source, :prices], [original, 0]], source[:prices][0] == 1]
  }
  paths.each_value do |cells, stable|
    top = cells.first.last
    parent = same && keys.include?(top)
    child = cells.size == 2 && keys.include?(0)
    conflicts = {
      key: keys.include?(top) || child,
      root: parent || (same && child),
      initial: parent || (shared && child),
      possible: parent || ((shared || events.include?(:share)) && child),
      ordered: parent || (cells.size == 2 && touched),
      observed: cells.any? do |object, key|
        writes.any? { |target, slot| target.equal?(object) && key == slot }
      end
    }
    raise unless conflicts[:ordered] == conflicts[:observed]
    counts[:reads] += 1
    counts[:changed] += 1 unless stable
    conflicts.each do |policy, conflict|
      next if conflict

      counts[[policy, :retained]] += 1
      counts[[policy, :wrong]] += 1 unless stable
    end
  end
end

counts = Hash.new(0)
%i[fresh copy alias].each do |mode|
  %i[label note replace inside share].repeated_permutation(4) do |events|
    trial(mode, events, counts)
  end
end
p counts
raise unless counts[:reads] == 3750
%i[key possible ordered observed].each { |policy| raise unless counts[[policy, :wrong]].zero? }
%i[root initial].each { |policy| raise unless counts[[policy, :wrong]].positive? }
