# frozen_string_literal: true
# A format that an initializer registers has a method of the app's choice.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/controllers/plates_controller.rb" => <<~SRC,
    class PlatesController < ActionController::Base
      def zed = 1
      def show
        respond_to do |format|
          format.label { @seen = zed }
        end
      end
      def seen = @seen
    end
  SRC
  "config/initializers/odd.rb" => <<~SRC
    class OddRunner
      def zed = :odd
      def run(block) = instance_exec(&block)
    end
    Mime::Type.register "text/label", :label
    AbstractController::Collector.class_eval do
      def label(&run) = custom(Mime[:label]) { OddRunner.new.run(run) }
    end
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [["added", nil, ":odd", "PlatesController#seen"]].freeze
