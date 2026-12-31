# frozen_string_literal: true

# The second declaration can answer a call on the result, even when
# the declarations in the first file all give Integer.
module CompactOverload
  CALL = "box.at(given).zestify"
  SIDE = <<~RBS
    class::Box
      def at: (::Float) -> ::Float
            | (Symbol) -> untyped
            | ...
    end
  RBS
end
