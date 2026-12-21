# frozen_string_literal: true

require "active_support/core_ext/object/blank"
require_relative "behavioral_diff"

diff = VerifiedChanges::BehavioralDiff
checks = 0
%i[blank? present? presence].each do |api|
  term = diff.new("class Probe; def f(x) = x.#{api}; end", rails: true).method_expr(:f)
  diff::DOMAIN.each do |x|
    raise "predicate disagreement" unless diff.run(term, x).equal?(x.public_send(api))
    checks += 1
  end
end
raise "expected string counterexample" unless " ".blank? && !!" "
puts "#{checks} nullable boolean cases agree. Whitespace is truthy and blank."
