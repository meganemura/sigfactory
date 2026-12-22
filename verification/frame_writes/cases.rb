# frozen_string_literal: true

# Run bin/probe on this file. It enables body inference. Repeat with
# --env SIGFACTORY_COLLECTION_WRITES=1 and, separately, with
# --config 'Sigfactory.types_from_bodies = false' as the default control.
# Each row runs in a fresh Ruby. A write through a binding can replace
# the parameter without another syntactic local-variable assignment.
CASES = [false, true].flat_map do |collection|
  [
    ["control", "", ""],
    ["binding alias", "frame.local_variable_set(:title, 5)", "alias frame binding"],
    ["binding alias_method", "frame.local_variable_set(:title, 5)", "alias_method :frame, :binding"],
    ["captured block", "mutate(proc {})", "def mutate(p) = p.binding.local_variable_set(:title, 5)"]
  ].map do |name, change, helper|
    source = <<~SRC
      class Cart
        def initialize = fill("a")
        #{'def add(x) = @seen << x' if collection}
        def title = @title
        private def fill(title)
          #{'@seen = [1]' if collection}
          #{change}
          @title = title
        end
      end
      class Cart
        #{helper}
      end
    SRC
    ["#{collection ? 'with array' : 'alone'} #{name}", source, "Cart.new.title", "Cart#title"]
  end
end.freeze
