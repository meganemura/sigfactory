# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "../parameters"
require_relative "../results"

module Sigfactory
  # The calls that make a record of the attributes they are given, and a list
  # of records where they are given an Array: `Coupon.create(rows)` gives an
  # Array for an Array, `[]` included. The signatures of a model say the
  # record alone, since most calls give the attributes of one and a list is
  # refused there with the keys it takes. So a value of no known type says
  # nothing of which it is, and what the call gives is no evidence. Pure: the
  # checker's calls and the names of the models in, the calls out. It knows
  # nothing of files, Rails, or Steep.
  module ListedRecords
    # What Active Record defines so on a class, and on a relation or a
    # collection proxy. `new` on a class raises for an Array.
    ON_CLASS = %w[create create! build first_or_create first_or_create! first_or_initialize].to_set.freeze #: Set[String]
    ON_RELATION = (ON_CLASS | %w[new]).freeze #: Set[String]

    # The classes that a model's signature gives its relations.
    RELATION = /::ActiveRecord_\w+\z/ #: Regexp

    # Each call with its place and the reason.
    # @rbs calls: Array[Parameters::Call]
    # @rbs models: Set[String] -- with their leading colons
    #: (Array[Parameters::Call], Set[String]) -> Array[[String, Integer, String]]
    def self.wrong(calls, models)
      calls.filter_map do |call| #$ [String, Integer, String]
        next unless ON_RELATION.include?(call.name) && unknown?(call)
        next unless call.reached.any? { makes?(_1, models) }

        [call.path, call.line, "`#{call.name}` on line #{call.line} gives a list of records where it is given one, and the type of what it is given is not known"]
      end.uniq
    end

    # @rbs reached: String
    # @rbs models: Set[String]
    #: (String, Set[String]) -> bool
    def self.makes?(reached, models)
      owner, mark, name = reached.rpartition(/[.#]/)
      mark == "." ? models.include?(owner) && ON_CLASS.include?(name) : owner.match?(RELATION) && ON_RELATION.include?(name)
    end
    private_class_method :makes?

    # Whether the attributes may be an Array for all the checker says.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.unknown?(call)
      return call.spread != "a keyword splat" unless call.spread.nil?

      node, given = call.arguments.first
      return false if given.nil? || node == "hash"

      Results.arms(given).any? { %w[untyped top].include?(_1) || _1.start_with?("::Array[", "[") }
    end
    private_class_method :unknown?
  end
end
