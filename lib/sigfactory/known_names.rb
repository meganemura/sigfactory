# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "conversions"
require_relative "outline"

module Sigfactory
  # Writes the names that the texts of an app settle in the places where
  # its code makes methods, for a reader that asks which names a text may
  # define: a constant that holds a list of names, as in
  # `attr_accessor *ATTRIBUTES`, and the parameter of a macro of the app's
  # own, which each of its calls gives by a literal, as `has_markdown :body`
  # does. Pure: texts in, texts out. The texts that come out are for such a
  # search alone: their lines are kept where they can be, and a def that
  # stands under several names is written once for each. It knows Prism and
  # nothing of files or Rails.
  module KnownNames
    # What gives a constant, by itself or as a part of a target.
    WRITES = [
      Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode,
      Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathTargetNode
    ].freeze #: Array[singleton(Prism::Node)]
    # What a text needs to hold for a def in it to make methods by a name it
    # is handed.
    MAKING = /\b(?:#{(Conversions::MAKERS.keys + Conversions::EVALS).join("|")})\b/ #: Regexp

    # The texts by their paths, with the names written in.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.written(texts)
      lists = lists(texts)
      texts = texts.to_h { |path, text| [path, listed(text, lists)] } unless lists.empty?
      macros(texts)
    end

    # The constants that every text which writes one gives a list of
    # literals, by the last part of the name, with the names of all lists.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, Array[String]]
    def self.lists(texts)
      wanted = texts.values.flat_map { _1.scan(/\*\s*(?:[A-Z]\w*::)*([A-Z]\w*)|\b([A-Z]\w*)\.each\b/) }.flatten.compact.uniq
      return {} if wanted.empty?

      named = /\b(?:#{wanted.join("|")})\b/
      found = {} #: Hash[String, Array[String]?]
      each_node(texts.values.grep(named)) do |node|
        # A list that code can reach by its name may grow: `ATTRIBUTES << x`.
        if node.is_a?(Prism::CallNode) && (name = Conversions.constant(node.receiver)) && !%i[each map freeze include? to_set].include?(node.name)
          found[name] = nil
        elsif WRITES.include?(node.class)
          name = (node.is_a?(Prism::ConstantWriteNode) ? node.name : node.slice[/\A[\w:]+/]&.split("::")&.last).to_s
          names = node.is_a?(Prism::ConstantWriteNode) ? literals(node.value) : nil
          found[name] = names && found.fetch(name, []) ? found.fetch(name, []).to_a | names : nil
        end
      end
      found.slice(*wanted).compact
    end
    private_class_method :lists

    # The names that a list of literals holds, or nil for another value.
    #: (Prism::Node) -> Array[String]?
    def self.literals(node)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :freeze && node.receiver
      return unless node.is_a?(Prism::ArrayNode)

      names = node.elements.map { Outline.spelled(_1) }
      names.compact if names.all?
    end
    private_class_method :literals

    # A text with each of the lists in the place of its constant.
    # @rbs text: String
    # @rbs lists: Hash[String, Array[String]]
    #: (String, Hash[String, Array[String]]) -> String
    def self.listed(text, lists)
      return text unless text.match?(/\b(?:#{lists.keys.join("|")})\b/)

      edits = [] #: Array[[Prism::Location, String]]
      each_node([text]) do |node|
        case node
        when Prism::SplatNode
          names = lists[Conversions.constant(node.expression).to_s]
          edits << [node.location, names.empty? ? "*[]" : names.map { ":#{_1.dump}" }.join(", ")] if names
        when Prism::CallNode
          receiver = node.receiver
          names = lists[Conversions.constant(receiver).to_s]
          edits << [receiver.location, "[#{names.map { ":#{_1.dump}" }.join(", ")}]"] if receiver && names && node.name == :each
        end
      end
      edited(text, 0, edits)
    end
    private_class_method :listed

    # The texts, with each def that makes methods by a name its callers give
    # written once for each name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.macros(texts)
      texts.to_h do |path, text|
        next [path, text] unless text.match?(MAKING) && text.match?(/\bdef\b/)

        edits = [] #: Array[[Prism::Location, String]]
        each_node([text]) do |node|
          next unless node.is_a?(Prism::DefNode) && node.slice.match?(MAKING)

          copies = (node.parameters&.requireds || []).each_with_index.filter_map do |parameter, at|
            next unless parameter.is_a?(Prism::RequiredParameterNode)

            names = given(texts, node.name.to_s, at)
            names && under(node, parameter.name, names)
          end
          # Two parameters would need each pair of names.
          edits << [node.location, copies.first] if copies.one?
        end
        [path, edited(text, 0, edits)]
      end
    end
    private_class_method :macros

    # The names that the calls of a method hand to it at a place, or nil
    # where a text may call it in another way or a second def answers it.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    # @rbs at: Integer
    #: (Hash[String, String], String, Integer) -> Array[String]?
    def self.given(texts, name, at)
      defs = 0
      names = [] #: Array[String]
      each_node(texts.values.select { _1.include?(name) || Outline.hides_name?(_1) }) do |node|
        if node.is_a?(Prism::DefNode) && node.name.to_s == name
          defs += 1
        elsif node.is_a?(Prism::CallNode) && node.name.to_s == name
          arguments = (node.arguments&.arguments || []).first(at + 1)
          said = arguments[at] && arguments.none?(Prism::SplatNode) ? Outline.spelled(arguments.fetch(at)) : nil
          return if said.nil?

          names << said
        elsif Outline.spelled(node) == name || (node.is_a?(Prism::StringNode) && node.unescaped.scrub.match?(/\b#{Regexp.escape(name)}\b/))
          return
        elsif node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)
          like = Conversions.pattern(node)
          return if like.match?(/[a-z]{2}/i) && name.match?(/\A#{like}\z/m)
        end
      end
      names.uniq if defs == 1
    end
    private_class_method :given

    # The text of a def for each name in the place of a parameter, or nil
    # where code in it may give the parameter another value.
    # @rbs node: Prism::DefNode
    # @rbs parameter: Symbol
    # @rbs names: Array[String]
    #: (Prism::DefNode, Symbol, Array[String]) -> String?
    def self.under(node, parameter, names)
      text = node.slice
      edits = [] #: Array[[Prism::Location, String?]]
      each_node([node]) do |part|
        case part
        when Prism::LocalVariableReadNode then edits << [part.location, nil] if part.name == parameter
        when Prism::EmbeddedStatementsNode
          only = part.statements&.body || []
          read = only.one? ? only.first : nil
          edits << [part.location, ""] if read.is_a?(Prism::LocalVariableReadNode) && read.name == parameter
        when Prism::CallNode then return if part.name == :binding
        end
        return if Conversions::OTHERS.include?(part.class) && part.location != node.parameters&.location && part.slice.match?(/\b#{parameter}\b/)
      end
      whole = edits.select { _2 }.map(&:first)
      edits.reject! { |place, in_text| in_text.nil? && whole.any? { _1.start_offset <= place.start_offset && place.end_offset <= _1.end_offset } }
      names.map { |name| edited(text, node.location.start_offset, edits.map { |place, in_text| [place, in_text ? name : ":#{name.dump}"] }) }.join("; ")
    end
    private_class_method :under

    # @rbs text: String
    # @rbs from: Integer
    # @rbs edits: Array[[Prism::Location, String]]
    #: (String, Integer, Array[[Prism::Location, String]]) -> String
    def self.edited(text, from, edits)
      return text if edits.empty?

      bytes = text.b
      # An edit inside another one is part of it.
      edits.reject { |place, _| edits.any? { |other, _| !other.equal?(place) && other.start_offset <= place.start_offset && place.end_offset <= other.end_offset } }
           .sort_by { |place, _| -place.start_offset }
           .each { |place, given| bytes[(place.start_offset - from)...(place.end_offset - from)] = given.b }
      bytes.force_encoding(text.encoding)
    end
    private_class_method :edited

    # @rbs roots: Array[String | Prism::Node]
    #: (Array[String | Prism::Node]) { (Prism::Node) -> void } -> void
    def self.each_node(roots)
      roots.each do |root|
        nodes = [root.is_a?(String) ? Prism.parse(root).value : root] #: Array[Prism::Node]
        nodes.each do |node|
          yield node
          nodes.concat(node.compact_child_nodes)
        end
      end
    end
    private_class_method :each_node
  end
end
