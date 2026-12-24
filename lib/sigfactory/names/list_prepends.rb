# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"

module Sigfactory
  # Tells Array#prepend and String#prepend from Module#prepend, which has the
  # same name and may put any method of any module ahead of the app's:
  #
  #     orders.to_a.excluding(order).prepend(order)
  #     turbo_stream.prepend(target, partial: "orders/order")
  #
  # Neither mixes anything in. The first receiver is a list: a literal, what
  # one of LISTS gives, or a local that holds nothing else. In the second one
  # argument is a literal that is no module, and Ruby checks every argument
  # before it mixes in the first.
  #
  # The readers that ask what the app may replace all look for the word, so
  # each such call is given to them as `unshift`, Array's own second name for
  # the method, which has as many letters. Where a text of the app may define
  # one of the names, a receiver says nothing and the call stays. A
  # method_missing may take the call and hand on another argument, so with one
  # every call stays too.
  #
  # It is pure: texts in, texts out, each place where it was. It knows Prism
  # and nothing of Steep or files.
  class ListPrepends
    # The methods of Ruby and Active Support that give a list, a hash, or a
    # string on every object that has them, and never a module.
    LISTS = %w[
      to_a to_ary entries map collect flat_map collect_concat filter_map compact compact_blank flatten uniq sort sort_by reverse rotate shuffle excluding without including
      in_order_of split lines chars bytes keys values zip product transpose pluck ids to_s to_str to_sentence strip squish upcase downcase capitalize parameterize underscore
      dasherize humanize titleize
    ].to_set.freeze #: Set[String]

    HINT = /\.\s*prepend\b/ #: Regexp

    # The nodes that give a local a value.
    GIVES = [
      Prism::BlockLocalVariableNode, Prism::BlockParameterNode, Prism::KeywordRestParameterNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
      Prism::LocalVariableOrWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableWriteNode, Prism::OptionalKeywordParameterNode, Prism::OptionalParameterNode,
      Prism::RequiredKeywordParameterNode, Prism::RequiredParameterNode, Prism::RestParameterNode
    ].freeze #: Array[Class]

    # What writes a local without a node that shows its value.
    UNSEEN = /\bbinding\b|\blocal_variable_set\b/ #: Regexp

    # @rbs @texts: Hash[String, String]
    # @rbs @own: Hash[String, bool]

    # Takes every text of the app, since any may define a name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
      @own = {}
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def plain(texts)
      held = texts.select { |_, text| text.valid_encoding? && text.match?(HINT) }
      return texts if held.empty? || own?("prepend") || own?("unshift") || own?("method_missing")

      changed = held.to_h { |path, text| [path, plain_text(text)] }
      changed.all? { |path, text| text.equal?(texts[path]) } ? texts : texts.merge(changed)
    end

    # Every node of the scope that gives the local a value, a parameter of a
    # block of the same name too.
    # @rbs scope: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Node]
    def self.given(scope, name)
      found = [] #: Array[Prism::Node]
      nodes = [scope] #: Array[Prism::Node]
      nodes.each do |node|
        found << node if GIVES.include?(node.class) && (_ = node).name == name
        nodes.concat(node.compact_child_nodes)
      end
      found
    end

    private

    # Whether a text may define a method of the name: a def, or the name
    # spelled in any way but as `&:name`, which calls it.
    # @rbs name: String
    #: (String) -> bool
    def own?(name)
      return @own[name] if @own.key?(name)

      word = "#{Regexp.escape(name)}(?![\w?!=])"
      spelled = /\bdef\s+(?:[\w:]+\s*\.\s*)?#{word}|\balias\s+:?#{word}|(?<![&:\w]):["']?#{word}|["']#{word}["']|%[iIwW]\S[^\]})>]*(?<!\w)#{word}/n
      @own[name] = @texts.any? { |_, text| text.b.match?(spelled) }
    end

    # @rbs text: String
    #: (String) -> String
    def plain_text(text)
      program = Prism.parse(text).value
      places = [] #: Array[Prism::Location]
      nodes = [[program, program]] #: Array[[Prism::Node, Prism::Node]]
      nodes.each do |node, scope|
        scope = node if node.is_a?(Prism::DefNode)
        places << node.message_loc if node.is_a?(Prism::CallNode) && node.message_loc && harmless?(node, scope, text)
        node.compact_child_nodes.each { nodes << [_1, scope] }
      end
      return text if places.empty?

      # The offsets are bytes.
      bytes = text.b
      places.each { bytes[_1.start_offset...(_1.end_offset)] = "unshift" }
      bytes.force_encoding(text.encoding)
    end

    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node
    # @rbs text: String
    #: (Prism::CallNode, Prism::Node, String) -> bool
    def harmless?(call, scope, text)
      receiver = call.receiver
      return false if call.name != :prepend || receiver.nil? || receiver.is_a?(Prism::SelfNode)

      # `prepend(Late, **{})` hands on no hash.
      (call.arguments&.arguments || []).any? { |each| ClosedWorld::NOT_MODULES.any? { each.is_a?(_1) } && !(each.is_a?(Prism::KeywordHashNode) && each.elements.none?(Prism::AssocNode)) } || list?(receiver, scope, text)
    end

    # Whether the value is a list, a hash, or a string.
    # @rbs value: Prism::Node?
    # @rbs scope: Prism::Node -- the def around it, or the file
    # @rbs text: String
    # @rbs within: Array[Symbol] -- the locals on the way
    #: (Prism::Node?, Prism::Node, String, ?Array[Symbol]) -> bool
    def list?(value, scope, text, within = [])
      case value
      when Prism::ArrayNode, Prism::HashNode, Prism::StringNode, Prism::InterpolatedStringNode then true
      when Prism::ParenthesesNode
        body = value.body
        body.is_a?(Prism::StatementsNode) && body.body.one? && list?(body.body.first, scope, text, within)
      when Prism::CallNode
        # `[item].freeze` and `+"text"` give the value itself.
        return list?(value.receiver, scope, text, within) if %i[freeze dup +@ -@].include?(value.name) && value.arguments.nil? && !own?(value.name.name)

        !value.receiver.nil? && LISTS.include?(value.name.name) && !own?(value.name.name) && !breaks?(value.block)
      when Prism::LocalVariableReadNode
        return true if within.include?(value.name)
        return false if text.match?(UNSEEN)

        writes = ListPrepends.given(scope, value.name)
        writes.any? && writes.all? { |write| write.is_a?(Prism::LocalVariableWriteNode) && list?(write.value, scope, text, within + [value.name]) }
      else false
      end
    end

    # Whether a block may end its call with a value of its own, as
    # `orders.map { break Loud }` does.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def breaks?(block)
      nodes = [block].compact #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        node.is_a?(Prism::BreakNode)
      end
    end
  end
end
