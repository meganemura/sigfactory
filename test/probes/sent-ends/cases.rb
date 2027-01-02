# frozen_string_literal: true

# A send of a name every caller writes. The type must hold the value the
# expression returns. A form the rule does not settle stays untyped, which
# holds every value.
price = ->(more) { <<~RUBY }
  class Price
    def net = 100
    def gross = 110
    def currency = "JPY"
    def show(kind) = public_send(kind)
  end
  #{more}
RUBY

CASES = [
  ["symbols", price.("[:net, :gross].each { |kind| Price.new.show(kind) }"), "Price.new.show(:net)", "Price#show"],
  ["strings", price.(%(["net", "gross", "currency"].each { |kind| Price.new.show(kind) })), 'Price.new.show("currency")', "Price#show"],
  ["joined", price.(%(Price.new.show("gr" + "oss"))), 'Price.new.show("gross")', "Price#show"],
  ["sent", price.("Price.new.public_send(:show, :currency)"), "Price.new.public_send(:show, :currency)", "Price#show"],
  ["subclass", price.("class Sale < Price\n  def net = \"sale\"\nend\nSale.new.show(:net)"), "Sale.new.show(:net)", "Price#show"],
  ["changed", price.(%(["net"].each { |kind| kind.replace("currency"); Price.new.show(kind) })), 'Price.new.show("currency")', "Price#show"],
  ["default", price.("def show(kind = :currency) = public_send(kind)\nPrice.new.show"), "Price.new.show", "Price#show"],
  ["method", price.("Price.new.method(:show).call(:currency)"), "Price.new.method(:show).call(:currency)", "Price#show"],
  ["arguments", price.("Price.new.show(:net, 1) rescue Price.new.show(:net)"), "Price.new.show(:net)", "Price#show"]
].freeze
