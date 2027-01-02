# frozen_string_literal: true
# An action takes the arm itself and runs it on another object.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/controllers/plates_controller.rb" => <<~SRC,
    class PlatesController < ActionController::Base
      def zed = 1
      def show
        respond_to do |format|
          format.html { @seen = zed }
          other = OddRunner.new
          other.run(format.instance_variable_get(:@responses).values.first)
          format.html
        end
      end
      def seen = @seen
    end
  SRC
  "app/models/odd_runner.rb" => <<~SRC
    class OddRunner
      attr_reader :seen
      def zed = :odd
      def run(block) = instance_exec(&block)
    end
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [["response", nil, ":odd", "PlatesController#seen"]].freeze
