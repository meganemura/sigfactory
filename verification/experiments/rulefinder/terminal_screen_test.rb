# frozen_string_literal: true

require_relative "terminal_screen"

{
  "params.require(:x)" => [],
  "params.require(:x).permit(:a)" => [:permit],
  "params.require(:x).permit(:a).to_h" => %i[permit to_h],
  "params.require(:x)&.permit(:a)" => :safe,
  "return nil if flag; params.require(:x)" => :exit,
  "params.require(:x); label" => :other
}.each do |body, expected|
  graph = SlotRank.new
  parsed = Prism.parse("class Shop; def item; #{body}; end; end")
  raise unless parsed.success?
  graph.visit(parsed.value)
  result = terminal_screen(graph, [:r, "Shop", "item"], %i[params require])
  raise result.inspect unless result == expected
end
