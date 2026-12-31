# frozen_string_literal: true

# Fog has no signature. Its unresolved name can leave the second overload
# untyped, so a missing declaration for zestify does not rule it out.
module UnresolvedResult
  NAMES = %w[Fog ::Fog Peel::Fog].freeze
  SHADOWED = %w[String Float Symbol].freeze
  CALL = "box.at(given).zestify"
end
