# frozen_string_literal: true
# The controller has a respond_to of its own.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/controllers/plates_controller.rb" => <<~SRC,
    class PlatesController < ActionController::Base
      def zed = 1
      def show
        respond_to do |format|
          format.html { @seen = zed }
        end
      end
      def seen = @seen
      private def respond_to = yield(OddFormats.new)
    end
  SRC
  "app/models/odd_formats.rb" => <<~SRC
    class OddRunner
      def zed = :odd
      def run(block) = instance_exec(&block)
    end
    class OddFormats
      def html(&run) = OddRunner.new.run(run)
    end
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [["own", nil, ":odd", "PlatesController#seen"]].freeze
