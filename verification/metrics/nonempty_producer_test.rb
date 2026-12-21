# frozen_string_literal: true

require_relative "../lean/selector_replay"
require "prism"

def guard_shape?(node)
  return false unless node.is_a?(Prism::IfNode) && node.subsequent.is_a?(Prism::ElseNode)
  test = node.predicate
  return false unless test.is_a?(Prism::CallNode) && test.name == :empty? &&
                      test.receiver.is_a?(Prism::LocalVariableReadNode) &&
                      !test.arguments && !test.block && !test.safe_navigation?
  failure = node.statements&.body || []
  success = node.subsequent.statements&.body || []
  failure.size == 1 && failure.first.is_a?(Prism::CallNode) &&
    !failure.first.receiver && failure.first.name == :raise &&
    success.size == 1 && success.first.is_a?(Prism::LocalVariableReadNode) &&
    success.first.name == test.receiver.name
end

ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "missing target" if files.empty?
  count = 0
  files.each do |file|
    parsed = Prism.parse_file(file)
    abort "parse failed" unless parsed.success?
    parsed.value.breadth_first_search do |n|
      count += 1 if guard_shape?(n)
      false
    end
  end
  p [File.basename(root), count]
end

def producer(xs)
  if xs.empty?
    raise ArgumentError
  else
    xs
  end
end

def observe(xs, replace)
  value = xs.each do |x|
    raise IOError if x.zero?
    return x
  rescue IOError
    raise if x == xs.last
  end
  replace ? :done : value
rescue IOError
  :raised
end

lines = ["import NonemptyProducer", "open Sigfactory.NonemptyProducer Sigfactory.EachWrapper Sigfactory.RaiseBoundary",
         "def attempt (n : Nat) : Option Sigfactory.ControllerRenders.Value := if n == 0 then none else some (.other n)"]
counts = Hash.new(0)
(0..3).each do |size|
  [0, 1].repeated_permutation(size) do |input|
    begin
      xs = producer(input)
    rescue ArgumentError
      lines << "#guard produce (#{input.inspect} : List Nat) == none"
      next
    end
    lines << "#guard produce (#{input.inspect} : List Nat) == some #{xs.inspect}"
    [:same, :prepend, :clear, :reverse].each do |edit|
      now = xs.dup
      other = now
      other.unshift(1) if edit == :prepend
      other.clear if edit == :clear
      other.reverse! if edit == :reverse
      diff = observe(now, false) != observe(now, true)
      counts[[now.last == xs.last, diff]] += 1
      lines << "#guard (loop (trace (· == ·) attempt #{now.inspect}) == .exhausted) == #{diff}"
    end
  end
end
SelectorReplay.verify(lines)
p counts
