# frozen_string_literal: true

require_relative "compare_derived"

# These plans test what follows if every read observes a covered write.
# No source-level proof of initialization is inferred from a method name.
key = "H_read_from_write:Cart:@count"
plans = []
{ "1" => "::Integer", "nil" => "nil", "false" => "bool", "unknown" => nil,
  "1; @count = nil" => "::Integer | nil", "1; @count = :bad" => "::Integer | ::Symbol" }.each do |rhs, expected|
  plan = CompareDerived.plans_for("class Cart; def update; @count = #{rhs}; end; end").first
  plans << plan
  if rhs == "1"
    raise "field lost initial nil" unless Sigfactory::PlanReader.run(plan) == ["nil | ::Integer"]
  end
  [[], ["H_read_from_write:Other:@count"], ["H_read_from_write:Cart:@other"], [key]].each do |gamma|
    conditional = plan.merge("rule" => "read", "hypotheses" => gamma)
    plans << conditional
    used = []
    values = Sigfactory::PlanReader.run(conditional) { |names, _, _| used = names }
    raise "incorrect read result" unless values == [gamma.include?(key) ? expected : nil]
    raise "missing read dependency" if values.any? && !used.include?(key)
  end
end
CompareDerived.compare("Read origins", plans)
