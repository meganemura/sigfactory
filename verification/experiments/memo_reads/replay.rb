# frozen_string_literal: true

class Basket
  attr_reader :calls

  def initialize(value, transitions)
    @memo = value
    @transitions = transitions
    @calls = 0
  end

  def read
    @memo ||= begin
      @calls += 1
      @transitions.fetch(@memo)
    end
  end

  def nil_label
    read.nil? ? nil : "fresh"
  end
end

values = [nil, false, true, 0, "pear"]
cases = changed = nil_changed = truth_changed = copies = 0
values.repeated_permutation(values.size) do |outputs|
  transitions = values.zip(outputs).to_h
  values.each do |initial|
    basket = Basket.new(initial, transitions)
    first = basket.read
    second = basket.read
    retry_rhs = !initial && !first
    raise unless basket.calls == (initial ? 0 : retry_rhs ? 2 : 1)
    raise unless first.equal?(initial || transitions.fetch(initial))
    raise unless second.equal?(retry_rhs ? transitions.fetch(first) : first)

    if outputs.uniq.size == 1
      raise unless first.equal?(second)
      copies += 1
    end
    changed += 1 unless first.equal?(second)
    nil_changed += 1 if first.nil? != second.nil?
    truth_changed += 1 if !!first != !!second
    cases += 1
  end
end
puts "cases=#{cases} changed=#{changed} nil_changed=#{nil_changed} truth_changed=#{truth_changed} copies=#{copies}"

# A stateful fallback changes despite two adjacent calls.
class Alternating
  def initialize
    @flag = false
  end

  def read
    @memo ||= begin
      @flag = !@flag
      @flag ? nil : "pear"
    end
  end

  def label
    read ? nil : "fresh"
  end
end

direct = Alternating.new
raise unless [direct.read, direct.read] == [nil, "pear"]

inverted = Alternating.new
raise unless [inverted.label, inverted.label] == ["fresh", nil]

# A fallback depending only on the slot can also change the nil test.
flip = Basket.new(nil, { nil => false, false => nil })
raise unless [flip.read, flip.read] == [false, nil]
wrapped = Basket.new(nil, { nil => false, false => nil })
raise unless [wrapped.nil_label, wrapped.nil_label] == ["fresh", nil]
