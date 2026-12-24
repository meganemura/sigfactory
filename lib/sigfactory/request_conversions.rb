# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"
require_relative "request_values"

module Sigfactory
  # A value of a request that the text converts on the spot, as
  # `params[:page].to_i` does. The value stays untyped (RequestValues says
  # why), but each class it can be of either has Ruby's own `to_i`, which
  # gives an Integer, or has none and raises. So the call has a type where the
  # value has none.
  #
  # The rounds of body inference alone read a method of SIGNATURE in its place
  # (`params.ri_(:page)`), which only they declare, and only on Parameters: a
  # mailer's `params` is a Hash, and the checker gives the call no type there.
  # A check reads the text as it is.
  #
  # Pure: a text in, the conversions in it, or the text with each stand-in, as
  # long as what it stands for, out. The caller says which keys and which
  # conversions hold. It knows Prism and nothing of files, Rails, or Steep.
  module RequestConversions
    # What each conversion gives, whichever class of RequestValues::TYPES the
    # value is of.
    GIVES = { to_i: "::Integer", to_f: "::Float", to_s: "::String" }.freeze #: Hash[Symbol, String]

    # The classes of those values, whose conversions have to be Ruby's own.
    CLASSES = ["String", "Integer", "Float", "TrueClass", "FalseClass", "NilClass", "Array", "ActionController::Parameters", RequestValues::UPLOAD].freeze #: Array[String]

    # What each conversion runs on them: its own name, and method_missing on a
    # class that has none of the name. The text of a Parameters is its hash's.
    #: (Symbol) -> Array[[String, Array[String]]]
    def self.asked(name)
      [[name.to_s, name == :to_s ? CLASSES + %w[Hash ActiveSupport::HashWithIndifferentAccess] : CLASSES], ["method_missing", CLASSES]]
    end

    # The stand-ins of the rounds, for `.to_i` and for `&.to_i`, each short
    # enough to take the place of what it stands for.
    STAND_INS = { to_i: "ri_", to_f: "rf_", to_s: "rs_" }.freeze #: Hash[Symbol, String]
    OR_NIL = { to_i: "ni_", to_f: "nf_", to_s: "ns_" }.freeze #: Hash[Symbol, String]
    SIGNATURE = "class ActionController::Parameters\n#{GIVES.map { |name, type| "  def #{STAND_INS.fetch(name)}: (untyped) -> #{type}\n  def #{OR_NIL.fetch(name)}: (untyped) -> (#{type} | nil)\n" }.join}end\n" #: String

    # What a text holds that has one, for a look that parses nothing.
    LIKELY = /\bparams\[[^\]\n]*\]&?\.(?:#{GIVES.each_key.to_a.join("|")})\b/ #: Regexp
    QUOTED = /\bparams\.(?:(?<some>#{STAND_INS.values.join("|")})\((?<key>[^)\n]*)\) ?|(?<none>#{OR_NIL.values.join("|")})\((?<other>[^)\n]*)\) {0,2})/ #: Regexp

    # A text with a `params` of its own, whose value the checker may know
    # better than this does.
    OWN = /\bdef params\b|\battr_(?:reader|accessor)\b[^\n]*:params\b/ #: Regexp

    # One conversion: its name, the key of the value, and where it stands.
    Found = Data.define(
      :name, #: Symbol
      :key, #: String
      :from, #: Integer
      :text #: String
    )

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.of(text)
      return [] if !text.valid_encoding? || !text.match?(LIKELY) || text.match?(OWN)

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[Found]
      waiting = [result.value] #: Array[Prism::Node]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        found.concat([read(node)].compact) if node.is_a?(Prism::CallNode)
      end
      found
    end

    # The text of the rounds.
    # @rbs text: String
    # @rbs holds: Set[[Symbol, String]] -- each conversion, with the key it holds under
    #: (String, Set[[Symbol, String]]) -> String
    def self.written(text, holds)
      return text if holds.empty?

      found = of(text).select { holds.include?([_1.name, _1.key]) }
      return text if found.empty?

      bytes = text.b
      found.each { |one| bytes[one.from, one.text.bytesize] = one.text.b }
      bytes.force_encoding(text.encoding)
    end

    # A quote from the text of the rounds, as the app wrote it.
    # @rbs quote: String
    #: (String) -> String
    def self.unwritten(quote)
      return quote unless quote.include?("params.")

      quote.gsub(QUOTED) do
        found = Regexp.last_match or next ""
        plain = STAND_INS.key(found[:some].to_s)
        plain ? "params[#{found[:key]}].#{plain}" : "params[#{found[:other]}]&.#{OR_NIL.key(found[:none].to_s)}"
      end
    end

    # The conversion that a method of SIGNATURE stands for.
    # @rbs method: String
    #: (String) -> Symbol?
    def self.named(method) = STAND_INS.key(method) || OR_NIL.key(method)

    # A conversion written on one line with nothing between its parts, so
    # that a quote can be turned back.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Found?
    def self.read(call)
      receiver = call.receiver
      return unless GIVES.key?(call.name) && receiver.is_a?(Prism::CallNode) && receiver.name == :[] && call.arguments.nil? && call.block.nil?

      value = RequestValues.value_of(receiver)
      key = receiver.arguments&.arguments&.first
      return unless value && key && !key.slice.include?(")") && call.slice == "params[#{key.slice}]#{"&" if call.safe_navigation?}.#{call.name}"

      name = (call.safe_navigation? ? OR_NIL : STAND_INS).fetch(call.name)
      Found.new(name: call.name, key: value.key, from: call.location.start_offset, text: "params.#{name}(#{key.slice})".b.ljust(call.slice.bytesize))
    end
    private_class_method :read
  end
end
