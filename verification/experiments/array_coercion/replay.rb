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
