# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require_relative "patched_signatures"

module Sigfactory
  # The calls that a change reaches without touching them: those that stand
  # outside the methods it touches and may now be given a value they were
  # never given before. It is pure: the rows of PatchedSignatures and the
  # calls the checker found in, the places out.
  #
  # Only a result counts. What a parameter takes is worked out from its
  # callers, so a caller never breaks on it, and a call that no longer fits
  # the def is refused by the check. A result that lost a possible value
  # breaks no caller either.
  module ReachedCalls
    # What a method may give now and did not before, as its types, and the
    # places that take it, each as `path:line`.
    Reach = Data.define(
      :owner, #: String
      :name, #: String
      :gains, #: Array[String]
      :places #: Array[String]
    )

    # @rbs rows: Array[PatchedSignatures::Row]
    # @rbs calls: Array[Parameters::Call]
    # @rbs inside: ^(String, Integer) -> bool
    #: (Array[PatchedSignatures::Row], Array[Parameters::Call]) { (String, Integer) -> bool } -> Array[Reach]
    def self.of(rows, calls, &inside)
      reached = Hash.new { |held, key| held[key] = [] } #: Hash[String, Array[Parameters::Call]]
      calls.each { |call| call.reached.each { reached[_1] << call } }
      rows.filter_map do |row|
        gains = gains(row)
        next if gains.empty?

        name = row.name.start_with?("self.") ? "#{row.owner}.#{row.name.delete_prefix("self.")}" : "#{row.owner}##{row.name}"
        places = reached.fetch(name, []).reject { inside.call(_1.path, _1.line) }.map { "#{_1.path}:#{_1.line}" }.uniq
        Reach.new(owner: row.owner, name: row.name, gains:, places:) unless places.empty?
      end
    end

    # The places, one line each with its code, under what each now gets.
    # @rbs reached: Array[Reach]
    #: (Array[Reach]) { (String, Integer) -> String? } -> String
    def self.text(reached)
      blocks = reached.map do |reach|
        lines = reach.places.map do |place|
          path, line = place.split(":")
          code = yield(path.to_s, line.to_i)&.strip
          "- #{place}#{" `#{code}`" if code}"
        end
        ["`#{reach.owner.delete_prefix("::")}#{reach.name.start_with?("self.") ? ".#{reach.name.delete_prefix("self.")}" : "##{reach.name}"}` may now give `#{reach.gains.join("`, `")}`, and these calls outside the change take it:", *lines].join("\n")
      end
      "#{blocks.join("\n\n")}\n"
    end

    # @rbs row: PatchedSignatures::Row
    #: (PatchedSignatures::Row) -> Array[String]
    def self.gains(row)
      before, after = [row.before, row.after].map { results(_1) }
      return [] unless before && after
      # What was not known could be anything before too.
      return [] if before.include?("untyped") || before.include?("void")

      after - before
    end

    # The types a signature may give, each member of a union on its own.
    # @rbs signature: String?
    #: (String?) -> Array[String]?
    def self.results(signature)
      types = signature&.split(": ", 2)&.last or return nil

      members = RBS::Parser.parse_signature("class C\n  def m: #{types}\nend").last.flat_map { |held| (_ = held).members.first.overloads.map { _1.method_type.type.return_type } } #: Array[untyped]
      members.flat_map { split(_1) }.uniq
    end
    private_class_method :results

    # @rbs type: untyped
    #: (untyped) -> Array[String]
    def self.split(type)
      case type
      when RBS::Types::Union then type.types.flat_map { split(_1) }
      when RBS::Types::Optional then [*split(type.type), "nil"]
      when RBS::Types::Bases::Bool then %w[true false]
      else [type.to_s]
      end
    end
    private_class_method :split
  end
end
