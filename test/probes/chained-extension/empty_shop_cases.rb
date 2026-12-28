# frozen_string_literal: true

# The send selects a receiver. Only the outer call extends it.
SHOP = {
  "write" => {
    "app/controllers/receipts_controller.rb" => <<~RUBY,
      class ReceiptsController < ActionController::Base
        def show = answer
        def answer = head(:ok)
      end
    RUBY
    "script/receipt.rb" => "Rails.public_send(:logger).extend(Module.new)\n"
  }
}.freeze
CASES = %w[answer show].map do |name|
  ["An unrelated send before an empty extension leaves #{name} intact", nil, "true", "ReceiptsController##{name}"]
end.freeze
