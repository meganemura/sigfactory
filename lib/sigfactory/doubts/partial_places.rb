# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../outside_renders"
require_relative "../trees"

module Sigfactory
  # Where the code of an app may render a partial of a name. The booted app
  # says which templates and controllers name a partial, and says nothing of
  # a render that gets the name in a value, or of the views that the caller
  # in a helper stands for. The places themselves still say which code can
  # bring it about. It is pure: the texts in, the places out. It knows Prism
  # and nothing of files or Rails' answers.
  class PartialPlaces
    # A place in the code, with the class or module and the def around it.
    Place = Data.define(
      :path, #: String
      :owner, #: String?
      :def_node, #: Prism::DefNode?
      :module, #: bool
      :given #: Prism::Node? -- the one value that says what is rendered
    )

    # The calls that render what their arguments name.
    RENDERS = %i[render render_to_string render_to_body render_to_response partial!].to_set.freeze #: Set[Symbol]
    # The options that name a partial.
    NAMES = %w[partial layout spacer_template].to_set.freeze #: Set[String]
    # The options of a render that say nothing of which template runs. Any
    # other option with a value may name one: `template: path` takes a partial
    # by its path and hands it the locals beside it.
    # Rails hands on the text of `file:` as it is.
    APART = %w[locals object collection as cached formats variants handlers assigns status content_type location file].to_set.freeze #: Set[String]
    # The options that say the answer itself, with options of their own.
    PRINTED = %w[json xml html plain body js nothing].to_set.freeze #: Set[String]
    # A template in a string may render a partial, and nobody reads it.
    INSIDE = /render|partial!/ #: Regexp
    # The files whose paths are addresses.
    ROUTES = %r{\Aconfig/routes(?:\.rb\z|/)} #: Regexp
    # The methods that give a view as a value.
    VIEWS = %i[view_context helpers binding itself].to_set.freeze #: Set[Symbol]
    # The methods that give their receiver to a block.
    GIVES_SELF = %i[tap then yield_self].to_set.freeze #: Set[Symbol]

    # The renders that do not say what they render.
    attr_reader :open #: Array[Place]

    # @rbs @named: Hash[String, Array[Place]]
    # @rbs @asked: Array[Place] -- the ones that something other than self runs
    # @rbs @builders: Set[String?] -- the classes of form builders
    # @rbs @lent: Array[Prism::Node?] -- the views given to one that keeps them nowhere
    # @rbs @handed: Set[String?] -- the classes and modules that give self on, and nil for other code that may give a view on

    # @rbs texts: Hash[String, String]
    # @rbs &on_view: (String) -> bool -- whether a view or a controller may have the class or module in it
    #: (Hash[String, String]) { (String) -> bool } -> void
    def initialize(texts, &on_view)
      @named = {}
      @open = []
      @asked = []
      @handed = Set.new
      @lent = [] #: Array[Prism::Node?]
      @builders = Set.new
      texts.sort.each { |path, text| read(Trees.parse(text).value, [], Place.new(path:, owner: nil, def_node: nil, module: false, given: nil)) }
      # A Markdown renderer or a component is asked to `render` too, and runs
      # no template unless it was given a view or a controller.
      @open += @asked.select { @builders.include?(_1.owner) }
      @open |= @asked if @handed.any? { _1.nil? || on_view.call(_1) } || (@asked.any? && texts.each_value.any? { OutsideRenders.hands_on?(_1) })
    end

    # The places that spell the partial's name: each that renders by it, and
    # each path that ends in it, with what they spell as given.
    # @rbs name: String -- with no folder, underscore, or ending
    #: (String) -> Array[Place]
    def named(name) = @named.fetch(name, [])

    # The names of the partials that the arguments of a render spell, nil
    # where one of them does not say its name.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]?
    def self.names(call)
      values = values(call) or return
      values.map { |one| literal(one) or return }.reject(&:empty?).map { name(_1) }
    end

    # The nodes that say what a render renders, or what `partial:` gives any
    # other call, nil where an argument may hold more of them.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]?
    def self.values(call)
      options, others = (call.arguments&.arguments || []).partition { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) }
      renders = RENDERS.include?(call.name)
      values = renders ? others : [] #: Array[Prism::Node]
      return if values.size > 1

      pairs = {} #: Hash[String, Prism::Node]
      options.flat_map(&:compact_child_nodes).each do |one|
        key = one.key if one.is_a?(Prism::AssocNode)
        if one.is_a?(Prism::AssocNode) && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))
          pairs[key.unescaped] = one.value
        elsif renders
          return
        end
      end
      # Beside a page, `layout:` names a layout and no partial.
      partial = pairs.key?("partial") || !call.block.nil?
      pairs.each { |key, value| values += [value] if NAMES.include?(key) && (key == "partial" || (renders && (partial || !literal(value).nil?))) }
      if renders && others.any?
        # Rails takes these ahead of the name in front, and a view would pass
        # them as locals.
        ahead = pairs.key?("locals") ? %w[template layout] : %w[template]
        return if pairs.slice(*ahead).each_value.any? { literal(_1).nil? }
      elsif renders && !pairs.key?("partial")
        inline = pairs["inline"]
        return if inline && literal(inline)&.match?(INSIDE) != false

        values += named_by_value(pairs)
        # Two values that may each name a template hide which one runs.
        return if values.size > 1
      end
      # A collection with no partial of its own asks each record for one.
      values += [pairs.fetch("collection")] if renders && values.empty? && pairs.key?("collection")
      values
    end

    # The values of a render's options that may name a template by its path. A
    # literal path is found by its own text, and a name with no folder is a
    # page's. What a view hands `layout:` gets the locals too.
    # @rbs pairs: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Array[Prism::Node]
    def self.named_by_value(pairs)
      known = APART | NAMES
      known -= ["layout"] if pairs.key?("locals")
      pairs = pairs.slice("template") if pairs.keys.any? { PRINTED.include?(_1) }
      pairs.filter_map { |key, value| value unless known.include?(key) || key == "inline" || literal(value) }
    end

    # What a literal names, "" where that is nothing, and nil for any other
    # node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.literal(node)
      case node
      when Prism::StringNode, Prism::SymbolNode then node.unescaped.scrub
      when Prism::NilNode, Prism::FalseNode, Prism::TrueNode then ""
      end
    end

    # The bare name of a partial's path.
    # @rbs path: String
    #: (String) -> String
    def self.name(path) = path.split("/").last.to_s.delete_prefix("_").sub(/\..*\z/, "")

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
        # Rails gives a form builder the view of its form.
        @builders << nesting.last if (node.is_a?(Prism::ClassNode) && node.superclass&.slice.to_s.end_with?("FormBuilder")) || written.end_with?("FormBuilder")
      when Prism::DefNode
        place = place.with(def_node: node)
        # Rails hands the view to an object that a page renders.
        @handed << nil if node.name == :render_in
      when Prism::StringNode, Prism::SymbolNode
        text = node.unescaped.scrub
        @open << place if text == "render"
        (@named[PartialPlaces.name(text)] ||= []) << place.with(given: node) if text.include?("/") && !place.path.match?(ROUTES)
      when Prism::CallNode
        read_call(node, place)
        @lent << lent(node)
        # `tap { |view| }` names self with no self in the text.
        @handed << place.owner if GIVES_SELF.include?(node.name) && node.block && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        @handed << nil if VIEWS.include?(node.name) && @lent.none? { _1.equal?(node) } && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      when Prism::SelfNode
        @handed << place.owner if @lent.none? { _1.equal?(node) }
      end
      below(node).each { read(_1, nesting, place) }
    end

    # The nodes below one that stand for a value of their own.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def below(node)
      passed = case node
               # A key of a hash that says `render:` is an option of another call.
               when Prism::AssocNode then node.key if node.key.is_a?(Prism::SymbolNode)

               when Prism::CallNode, Prism::DefNode then node.receiver if node.receiver.is_a?(Prism::SelfNode)
               when Prism::SingletonClassNode then node.expression
               end
      node.compact_child_nodes.reject { _1.equal?(passed) }
    end

    # The view that a call gives to a library alone: importmap asks
    # `to_json(resolver: helpers)` for the paths of assets, and Jbuilder's
    # handler writes `JbuilderTemplate.new(self)` at the top of a template.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def lent(call)
      from = call.receiver
      given = call.arguments&.arguments || []
      # `extend self` gives a module its own methods.
      return given.first if call.name == :extend && from.nil?
      return given.first if call.name == :new && from.is_a?(Prism::ConstantReadNode) && from.name == :JbuilderTemplate
      return unless call.name == :to_json && from.is_a?(Prism::CallNode) && from.name == :importmap && from.receiver&.slice == "Rails.application"

      given.flat_map(&:compact_child_nodes).filter_map { _1.value if _1.is_a?(Prism::AssocNode) && _1.key.slice == "resolver:" }.first
    end

    # @rbs call: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> void
    def read_call(call, place)
      values = PartialPlaces.values(call)
      spelled, others = (values || []).partition { PartialPlaces.literal(_1) }
      spelled.each { |one| (@named[PartialPlaces.name(PartialPlaces.literal(one).to_s)] ||= []) << place.with(given: one) }
      return if values && others.empty?

      place = place.with(given: others.fetch(0)) if others.one?
      asked = RENDERS.include?(call.name) && OutsideRenders.on_page?(call, place.def_node&.slice.to_s) == false
      (asked ? @asked : @open) << place
    end
  end
end
