# frozen_string_literal: true

# Each edit is made alone. Omitting an unknown value is a negative control,
# distinct from dropping the early refusal and keeping the union intact.
r = Sigfactory::Results
p = Sigfactory::Parameters
EDITS = {
  "return_unknown" => [r, :verdict, "values.each do |value|", "values = values.reject { unwritten(_1.last, selfs: true) } if values.any? { !unwritten(_1.last, selfs: true) }\n      values.each do |value|"],
  "reopen" => [r, :verdict, "if defs.size > 1", "if false"],
  "local" => [r, :verdict, "if unfollowed.include?(place)", "if false"],
  "memo" => [r, :verdict, 'if ["::Integer", "::Integer | nil", "nil | ::Integer", "::Integer?"].include?(previous.to_s)', "if true"],
  "block" => [r, :verdict, "if blocks.include?(place)", "if false"],
  "argument" => [p, :types, 'refused[name] ||= "the value passed at #{place} is #{refusal}, #{left}"', "next"],
  "default" => [p, :types, 'refused[name] ||= "the call at #{place} leaves it to its default, #{left}"', "next"],
  "mutable_rest" => [p, :types, "elsif lists.include?(name) && type.match?(CHANGEABLE)", "elsif false"],
  "caller_self" => [p, :types, "elsif CapturedSelf.said?(type) &&", "elsif false &&"],
  "assignment" => [r, :variable, "return [nil, reason]", "return [nil, reason] unless writes.any? { write_reason(_1).nil? }\n        writes = writes - [write]"],
  "nil" => [r, :variable, 'types << "nil" unless settled', "nil"],
  "module" => [r, :variable, "if in_module", "if false"],
  "outside" => [r, :variable, "if outside", "if false"],
  "keys" => [r, :variable, "if lost", "if false"]
}.freeze
