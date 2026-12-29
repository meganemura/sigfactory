# frozen_string_literal: true

require_relative "write_overlap"

sites = LookupWrites.new
sites.index("shop.rb", <<~SHOP)
  @item = params[:id]
  @item = lookup(params[:id])
  @item = params[:id].to_s
  @item = params[:id] || other
  @item = lookup(params[:id], params[:id])
SHOP

def reason(line, value = "params[:id]")
  ["the value written at shop.rb:#{line} is untyped (first unknown: `#{value}`), so sigfactory leaves it untyped"]
end

raise unless sites.route("@item", reason(1)) == [[]]
raise unless sites.route("@item", reason(2, "params")) == [[:arguments_node, :argument]]
raise unless sites.route("@item", reason(3)) == [[:receiver]]
raise unless sites.route("@item", reason(4)) == [[:or_node]]
raise unless sites.route("@item", reason(5)).empty?
