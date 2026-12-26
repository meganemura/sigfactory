# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"

module Sigfactory
  # Pure: a type of RBS in, whether the checkers read all of it as `untyped`
  # out, and whether it tells a reader something all the same.
  #
  # `_May_need_title | untyped` says that the code may ask `title` of the
  # value. Steep and scarp refuse no call for it, so every count has to call
  # it untyped: counted as a type, it would raise the share with no value
  # held to anything. It says nothing of how such a type is chosen.
  module OpenType
    # `top | untyped` is not one: both checkers read it as `top`.
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.untyped?(type)
      case type
      when RBS::Types::Bases::Any then true
      when RBS::Types::Optional then untyped?(type.type)
      when RBS::Types::Union then type.types.any? { untyped?(_1) } && type.types.none?(RBS::Types::Bases::Top)
      else false
      end
    end

    # Whether such a type names anything beside `untyped` and nil.
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.hint?(type) = untyped?(type) && names_something?(type)

    # @rbs type: untyped
    #: (untyped) -> bool
    def self.names_something?(type)
      case type
      when RBS::Types::Bases::Any, RBS::Types::Bases::Nil then false
      when RBS::Types::Optional then names_something?(type.type)
      when RBS::Types::Union then type.types.any? { names_something?(_1) }
      else true
      end
    end
    private_class_method :names_something?
  end
end
