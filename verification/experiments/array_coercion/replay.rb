# frozen_string_literal: true

class Probe
  attr_reader :calls

  def initialize(mode)
    @mode = mode
    @calls = 0
  end

  def to_ary
    @calls += 1
    case @mode
    when :array then [1, 2]
    when :none then nil
    when :invalid then 7
    when :raise then raise ArgumentError
    end
  end
end

class List < Array
  def to_ary
    raise "unexpected conversion"
  end
end

forms = ["x,y", "x,", "x,*y", "*y,x", "x,*z,y"]
counts = Hash.new(0)
forms.product(%i[array none invalid raise list wrapped]).each do |lhs, mode|
  probe = Probe.new(mode)
  value = case mode
          when :list then List.new([probe])
          when :wrapped then [probe]
          else probe
          end
  calls = 0
  read = -> { calls += 1; value }
  error = nil
  begin
    result = eval("(#{lhs} = read.call)", binding)
    raise unless result.equal?(value)
  rescue ArgumentError, TypeError => e
    error = e.class
  end
  raise unless error == { invalid: TypeError, raise: ArgumentError }[mode]
  raise unless calls == 1
  raise unless probe.calls == (%i[list wrapped].include?(mode) ? 0 : 1)

  counts[error || :returned] += 1
end
p counts

# A block can replace the entire selection result before destructuring.
selections = Hash.new(0)
(0..4).each do |size|
  [nil, false, true].repeated_permutation(size) do |flags|
    rows = flags.each_with_index.map { |flag, i| [i, size - i, flag] }
    %i[ordinary escape next].each do |policy|
      probe = Probe.new(:array)
      result = rows.reject(&:last).min_by do |_, key|
        break probe if policy == :escape
        next key if policy == :next

        key
      end
      x, y, = result
      escape = policy == :escape && flags.any? { |flag| !flag }
      if escape
        raise unless result.equal?(probe) && probe.calls == 1 && [x, y] == [1, 2]
      else
        expected = rows.reverse.find { |row| !row.last }
        raise unless result.equal?(expected) && probe.calls.zero?
        raise unless [x, y] == (expected&.first(2) || [nil, nil])
      end
      selections[[policy, probe.calls]] += 1
    end
  end
end
p selections
