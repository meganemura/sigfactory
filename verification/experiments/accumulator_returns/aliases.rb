# frozen_string_literal: true

# The interpreter changes the binding of the secondary variable at runtime.
def run(plan, basket)
  other = basket.dup
  plan.each do |op|
    case op
    when :share then other = basket
    when :copy then other = basket.dup
    when :fruit then other << "pear"
    when :quantity then other << 2
    when :empty then other.clear
    when :direct then basket << 1
    when :reset then basket.clear
    when :stop then return basket
    end
  end
  basket
end

def predicts_valid?(plan, track_aliases)
  shared = false
  valid = true
  plan.each do |op|
    case op
    when :share then shared = track_aliases
    when :copy then shared = false
    when :quantity then valid = false if shared
    when :empty then valid = true if shared
    when :direct then valid = false
    when :reset then valid = true
    when :stop then break
    end
  end
  valid
end

cases = unsafe = missed = 0
%i[share copy fruit quantity empty direct reset stop].repeated_permutation(5) do |plan|
  basket = ["apple"]
  result = run(plan, basket)
  raise unless result.equal?(basket)

  valid = result.all? { |item| item.is_a?(String) }
  raise plan.inspect unless predicts_valid?(plan, true) == valid

  direct = predicts_valid?(plan, false)
  unsafe += 1 if direct && !valid
  missed += 1 if !direct && valid
  cases += 1
end
puts "cases=#{cases} false_safe=#{unsafe} false_alarm=#{missed}"

# Boundaries of the model. Sharing can survive a shallow copy at depth two.
nested = [["pear"]]
nested.dup.first << 2
raise unless nested.first.last == 2

# A method name alone does not establish the effect of a standard operation.
basket = ["pear"]
def basket.dup = self
def basket.clear = self
basket.dup << 2
raise unless basket.last == 2

basket.clear
raise unless basket.last == 2
