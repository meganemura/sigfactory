# Extending with an empty module leaves the previous extension in place.
SHOP = {
  "write" => {
    "app/controllers/receipts_controller.rb" => <<~RUBY,
      class ReceiptsController < ActionController::Base
        def show = answer
        def answer = head(:ok)
      end
    RUBY
    "script/receipt.rb" => <<~RUBY
      patch = Object.const_get(ENV.fetch("RECEIPT_PATCH"))
      controller = ReceiptsController.new
      controller.extend(patch).extend(Module.new)
    RUBY
  }
}.freeze
CASES = %w[answer show].map do |name|
  ["An earlier extension answers head through #{name}", nil, '"changed"', "ReceiptsController##{name}"]
end.freeze
