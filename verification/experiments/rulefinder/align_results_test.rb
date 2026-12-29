# frozen_string_literal: true

require_relative "align_results"

sites = ResultSites.new
sites.index("shop.rb", <<~SHOP)
  def sell
    show(items.sort, price)
  end
  def duplicate
    show(price, price)
  end
SHOP

def reason(name, line)
  "the value its body ends with is untyped because the result of `#{name}` on line #{line} is untyped (the def at shop.rb:#{line - 1}), left"
end

status, keys = sites.align("sell", [reason("sort", 2)] * 2)
raise unless status == :adjacent && keys == Set[[:items, :sort, :receiver], [:sort, :show, 0]]
raise unless sites.align("sell", [reason("price", 2)]).last == Set[[:price, :show, 1]]
raise unless sites.align("duplicate", [reason("price", 5)]).first == :ambiguous
raise unless sites.align("sell", [reason("alias", 2)]).first == :unmatched
raise unless sites.align("sell", [reason("sort", 5)]).first == :definition
