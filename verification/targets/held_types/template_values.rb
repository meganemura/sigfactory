# frozen_string_literal: true

# Holds the values that the app's templates give to the types of
# template_places.rb. Rails compiles a template from the Ruby that its handler
# writes; here the handler of a planned template gives the same Ruby with a
# call around each value. A template that the plan did not read, or whose
# expressions are others now, is counted as missing.
require_relative "marks"

module HeldTypes
  module Values
    CODES = PLAN.fetch("templates", {})
    TYPES = PLAN.fetch("values", []).map { _1["shape"] && [_1["shape"]] }
    LATER = { Exception => :never }.freeze

    # Gives back what it is given, whatever it finds.
    def self.[](id, me, value)
      Thread.handle_interrupt(LATER) do
        Tally.put("value #{id}", value, TYPES[id] || [["any"]], me)
      rescue StandardError => e
        Tally.trouble(e)
      end
      value
    end

    Marked = Struct.new(:handler, :path) do
      def call(template, source = template.source)
        code = handler.call(template, source)
        planned, places = CODES[path]
        kept = planned && Marks.moved(planned, places, code, File.read(template.identifier))
        Tally.missing("template #{path}") unless kept
        kept ? Marks.put(code, kept) : code
      end
    end

    # The handler is another one only while Rails writes the method.
    module Compiled
      private

      def compile(...)
        path = identifier.to_s
        return super unless path.start_with?(ROOT) && !path.start_with?("#{ROOT}vendor/")

        own = @handler
        begin
          @handler = Marked.new(own, path.delete_prefix(ROOT))
          super
        ensure
          @handler = own
        end
      end
    end

    def self.hook
      return unless defined?(ActionView::Template) && ActionView::Template.private_method_defined?(:compile) && !(ActionView::Template <= Compiled)

      ActionView::Template.prepend(Compiled)
    end
  end
end

$HELD_VALUES = HeldTypes::Values # rubocop:disable Style/GlobalVars
