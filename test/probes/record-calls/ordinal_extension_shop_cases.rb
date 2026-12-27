# The extension changes just the private helper. Both public methods
# still come from FinderMethods and pass on the extension's value.
SHOP = {
  "insert" => [
    ["app/models/order_listing.rb", "  def heading", "  private def find_nth(index) = :other\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def o4 = orders.where(id: 0).third
      def o5 = orders.where(id: 0).fourth

    RUBY
  ]
}.freeze
CASES = [
  ["third with a different find_nth", nil, ":other", "Customer#o4"],
  ["fourth with a different find_nth", nil, ":other", "Customer#o5"]
].freeze
