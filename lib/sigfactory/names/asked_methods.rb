# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "elsewhere"

module Sigfactory
  # Tells the method object that a text only asks, or calls at once, from one
  # that goes on to a place which may define a method with it:
  #
  #     order.method(name).owner == Order
  #     order.method(name).call(1)
  #
  # The first runs no method by the name, so it is given to the readers under
  # a name that says nothing. The second is what `order.send(name, 1)` is, and
  # is given to them as that. A name written out is read as it stands.
  # Where a text may give `method` or its kin a body that takes a name,
  # nothing changes.
  #
  # The `eval` of a store is told apart too: `redis.eval(SCRIPT, [key])` and
  # `redis.eval(SCRIPT, keys: [key])` hand a list or options where Ruby's own
  # takes a binding or the name of a file, and raises before it runs a word.
  #
  # So is the block of `lambda`, which Ruby gives as `->` does: under a key that
  # names a handler (`rate_limit to: 4, with: lambda { ... }`) it is no name.
  #
  # It is pure: texts in, texts out, each line where it was. It knows Prism
  # and nothing of Steep or files.
  class AskedMethods
    # The calls that give a method object, with the send that runs the same
    # methods; nil for one that gives a method of no object.
    OBJECTS = { method: "send", public_method: "public_send", instance_method: nil, public_instance_method: nil }.freeze #: Hash[Symbol, String?]

    # What a method object says of itself.
    ASKS = %i[owner arity name original_name parameters source_location nil? frozen? inspect to_s hash].freeze #: Array[Symbol]

    HINT = /\b(?:public_)?(?:instance_)?method\b[ (]|\beval\b[ (]|\blambda\b/ #: Regexp

    # What no `eval` of Ruby's takes in the second place.
    NO_BINDING = [Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode].freeze #: Array[singleton(Prism::Node)]

    # The names as a text writes them.
    NAMES = "(?:(?:public_)?(?:instance_)?method|eval)" #: String

    # A text that gives one of the names a body which takes arguments.
    OWN = /\bdef\s+(?:[\w:]+\s*\.\s*)?#{NAMES}\s*[( ]\s*[\w*&]|\balias\s+:?#{NAMES}\b|\b(?:define_method|define_singleton_method|alias_method|delegate|def_delegators?|def_instance_delegators?|instance_delegate|attribute_method\w*)\b[^\n]*["':]#{NAMES}\b(?!:)|\bdef\s+(?:[\w:]+\s*\.\s*)?lambda\b|\balias\s+:?lambda\b|["':]lambda\b(?!:)/ #: Regexp

    # @rbs @own: bool

    # Takes every text of the app, since any may define a name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @own = texts.each_value.any? { |text| text.b.match?(OWN) }
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def plain(texts)
      return texts if @own

      changed = texts.filter_map do |path, text|
        next unless text.valid_encoding? && text.match?(HINT)

        out = plain_text(text)
        [path, out] unless out.equal?(text)
      end
      changed.empty? ? texts : texts.merge(changed.to_h)
    end

    private

    # @rbs text: String
    #: (String) -> String
    def plain_text(text)
      edits = [] #: Array[[Integer, Integer, String]]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        edits.concat(arrow(node)) if node.is_a?(Prism::AssocNode)
        next unless node.is_a?(Prism::CallNode)

        name = node.message_loc
        edits << [name.start_offset, name.end_offset, "____"] if name && node.name == :eval && no_code?(node)
        next unless (made = node.receiver).is_a?(Prism::CallNode) && computed?(made) && (at = made.message_loc)

        if ASKS.include?(node.name) && node.arguments.nil? && node.block.nil? then edits << [at.start_offset, at.end_offset, "_" * made.name.length]
        elsif node.name == :call then edits.concat(sent(node, made))
        end
      end
      return text if edits.empty?

      # The offsets are bytes.
      bytes = text.b
      edits.sort_by { -_1.first }.each { |from, to, words| bytes[from...to] = words }
      bytes.force_encoding(text.encoding)
    end

    # `with: lambda { |error| 1 }` as `with: ->(error) { 1 }`, whose lines
    # stay.
    # @rbs pair: Prism::AssocNode
    #: (Prism::AssocNode) -> Array[[Integer, Integer, String]]
    def arrow(pair)
      key, value = pair.key, pair.value
      return [] unless (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && Elsewhere::HANDLERS.include?(key.unescaped)
      return [] unless value.is_a?(Prism::CallNode) && value.name == :lambda && value.receiver.nil? && value.arguments.nil? && (block = value.block).is_a?(Prism::BlockNode)

      list = block.parameters
      opening = block.opening_loc
      from = value.location.start_offset
      return [[from, opening.start_offset, "-> "]] if list.nil? && opening.start_line == value.location.start_line
      # `_1` and `it` stand in a `->` as they do in a block.
      return [[from, opening.start_offset, "-> "]] if (list.is_a?(Prism::NumberedParametersNode) || list.is_a?(Prism::ItParametersNode)) && opening.start_line == value.location.start_line
      return [] unless list.is_a?(Prism::BlockParametersNode) && list.location.end_line == value.location.start_line

      [[from, list.location.end_offset, "->(#{list.slice.delete_prefix("|").delete_suffix("|")}) #{opening.slice}"]]
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def no_code?(call)
      first, second = call.arguments&.arguments
      return false if first.nil? || second.nil? || first.is_a?(Prism::SplatNode)

      # `**options` with no option in it hands on nothing.
      NO_BINDING.any? { second.is_a?(_1) } && !(second.is_a?(Prism::KeywordHashNode) && second.elements.all? { |each| each.is_a?(Prism::AssocSplatNode) })
    end

    # Whether a call gives the method object of one name that no text writes.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def computed?(call)
      given = call.arguments&.arguments || []
      return false unless OBJECTS.key?(call.name) && call.message_loc && call.opening_loc && call.block.nil? && given.size == 1

      [Prism::SymbolNode, Prism::StringNode, Prism::SplatNode, Prism::KeywordHashNode, Prism::ForwardingArgumentsNode].none? { given.first.is_a?(_1) }
    end

    # `order.method(name).call(1)` as `order.send(name, 1)`, whose lines stay.
    # @rbs call: Prism::CallNode
    # @rbs made: Prism::CallNode
    #: (Prism::CallNode, Prism::CallNode) -> Array[[Integer, Integer, String]]
    def sent(call, made)
      name = OBJECTS[made.name]
      ends = made.closing_loc
      return [] unless name && ends && (at = made.message_loc) && !call.safe_navigation?

      more = !call.arguments.nil? || call.block.is_a?(Prism::BlockArgumentNode)
      # A call with arguments and no parentheses ends where they do.
      opening = call.opening_loc
      return [] if more && opening.nil?

      to = opening ? opening.end_offset : call.message_loc&.end_offset
      return [] unless to

      between = "\n" * call.slice.b[(ends.start_offset - call.location.start_offset)...(to - call.location.start_offset)].to_s.count("\n")
      [[at.start_offset, at.end_offset, name], [ends.start_offset, to, "#{more ? ", " : ""}#{between}#{")" unless opening}"]]
    end
  end
end
