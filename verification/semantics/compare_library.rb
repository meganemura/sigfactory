# frozen_string_literal: true

require_relative "compare_derived"

# Synthetic signature applications. A matching key represents an assumed
# result contract, never a discovery about the installed library.
key = "shop-1:Cart#price/0"
other = "shop-2:Cart#price/0"
frame = "H_lib_ivar_frame"
id = "H_result:#{key}"
sets = [[], [id], [frame], [id, frame], ["H_result:#{other}"], ["H_result:"]]
plans = [key, other, ""].product(sets, sets).map do |name, gamma, labels|
  { "signatureKey" => name, "hypotheses" => gamma, "expr" => { "tag" => "ext", "hyps" => labels, "args" => [] } }
end
expected = CompareDerived.lean_answers(plans)
actual = plans.map do |plan|
  gamma, name, expr = plan.fetch_values("hypotheses", "signatureKey", "expr")
  value = SigfactoryDerivedCore.chain_write_library(gamma, name, Sigfactory::PlanReader.ty("int"),
    Sigfactory::PlanReader.expr(expr))
  text = value.value if value.is_a?(SigfactoryDerivedCore::Some)
  label = "H_result:#{name}"
  allowed = !name.empty? && gamma.include?(label) && expr.fetch("hyps") == [label]
  raise "wrong contract selection" unless text == (allowed ? "::Integer" : nil)
  raise "invalid RBS" if text && RBS::Parser.parse_type(text, require_eof: true).to_s != text
  text
end
raise "contract mismatch" unless expected == actual
puts JSON.generate(cases: actual.size, accepted: actual.compact.size, mismatches: 0)

require_relative "core_signatures"

# Resolve actual declarations. Even identical result spellings on two
# methods of the same owner must not share an application premise.
entries = %i[length size bytesize].map do |method|
  CoreSignatures.integer_result("::String", method) or raise "missing core signature"
end
%i[index to_i does_not_exist].each do |method|
  raise "unexpected application" if CoreSignatures.integer_result("::String", method)
end
real = entries.product([nil, *entries]).map do |entry, supplied|
  name = entry.fetch(:key)
  gamma = supplied ? ["H_result:#{supplied.fetch(:key)}"] : []
  { "signatureKey" => name, "hypotheses" => gamma,
    "expr" => { "tag" => "ext", "hyps" => ["H_result:#{name}"], "args" => [] } }
end
oracle = CompareDerived.lean_answers(real)
answers = real.map do |plan|
  gamma, name, expr = plan.fetch_values("hypotheses", "signatureKey", "expr")
  result = SigfactoryDerivedCore.chain_write_library(gamma, name, Sigfactory::PlanReader.ty("int"),
    Sigfactory::PlanReader.expr(expr))
  result.value if result.is_a?(SigfactoryDerivedCore::Some)
end
raise "wrong core answers" unless answers == oracle && answers == entries.product([nil, *entries]).map { |a, b| "::Integer" if a == b }
puts JSON.generate(rbs: RBS::VERSION, declarations: entries.map { _1.except(:key) },
  cases: real.size, conditional: answers.compact.size, mismatches: 0)
