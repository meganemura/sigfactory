# frozen_string_literal: true

# From the checkout under test: bundle exec ruby -Ilib PATH
# Ask whether the helper keeps at least one possible source of a name
# whenever Ruby actually calls the named method. No application code is run.
require "sigfactory/folds"

class Witness
  attr_reader :hits
  def initialize = @hits = 0
  def mark(_value)
    @hits += 1
    self
  end
end

names = ['"mark"', ':mark', 'name', '*[name]']
tails = ['', ', **{}', ', **opts', ', **nil', ', **opts, **{}', ', *[]', ', {}', ', x: 1']
blocks = ['', ', &nil', ', &nothing', ', &->(a, b) { a }', ') { |a, b| a }']
initials = ['', 'obj, ', '*[], ', '*[obj], ']
misses = []
by_tail = Hash.new(0)
counts = Hash.new(0)
names.product(tails, blocks, initials, %w[reduce inject]).each do |name_expr, tail, block, initial, operation|
  obj = Witness.new
  name = 'mark'
  opts = {}
  nothing = nil
  list = initial.include?("obj") ? [1] : [obj, 1]
  source = "list.#{operation}(#{initial}#{name_expr}#{tail}#{block}"
  source += ")" unless block.start_with?(")")
  parsed = Prism.parse(source)
  unless parsed.success?
    counts[:syntax] += 1
    next
  end
  call = parsed.value.statements.body.first
  kept = Sigfactory::Folds.names(call.arguments.arguments, call.block)
  begin
    eval(source, binding)
  rescue TypeError, ArgumentError, NoMethodError
    counts[:raised] += 1
  end
  if obj.hits.positive?
    counts[:dispatch] += 1
    unless kept.any? { _1.slice == name_expr }
      misses << source
      by_tail[tail] += 1
    end
  else
    counts[:no_dispatch] += 1
  end
end
p counts
p by_tail
puts misses.first(4)
puts "Missed name sources: #{misses.size}"
abort "incomplete fold names" unless misses.empty? && counts[:dispatch].positive?
