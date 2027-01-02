# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # Says whether a text may hand on the builder that Jbuilder gives each of
  # its templates. The handler starts every compiled template with
  # `json ||= JbuilderTemplate.new(self)`, so the class stands in each of them
  # though no one wrote it, and a rule that looks for its name would see every
  # app with one such page. A page that only calls its `json` keeps it from
  # everyone: each method of Jbuilder gives the data it holds, or what the
  # block gives.
  #
  # It follows the builder by its name: `json`, and the parameter of a block
  # that a call hands the builder. It lists the uses that hand nothing on, so
  # any other use counts.
  #
  # Pure: a text in, an answer out. It knows Prism and nothing of files, and
  # of Jbuilder only what its methods yield.
  module HeldBuilders
    BUILDER = :json #: Symbol
    TEMPLATE = /\A(?:::)?JbuilderTemplate\z/ #: Regexp

    # The methods of every object, Jbuilder's own included, that run a block
    # or a name on the builder itself.
    RUNS = %i[instance_eval instance_exec __send__ singleton_method_added].freeze #: Array[Symbol]

    # The calls that hand their block the elements of a list. A key does too,
    # once it has a list beside it: `json.lines(order.lines) { |line| ... }`.
    LISTS = %i[array! call].freeze #: Array[Symbol]

    # What a page may ask of the locals it was given, by a literal name.
    ASKS = %i[[] fetch key? has_key? dig].freeze #: Array[Symbol]

    # The methods that run a text, or give one a frame, where the locals of the
    # page are in sight. With a block alone, the page shows what runs.
    FRAMES = %i[binding eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # The calls that take the name of a method, private ones among them.
    SENDS = %i[send __send__ method instance_method public_send public_method].freeze #: Array[Symbol]

    # What a page has to spell before its builder can leave it.
    SPELLED = /\b(?:json|local_assigns|#{(FRAMES + SENDS).join("|")})\b/ #: Regexp

    # The same in a page whose Ruby nobody has, where `method: :delete` is an
    # option of a link.
    UNREAD = /\b(?:json|local_assigns|#{FRAMES.join("|")})\b|\b(?:#{SENDS.join("|")})\b(?!:)/ #: Regexp

    # Whether a text that is no template gets at the locals of one: through
    # the binding of a block that a page gives it, or by a template that it
    # makes itself, as `render inline: text, type: :jbuilder`.
    # @rbs text: String
    #: (String) -> bool
    def self.reaches?(text)
      return false unless text.scrub.match?(/\bbinding\b|\bjbuilder\b/)

      nodes = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, Prism::Node?]]
      nodes.any? do |node, above|
        nodes.concat(node.compact_child_nodes.map { [_1, node] })
        case node
        when Prism::CallNode then node.name == :binding && !node.receiver.nil?
        when Prism::SymbolNode, Prism::StringNode
          next false if above.is_a?(Prism::AssocNode) && above.key.equal?(node)

          node.unescaped == "binding" || (node.unescaped == "jbuilder" && !loads?(above, nodes))
        else false
        end
      end
    end

    # Whether the arguments are of a line that only loads the gem.
    # @rbs given: Prism::Node?
    # @rbs nodes: Array[[Prism::Node, Prism::Node?]] -- each node with the one above it
    #: (Prism::Node?, Array[[Prism::Node, Prism::Node?]]) -> bool
    def self.loads?(given, nodes)
      call = nodes.find { |node, _| node.equal?(given) }&.last
      call.is_a?(Prism::CallNode) && call.receiver.nil? && %i[gem require].include?(call.name)
    end
    private_class_method :loads?

    # @rbs text: String
    # @rbs page: bool -- whether it is a template, which a render from a Jbuilder template gives a `json`
    #: (String, page: bool) -> bool
    def self.held?(text, page:)
      plain = text.scrub
      return false unless plain.include?("Jbuilder") || (page && plain.match?(SPELLED))

      parsed = Trees.parse(text)
      # A layout yields, which Ruby takes only in a method, as the page is.
      return plain.match?(UNREAD) unless parsed.errors.all? { _1.type == :invalid_yield }

      Reader.new(parsed.value).held?
    end

    # One text, with the names that may hold a builder in it.
    class Reader
      # @rbs @names: Set[Symbol]
      # @rbs @nodes: Array[Prism::Node]
      # @rbs @quiet: Set[Prism::Node]

      # @rbs root: Prism::Node
      #: (Prism::Node) -> void
      def initialize(root)
        @names = Set[BUILDER] #: Set[Symbol]
        @quiet = Set.new.compare_by_identity #: Set[Prism::Node]
        @nodes = [root] #: Array[Prism::Node]
        @nodes.each { @nodes.concat(_1.compact_child_nodes) }
      end

      #: () -> bool
      def held?
        # A name of a block's parameter may hold the builder of a call above
        # it only, so each round follows one block further in.
        loop do
          size = @names.size
          return true if @nodes.any? { |node| node.is_a?(Prism::CallNode) && builder?(node.receiver) && !followed?(node) }
          break if @names.size == size
        end
        @nodes.any? { opens?(_1) } || @nodes.any? { builder?(_1) && !@quiet.include?(_1) }
      end

      private

      # Whether the node reads a name that may hold a builder. A partial has
      # its `json` from the render, so there the name looks like a call.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> bool
      def builder?(node)
        case node
        when Prism::LocalVariableReadNode then @names.include?(node.name)
        when Prism::CallNode then node.variable_call? && @names.include?(node.name)
        when Prism::ParenthesesNode then (body = node.body).is_a?(Prism::StatementsNode) && body.body.size == 1 && builder?(body.body.first)
        else false
        end
      end

      # Whether a call on the builder hands it to nothing but a block's own
      # parameter, which is then followed.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def followed?(call)
        return false if RUNS.include?(call.name)

        @quiet << call.receiver if call.receiver
        block = call.block
        return true if block.nil?
        return false unless block.is_a?(Prism::BlockNode)

        given = block.parameters
        return true if given.nil? || lists?(call)
        return false unless given.is_a?(Prism::BlockParametersNode)

        inner = given.parameters or return true
        return false unless inner.compact_child_nodes.all?(Prism::RequiredParameterNode)

        inner.requireds.each { |each| @names << each.name if each.is_a?(Prism::RequiredParameterNode) }
        true
      end

      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def lists?(call)
        given = call.arguments&.arguments || [] #: Array[Prism::Node]
        # Jbuilder asks for an argument, and `**{}` gives none.
        given = given.reject { |one| one.is_a?(Prism::KeywordHashNode) && one.elements.all?(Prism::AssocSplatNode) }
        return false if given.any?(Prism::SplatNode)
        return true if LISTS.include?(call.name)

        call.name == :set! ? given.size > 1 : !call.name.end_with?("!") && given.any?
      end

      # Whether the node gets at a builder by another way than its name: the
      # class, the binding, or the locals of the page.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def opens?(node)
        case node
        when Prism::LocalVariableOrWriteNode
          made = node.value
          named = made.receiver if made.is_a?(Prism::CallNode) && made.name == :new && own?(made)
          @quiet << named if named && node.name == BUILDER && named.slice.match?(TEMPLATE)
          false
        when Prism::DefinedNode
          @quiet << node.value
          false
        when Prism::ConstantReadNode, Prism::ConstantPathNode then node.name.to_s.include?("Jbuilder") && !@quiet.include?(node)
        when Prism::StringNode, Prism::SymbolNode then (text = node.unescaped.scrub).include?("Jbuilder") || text == "jbuilder" || FRAMES.any? { text == _1.name }
        when Prism::CallNode
          asked = node.receiver
          @quiet << asked if asked && locals?(asked) && ASKS.include?(node.name) && (name = Outline.spelled(node.arguments&.arguments&.first)) && !@names.include?(name.to_sym)
          framed?(node) || (locals?(node) && !@quiet.include?(node))
        when Prism::LocalVariableReadNode then locals?(node) && !@quiet.include?(node)
        else false
        end
      end

      # Whether the call may run a text, or give a frame, in which the
      # builder has its name.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def framed?(call)
        given = call.arguments&.arguments || [] #: Array[Prism::Node]
        return call.name == :binding || given.any? || call.block.is_a?(Prism::BlockArgumentNode) if FRAMES.include?(call.name)

        SENDS.include?(call.name) && given.any? && Outline.spelled(given.first).nil?
      end

      # Whether the handler wrote the call: the page itself is all it takes.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def own?(call) = call.block.nil? && (call.arguments&.arguments || []).then { _1.size == 1 && _1.first.is_a?(Prism::SelfNode) }

      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def locals?(node) = (node.is_a?(Prism::CallNode) && node.receiver.nil? || node.is_a?(Prism::LocalVariableReadNode)) && node.name == :local_assigns
    end
  end
end
