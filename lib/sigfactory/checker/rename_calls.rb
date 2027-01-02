# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # A rename cannot follow only the typed arm of a branch. Joining with
  # untyped keeps both arms, but may itself change an overload: indexing an
  # array with a range gives an array, while indexing it with an unknown
  # value may pick the overload for an integer. Use neither answer to
  # settle a receiver unless the two readings agree.
  module RenameCalls
    # The two readings of the same file. Match the whole expression, since
    # two calls of a chain may start at the same place.
    # @rbs usual: Hash[String, untyped]
    # @rbs exact: Hash[String, untyped]
    #: (Hash[String, untyped], Hash[String, untyped]) -> Hash[String, untyped]
    def self.agreed(usual, exact)
      return usual unless usual["status"] == "typed"
      return usual.except("calls").merge("status" => "unread") unless exact["status"] == "typed" && exact["path"] == usual["path"]

      key = ->(call) { call.values_at("start", "end", "node", "method_name", "built") } #: ^(Hash[String, untyped]) -> Array[untyped]
      first = Array(usual["calls"]).group_by(&key)
      other = Array(exact["calls"]).group_by(&key)
      calls = (first.keys | other.keys).flat_map do |at|
        left = first.fetch(at, [])
        right = other.fetch(at, [])
        if left.one? && right.one? && same?(left.fetch(0), right.fetch(0))
          call = left.fetch(0)
          call["return_type"] == right.fetch(0)["return_type"] ? left : [call.merge("return_type" => "untyped")]
        else
          (left.empty? ? right : left).map do |call|
            call.slice("start", "end", "node", "method_name", "built").merge("kind" => "untyped", "receiver_type" => "untyped", "return_type" => "untyped")
          end
        end
      end
      usual.merge("calls" => calls)
    end

    # The calls with nil's part of each left out of what it reaches, where a
    # call of the name raises on nil (NilCalls): no method of nil runs there.
    # @rbs file: Hash[String, untyped]
    # @rbs names: Set[String]
    #: (Hash[String, untyped], Set[String]) -> Hash[String, untyped]
    def self.without_nil(file, names)
      return file if names.empty? || !file["calls"]

      file.merge("calls" => file["calls"].map do |call|
        decls = call["method_decls"]
        names.include?(call["method_name"]) && decls ? call.merge("method_decls" => decls - ["::NilClass##{call["method_name"]}"]) : call
      end)
    end

    # @rbs left: Hash[String, untyped]
    # @rbs right: Hash[String, untyped]
    #: (Hash[String, untyped], Hash[String, untyped]) -> bool
    def self.same?(left, right)
      left["kind"] == right["kind"] && left["receiver_type"] == right["receiver_type"] &&
        Array(left["method_decls"]).sort == Array(right["method_decls"]).sort
    end
  end
end
