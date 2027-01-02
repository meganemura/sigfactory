# frozen_string_literal: true
# The collector's own way to keep an arm is another one.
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
    end
  SRC
  "config/initializers/odd.rb" => <<~SRC
    class OddRunner
      def zed = :odd
      def run(block) = instance_exec(&block)
    end
    ActionController::MimeResponds::Collector.class_eval do
      alias_method :kept_custom, :custom
      def custom(kind, &run) = kept_custom(kind) { OddRunner.new.run(run) }
    end
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [["custom", nil, ":odd", "PlatesController#seen"]].freeze
