# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = ["import RestReceiver", "open Sigfactory Sigfactory.RestReceiver"]
# Only generated identifiers and fixed syntax enter the method definition.
(0..2).to_a.repeated_permutation(3) do |pre, opt, post|
  params = Array.new(pre) { |i| "a#{i}" } + Array.new(opt) { |i| "b#{i}=nil" } +
    ["*xs"] + Array.new(post) { |i| "c#{i}" }
  klass = Class.new
  klass.class_eval("def collect(#{params.join(',')}); xs; end")
  receiver = klass.new
  shape = "(⟨#{pre},#{opt},true,#{post}⟩ : Shape)"
  (0..9).each do |n|
    args = (1..n).to_a
    begin
      result = receiver.collect(*args)
      raise if result.equal?(args)
      lines << "#guard lower #{shape} ≤ #{n} ∧ capture #{shape} #{args} = #{result}"
    rescue ArgumentError
      lines << "#guard #{n} < lower #{shape}"
    end
  end
end
SelectorReplay.verify(lines)
puts "#{lines.length - 2} positional comparisons"
