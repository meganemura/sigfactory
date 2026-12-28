# frozen_string_literal: true

# A class assignment returns the argument. An ordinary call forwards its
# result. A mail action delegates to the message without being one.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/session_context.rb" => <<~CONTEXT,
      class SessionContext < ActiveSupport::CurrentAttributes
        attribute :token
        def token=(value)
          super
          "changed"
        end
        def marker = "changed"
      end
    CONTEXT
    "app/models/delivery_box.rb" => <<~BOX,
      class DeliveryBox
        def plain(order) = ReceiptMailer.receipt(order)
        def parameterized(order) = ReceiptMailer.with({}).receipt(order)
        def badge = CardsController.helpers.badge
      end
    BOX
    "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\n  helper BadgesHelper\nend\n",
    "app/helpers/badges_helper.rb" => "module BadgesHelper\n  def badge = 7\nend\n"
  }
}.freeze
CASES = [
  ["class assignment", nil, "123", "SessionContext.token="],
  ["instance writer", nil, '"changed"', "SessionContext#token="],
  ["class method", nil, '"changed"', "SessionContext.marker"],
  ["plain delivery", nil, "Instance[%w[ActionMailer::MessageDelivery Delegator ActiveSupport::Tryable BasicObject]]", "DeliveryBox#plain"],
  ["parameterized delivery", nil, "Instance[%w[ActionMailer::Parameterized::MessageDelivery ActionMailer::MessageDelivery Delegator ActiveSupport::Tryable BasicObject]]", "DeliveryBox#parameterized"],
  ["class helper", nil, "7", "DeliveryBox#badge"]
].freeze
