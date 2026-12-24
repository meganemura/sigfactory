# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Where the code of an app may render a partial of a name. The booted app
  # says which views a partial runs in only where each caller's view is
  # known, and one caller in a helper is enough to leave it open. The places
  # themselves still say which code can bring it about. It is pure: the texts
  # in, the places out. It knows Prism and nothing of files or Rails' answers.
  class PartialPlaces
    # A place in the code, with the class or module and the def around it.
    Place = Data.define(
      :path, #: String
      :owner, #: String?
      :def_node, #: Prism::DefNode?
      :module #: bool
    )

    # The calls that render what their arguments name.
    RENDERS = %i[render render_to_string render_to_body render_to_response partial!].to_set.freeze #: Set[Symbol]
    # The options that name a partial.
    NAMES = %w[partial layout spacer_template].to_set.freeze #: Set[String]

    # The files whose paths are addresses.
    ROUTES = %r{\Aconfig/routes(?:\.rb\z|/)} #: Regexp

    # @rbs @named: Hash[String, Array[Place]]
    # @rbs @open: Array[Place]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @named = {}
      @open = []
      texts.sort.each { |path, text| read(Prism.parse(text).value, [], Place.new(path:, owner: nil, def_node: nil, module: false)) }
    end

    # The places that may render a partial of the name: each that renders by
    # it, each path that ends in it, and each render that does not say what it
    # renders.
    # @rbs name: String -- with no folder, underscore, or ending
    #: (String) -> Array[Place]
    def of(name) = (@named.fetch(name, []) + @open).uniq

    private

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs place: Place
    #: (Prism::Node, Array[String], Place) -> void
    def read(node, nesting, place)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        nesting = [*nesting, written.start_with?("::") ? written : "#{nesting.last}::#{written}"]
        place = place.with(owner: nesting.last, def_node: nil, module: node.is_a?(Prism::ModuleNode))
      when Prism::DefNode
        place = place.with(def_node: node)
      when Prism::StringNode, Prism::SymbolNode
        @open << place if node.unescaped == "render"
        name(node.unescaped, place) if node.unescaped.scrub.include?("/") && !place.path.match?(ROUTES)
      when Prism::CallNode
        read_call(node, place)
      end
      children = node.compact_child_nodes
      # A key of a hash that says `render:` is an option of another call.
      children.shift if node.is_a?(Prism::AssocNode) && node.key.is_a?(Prism::SymbolNode)
      children.each { read(_1, nesting, place) }
    end

    # A bare name counts in a call that renders, or beside `partial:`.
    # @rbs call: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> void
    def read_call(call, place)
      options, others = (call.arguments&.arguments || []).partition { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) }
      renders = RENDERS.include?(call.name)
      others = [] unless renders #: Array[Prism::Node]
      open = others.size > 1
      keys = Set.new #: Set[String]
      options.flat_map(&:compact_child_nodes).each do |one|
        key = one.key if one.is_a?(Prism::AssocNode)
        unless one.is_a?(Prism::AssocNode) && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))
          open = true if renders
          next
        end

        keys << key.unescaped
        others += [one.value] if NAMES.include?(key.unescaped) && (renders || key.unescaped == "partial")
      end
      others.each do |one|
        case one
        when Prism::StringNode, Prism::SymbolNode then name(one.unescaped, place)
        when Prism::NilNode, Prism::FalseNode, Prism::TrueNode then next
        else open = true
        end
      end
      # A collection with no partial of its own asks each record for one.
      @open << place if open || (renders && others.empty? && keys.include?("collection"))
    end

    # @rbs text: String
    # @rbs place: Place
    #: (String, Place) -> void
    def name(text, place)
      found = text.scrub.split("/").last.to_s.delete_prefix("_")[/\A[^.]+/]
      (@named[found] ||= []) << place if found
    end
  end
end
