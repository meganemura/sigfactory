# frozen_string_literal: true

require_relative "caller_screen"

{
  "sell(params[:x])" => :syntactic_only,
  "sell(params[:x]); sell(1)" => :additional_inputs_or_calls,
  "obj.sell(params[:x])" => :unresolved_receiver,
  "sell(params[:x].to_s)" => :indirect,
  "sell(params[:x]); def self.sell(x); end" => :multiple_definitions
}.each do |body, expected|
  g = SlotRank.new
  parsed = Prism.parse("class Shop; def sell(x); end; def run; #{body}; end; end")
  raise unless parsed.success?
  g.visit(parsed.value)
  result = CallerScreen.new(g).audit([:p, "Shop", "sell", "x"], %i[params []])
  raise result.inspect unless result.first == expected
end
