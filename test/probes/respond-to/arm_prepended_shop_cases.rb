# frozen_string_literal: true
# An initializer puts a module ahead of the collector's own names.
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
    module OddFormats
      def html(&run) = custom(Mime[:html]) { OddRunner.new.run(run) }
    end
    ActionController::MimeResponds::Collector.prepend(OddFormats)
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [["prepended", nil, ":odd", "PlatesController#seen"]].freeze
