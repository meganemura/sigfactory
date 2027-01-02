# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # A rename cannot follow only the typed arm of a branch. Joining with
  # untyped keeps both arms, but may itself change an overload: indexing an
  # array with a range gives an array, while indexing it with an unknown
  # value may pick the overload for an integer. Use neither answer to
  # settle a receiver unless the two readings agree.
  module RenameCalls
    # The two readings of the same file.
    # @rbs usual: Hash[String, untyped]
    # @rbs exact: Hash[String, untyped]
    #: (Hash[String, untyped], Hash[String, untyped]) -> Hash[String, untyped]
    def self.agreed(usual, exact)
      return usual unless usual["status"] == "typed"
      return usual.except("calls").merge("status" => "unread") unless exact["status"] == "typed" && exact["path"] == usual["path"]

      key = ->(call) { place(call) } #: ^(Hash[String, untyped]) -> Array[untyped]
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

    # The calls of a file with what each is once a call on nil is taken to
    # raise (NilCalls), as its `past_nil`, where the file as it is gives it no
    # type: a call on a value that may be nil, and one behind it. The names
    # are the ones that raise, and nil's line of one is no method. It stands
    # beside the plain reading and never in its place, since a rename may put
    # a name there that nil answers, or code may read the name that the
    # exception holds: the rename tool has to ask both, and `raises_on_nil`
    # says for which calls.
    # @rbs file: Hash[String, untyped]
    # @rbs told: Hash[String, untyped] -- the same file with the calls taken so
    # @rbs names: Set[String]
    #: (Hash[String, untyped], Hash[String, untyped], Set[String]) -> Hash[String, untyped]
    def self.past_nil(file, told, names)
      return file unless file["status"] == "typed" && told["status"] == "typed" && told["path"] == file["path"]

      taken = (told["calls"] || []).group_by { place(_1) } #: Hash[Array[untyped], Array[Hash[String, untyped]]]
      plain = file["calls"] || [] #: Array[Hash[String, untyped]]
      file.merge("calls" => plain.map do |call|
        others = taken.fetch(place(call), [])
        next call unless call["kind"] != "typed" && others.one? && (other = others.fetch(0))["kind"] == "typed"

        name = other["method_name"]
        reached = other["method_decls"] || [] #: Array[String]
        raises = names.include?(name) && reached.include?("::NilClass##{name}")
        reached -= ["::NilClass##{name}"] if raises
        next call if reached.empty?

        past = other.reject { |key, _| PLACE.include?(key) }.merge("method_decls" => reached)
        past["raises_on_nil"] = true if raises
        call.merge("past_nil" => past)
      end)
    end

    # What says that two entries are of one call. Match the whole expression,
    # since two calls of a chain may start at the same place.
    PLACE = %w[start end node method_name built].freeze #: Array[String]

    # @rbs call: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[untyped]
    def self.place(call) = PLACE.map { call[_1] }

    # @rbs left: Hash[String, untyped]
    # @rbs right: Hash[String, untyped]
    #: (Hash[String, untyped], Hash[String, untyped]) -> bool
    def self.same?(left, right)
      left["kind"] == right["kind"] && left["receiver_type"] == right["receiver_type"] &&
        Array(left["method_decls"]).sort == Array(right["method_decls"]).sort
    end
  end
end
