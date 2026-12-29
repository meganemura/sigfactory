# frozen_string_literal: true

require_relative "request_overlap"
screen = RequestOverlap.new
{
  "params[:id]" => :raw,
  "params[:id].to_i" => :conversion,
  "params[:id]&.to_i" => :other,
  "params[:id].to_i(16)" => :other,
  "params[:id].strip.to_s" => :other,
  "Item.find(params[:id])" => :find,
  "params[:id] || false" => :or_node
}.each do |src, expected|
  parsed = Prism.parse(src)
  raise unless parsed.success? && screen.classify(parsed.value.statements.body.first) == expected
end
