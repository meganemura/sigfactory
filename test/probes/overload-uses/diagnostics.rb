# frozen_string_literal: true

# A local can carry a later assignment to the next iteration. A block
# and its result can also depend on a single overload choice.
module OverloadUses
  BODIES = [
    'd.part(x).upcase',
    'd.part(x).tyop',
    'd.run(x) { |a| a.upcase }.upcase',
    '(d.run(x) { |a| a.upcase }).upcase',
    'd.run(x) { |a| a.upcase }&.upcase',
    'd.run(x) { _1.upcase }.upcase',
    'd.run(x) { it.upcase }.upcase',
    'd.run(x) { |a| a.strip }.upcase',
    'd.run(x) { |a| a.upcase }.strip',
    'd.run(x) { |a| a.upcase }.abs',
    'd.run(x) { |a| a.abs }.upcase',
    '(v=d.run(x) { |a| a.upcase }; v.upcase)',
    '(v=d.part(x); v.upcase; v.abs)',
    '(v=d.part(x); v.abs; v.upcase)',
    '(v=d.part(x); v=1 if x; v.upcase)',
    '(v=d.part(x); v.upcase; v=1)',
    '(v=d.part(x); v||=1; v.upcase)',
    '(v=d.part(x); v, w=1,2 if x; v.upcase)',
    '(v=d.part(x); [1, 2].each { v.upcase; v=1 })',
    'd.run(x) { |a| a.upcase; a.abs }',
    'd.run(x) { |a| a.upcase; a.tyop }',
    'd.run(x) { |a| a.tyop; a.upcase }',
    'd.run(x) { |a| a.upcase }.upcase.strip',
    'd.run(x) { |a| a.upcase }.itself.upcase',
    'd.run(x) { |a| a.public_send(:upcase) }.upcase',
    'd.run(x) { |a| a.upcase }.then(&:upcase)',
    'd.run(x) { |a| a.upcase }.then { _1.abs }',
    'd.part(x).upcase + 1',
    'd.part(x).upcase(123)',
    'd.part(x).upcase; 1.tyop',
    'd.part(x).upcase; d.part(x).abs',
    'd.run(x) { |a| a.upcase; a.strip }.upcase'
  ].freeze
end
