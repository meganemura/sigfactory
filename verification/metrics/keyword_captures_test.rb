# frozen_string_literal: true

require_relative "keyword_captures"

cases = {
  "xs.each { h[:key] }" => true,
  "xs.each { |h| h[:key] }" => false,
  "xs.each { |; h| h = {}; h[:key] }" => false,
  "xs.each { ys.each { h[:key] } }" => true,
  "xs.each { |h| ys.each { h[:key] } }" => false,
  "xs.each { -> { h[:key] } }" => true,
  "xs.each { ->(h) { h[:key] } }" => false,
  "xs.each { |v = h| v }" => true,
  "xs.each { def nested; end }" => nil
}
lines = ["import KeywordCaptures", "open Sigfactory.KeywordCaptures"]
cases.each_with_index do |(expr, expected), index|
  parsed = Prism.parse("def work(h); #{expr}; end")
  raise unless parsed.success?
  block = parsed.value.breadth_first_search { |node| node.is_a?(Prism::BlockNode) }
  raise expr unless KeywordCaptures.captures(block)&.include?([:h, 1]) == expected
  next if expected.nil?

  uses = KeywordCaptures.uses(block).map do |nested, depth, name|
    raise unless name == :h || depth <= nested
    "⟨#{nested}, #{depth}, #{name == :h ? 1 : 2}⟩"
  end
  lines << "def reads#{index} : List Use := [#{uses.join(', ')}]"
  lines << "#guard check (fun _ => [1]) reads#{index} [] [] [] 1 == #{!expected}"
  lines << "#guard check (fun _ => []) reads#{index} [] [] [] 1 == #{!expected}"
  lines << "#guard check (fun _ => [2]) reads#{index} [] [(2,1)] [2] 1 == false"
  lines << "#guard check (fun _ => [2]) reads#{index} [] [] [2] 1"
end
SelectorReplay.verify(lines)
puts "9 syntax cases and 32 Lean controls passed"
