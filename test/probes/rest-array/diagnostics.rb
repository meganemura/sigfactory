# frozen_string_literal: true

# The name need no longer hold the array, and the array can gain a method
# before the call. Neither is decided by the overload of listed.
module RestArray
  # Loud can refine Array with def upcase = first.upcase.
  REFINED = <<~RUBY
    class Probe
      using Loud
      def run(ids) = Pair.new.listed(ids).map { |*x| x.upcase }
    end
  RUBY
  BODIES = [
    "|*x, k: (x = x.first)| x.upcase",
    "|*x, k: (x = ids)| x.upcase",
    "|*x, k: (x = x.first), l: 1| x.upcase",
    "|*x| x.define_singleton_method(:upcase) { 1 }; x.upcase"
  ].freeze

  # These may also produce unrelated findings about the method definition,
  # constant or element, independently of the final call on the array.
  OTHER_FINDINGS = [
    "|*x| x.define_singleton_method(:upcase) { first.upcase }; x.upcase",
    "|*x| def x.upcase = 1; x.upcase",
    "|*x| x.extend(Upper); x.upcase"
  ].freeze
end
