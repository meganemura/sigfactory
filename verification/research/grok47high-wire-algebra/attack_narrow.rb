# Attacks the narrower claims: to_i and to_s on a params value, and a
# String check. A run can refute. It does not adopt a type.
#
#   ruby verification/research/grok47high-wire-algebra/attack_narrow.rb

def report(name, broke, detail)
  puts "#{broke ? "BROKE" : "stood"}\t#{name}\t#{detail}"
end

# nil and String convert. Array and Hash do not answer to_i.
report("nil.to_i is Integer", !nil.to_i.is_a?(Integer), nil.to_i)
report("String#to_i is Integer", !"12x".to_i.is_a?(Integer), "12x".to_i)
begin
  ["1"].to_i
  report("Array param to_i", true, "returned")
rescue NoMethodError => e
  report("Array param to_i raises", false, e.class)
end
begin
  { "a" => "1" }.to_i
  report("Hash param to_i", true, "returned")
rescue NoMethodError => e
  report("Hash param to_i raises", false, e.class)
end

# to_s is total on Array and Hash, and does not give the element's type.
report("Array#to_s is String", !["1"].to_s.is_a?(String), ["1"].to_s)
report("nil.to_s is empty String", !(nil.to_s == ""), nil.to_s.inspect)

# A String check is true only of a String. An Integer from a JSON body
# fails the check and must not be given type String.
value = 3
checked = value if value.is_a?(String)
report("Integer fails is_a?(String)", !checked.nil?, checked.inspect)

# After the check, a String stays a String. That is the true branch.
value = "abc"
checked = value if value.is_a?(String)
report("String passes is_a?(String)", !checked.is_a?(String), checked.inspect)
