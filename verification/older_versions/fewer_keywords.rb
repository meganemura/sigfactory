# frozen_string_literal: true

# The type of a member for a version of the library whose method leaves out some optional keywords
# (Signatures.fitted). Each row states the type the older method may have; `WRONG` names a result
# that the older method need not give. Run with `ruby -I<checkout>/lib fewer_keywords.rb`.
require "sigfactory"

MEMBERS = Sigfactory::Contracts.shipped.flat_map { |contract| contract.typed.map { [contract, _1] } }
SAMPLE = MEMBERS.first.last
ROW = Sigfactory::Facts::Parameter
KINDS = { "req" => /\Auntyped (\w+)/, "opt" => /\A\?untyped (\w+)/, "rest" => /\A\*untyped (\w+)/, "keyrest" => /\A\*\*untyped (\w+)/, "key" => /\A\?(\w+):/, "keyreq" => /\A(\w+):/ }.freeze
rows = lambda do |shape|
  shape.delete_prefix("(").delete_suffix(")").split(", ").map { |each| KINDS.each { |kind, form| (name = each[form, 1]) && (break ROW.new(kind:, name:)) } }
end

FORMS = {
  "right, one keyword less" => ["(?a: untyped, ?b: untyped)", "(?a: ::Integer, ?b: ::Integer) -> ::String", "(?a: untyped)", ["(?a: ::Integer) -> ::String"]],
  "an overload that needs it" => ["(?a: untyped)", "(a: ::Integer) -> ::String | () -> nil", "()", ["() -> nil"]],
  "overloads that become the same" => ["(?a: untyped)", "(?a: true) -> ::String | (?a: false) -> nil", "()", ["() -> ::String"]],
  "it still arrives in the options" => ["(?a: untyped, **untyped rest)", "(a: ::Integer, **untyped) -> ::String | (**untyped) -> nil", "(**untyped rest)", ["(a: untyped, **untyped) -> untyped"]],
  "a hash took it before" => ["(?a: untyped)", "(?a: ::Integer) -> ::String", "(?untyped options)", :withheld],
  "it was needed before" => ["(?a: untyped)", "(?a: ::Integer) -> ::String", "(a: untyped)", :withheld],
  "another keyword beside it" => ["(?a: untyped, ?b: untyped)", "(?a: ::Integer, ?b: ::Integer) -> ::String", "(?a: untyped, ?c: untyped)", :withheld]
}.freeze
FORMS.each do |name, (shape, type, older, wanted)|
  member = SAMPLE.with(shape:, type:)
  fitted = Sigfactory::Signatures.fitted(member, rows.(older))
  result = fitted.equal?(member) ? "withheld" : fitted.type
  right = wanted == :withheld ? result == "withheld" : wanted.any? { result == "withheld" || result.start_with?(_1) }
  puts "#{right ? "right" : "WRONG"}  #{name}: #{result}"
end

# A shipped type that is printed again after the parser read it is the same type, and each member
# that can lose a keyword stands on the method's own body.
read = ->(type) { Sigfactory::Signatures.overloads_of(type.gsub(/%\{(\w+)\}/) { "X#{$1}" }) rescue nil }
again = MEMBERS.map(&:last).reject { |member| (once = read.(member.type)).nil? || once.empty? || read.(once.join(" | ")) == once }
unread = MEMBERS.map(&:last).select { read.(_1.type).nil? }
puts "#{unread.size} shipped types are refused by the parser there: #{unread.map(&:type).grep(/\binstance\b/).size} name `instance`, #{unread.count { _1.shape.match?(/\?\w+: /) }} can lose a keyword"
puts "#{again.size} of #{MEMBERS.size} shipped types change when printed again"
loose = MEMBERS.select { |contract, member| member.shape.match?(/\?\w+: /) && !member.by.include?(member.method_name) }
puts "can lose a keyword, and `by` does not name the method: #{loose.map { "#{_2.method_name} (#{_2.by.join(", ")[0, 200]})" }.uniq.join("; ")}"
