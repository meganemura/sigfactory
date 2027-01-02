# frozen_string_literal: true
# A control: the arm of a format runs on the controller, so what it writes
# there has the type of the controller's own method.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/controllers/plates_controller.rb" => <<~SRC
    class PlatesController < ActionController::Base
      def zed = 1
      def show
        respond_to do |format|
          format.html { @seen = zed }
        end
      end
      def seen = @seen
    end
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [["kept", nil, "1", "PlatesController#seen"]].freeze
