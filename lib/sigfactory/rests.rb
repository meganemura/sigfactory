# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # What a def does with its rest and its keyword rest: with each value that
  # a call passes beyond the parameters that have a name. It is pure: a
  # def's tree in, the places that read each value out, or the line of a
  # read that is not followed. It knows Prism and nothing of the checker,
  # files, or Rails.
  #
  # The type written on a rest is the type of each value in it, so a rule
  # about it has to see each value. Ruby makes the list anew for every call,
  # so it holds what the call passed for as long as nothing in the def can
  # change it or give it another name. That is why every read of it has to
  # be one that is listed here: one read of another form, and nothing is
  # known of any value.
  module Rests
    # The places of the two, as Needs names a place. No keyword is spelled so.
    LIST = "*" #: String
    KEYS = "**" #: String
    BOTH = [LIST, KEYS].freeze #: Array[String]

    # The methods of Array that run their block once for every element before
    # they return, and change nothing. `uniq` is none of them, since it skips
    # the block for a list of one.
    EACH = %i[each reverse_each each_entry each_with_index map collect flat_map collect_concat filter_map select filter reject partition group_by sort_by min_by max_by sum].to_set.freeze #: Set[Symbol]

    # Those among them that give the list itself back.
    SAME = %i[each reverse_each each_entry each_with_index].to_set.freeze #: Set[Symbol]

    # Those whose answer holds nothing of an element but what the block gave.
    MADE = (SAME | %i[map collect flat_map collect_concat filter_map sum]).freeze #: Set[Symbol]

    # Questions about the list that ask its elements nothing.
    COUNTS = %i[size length empty? any? none? count].to_set.freeze #: Set[Symbol]

    # What a def does with each value. loops gives, by the call that iterates
    # over the list, the name its block gives the element. asks gives, by
    # the call, a method that Ruby calls on every element there. splats holds
    # the calls that take every value on, and lost the line of the first read
    # of another form, where nothing else counts.
    Uses = Data.define(
      :loops, #: Hash[Prism::CallNode, Symbol]
      :asks, #: Hash[Prism::CallNode, Symbol]
      :splats, #: Hash[Prism::CallNode, bool]
      :lost #: Integer?
    )

    class Uses
      # Whether the def reads the list nowhere.
      #: () -> bool
      def none? = lost.nil? && loops.empty? && asks.empty? && splats.empty?
    end

    # The names of the rest and of the keyword rest of a def, by their
    # places. One with no name goes by its place.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Hash[String, Symbol]
    def self.places(node)
      parameters = node.parameters or return {}
      found = {} #: Hash[String, Symbol]
      rest, others = parameters.rest, parameters.keyword_rest
      found[LIST] = rest.name || :* if rest.is_a?(Prism::RestParameterNode)
      found[KEYS] = others.name || :** if others.is_a?(Prism::KeywordRestParameterNode)
      found.merge!(LIST => :*, KEYS => :**) if others.is_a?(Prism::ForwardingParameterNode)
      found
    end

    # @rbs node: Prism::DefNode
    # @rbs place: String
    #: (Prism::DefNode, String) -> Uses
    def self.uses(node, place)
      Reader.new(node, place, places(node).fetch(place)).uses
    end

    # The parameters of a def that may get a value which a call hands on by a
    # splat, nil where the text does not settle that each value gets to one
    # of them. index is the number of arguments ahead of the splat of a list.
    # @rbs node: Prism::DefNode
    # @rbs place: String
    # @rbs index: Integer
    #: (Prism::DefNode, String, Integer) -> Array[String]?
    def self.landing(node, place, index)
      own = places(node)
      parameters = node.parameters or return nil
      if place == LIST
        return nil unless own.key?(LIST) && parameters.posts.empty?

        # The anonymous rest of `(...)` starts behind the required ones too.
        return parameters.requireds.size + parameters.optionals.size <= index ? [LIST] : nil
      end
      # With no keyword at all, Ruby makes one hash of them, as an argument.
      return nil if parameters.keywords.empty? && !own.key?(KEYS)

      [*parameters.keywords.map { _1.name.to_s }, *(own.key?(KEYS) ? [KEYS] : [])]
    end

    # Whether a call hands every value of the splat on: no argument written
    # behind a keyword splat takes the place of a value in it.
    # @rbs call: Prism::CallNode
    # @rbs place: String
    # @rbs name: Symbol
    #: (Prism::CallNode, String, Symbol) -> bool
    def self.whole?(call, place, name)
      return true if place == LIST

      hash = call.arguments&.arguments&.last
      last = hash.elements.last if hash.is_a?(Prism::KeywordHashNode)
      last.is_a?(Prism::AssocSplatNode) && Reader.names?(last.value, name)
    end

    # How many arguments stand ahead of the splat of a list, nil where
    # another splat makes the number unknown.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Integer?
    def self.ahead(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      splats = arguments.each_index.select { arguments[_1].is_a?(Prism::SplatNode) }
      splats.one? ? splats.first : nil
    end

    # Reads one def for one of the two.
    class Reader
      # Calls that may read a local by its name, or run code with the def's
      # own arguments.
      FRAMES = %i[binding eval instance_eval class_eval module_eval instance_exec local_variable_get local_variables].to_set.freeze #: Set[Symbol]

      # @rbs @node: Prism::DefNode
      # @rbs @place: String
      # @rbs @name: Symbol
      # @rbs @loops: Hash[Prism::CallNode, Symbol]
      # @rbs @asks: Hash[Prism::CallNode, Symbol]
      # @rbs @splats: Hash[Prism::CallNode, bool]
      # @rbs @lost: Integer?

      # Whether a node reads the local. An anonymous splat has no node.
      # @rbs node: Prism::node?
      # @rbs name: Symbol
      #: (Prism::node?, Symbol) -> bool
      def self.names?(node, name)
        node.nil? ? %i[* **].include?(name) : node.is_a?(Prism::LocalVariableReadNode) && node.name == name
      end

      # @rbs node: Prism::DefNode
      # @rbs place: String
      # @rbs name: Symbol
      #: (Prism::DefNode, String, Symbol) -> void
      def initialize(node, place, name)
        @node = node
        @place = place
        @name = name
        loops = {} #: Hash[Prism::CallNode, Symbol]
        asks = {} #: Hash[Prism::CallNode, Symbol]
        splats = {} #: Hash[Prism::CallNode, bool]
        @loops = loops.compare_by_identity
        @asks = asks.compare_by_identity
        @splats = splats.compare_by_identity
        @lost = nil
      end

      #: () -> Uses
      def uses
        read(@node.parameters, false)
        read(@node.body, true)
        Uses.new(loops: @loops, asks: @asks, splats: @splats, lost: @lost)
      end

      private

      # @rbs node: Prism::node?
      # @rbs dropped: bool -- whether nothing in the def takes the value of the node
      #: (Prism::node?, bool) -> void
      def read(node, dropped)
        return if node.nil? || @lost

        case node
        when Prism::DefNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::ForwardingParameterNode then nil
        # What a body ends with goes to the caller, who gets the list when
        # the def is done with it.
        when Prism::StatementsNode then node.body.each_with_index { |each, index| read(each, dropped || index < node.body.size - 1) }
        when Prism::IfNode, Prism::UnlessNode
          read(node.predicate, false)
          (node.compact_child_nodes - [node.predicate]).each { read(_1, dropped) }
        when Prism::ElseNode then read(node.statements, dropped)
        when Prism::CallNode then read_call(node, dropped)
        when Prism::LocalVariableReadNode then lose(node) if node.name == @name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode
          node.name == @name ? lose(node) : read_children(node)
        # Both hand on every argument with no name to see.
        when Prism::ForwardingSuperNode, Prism::ForwardingArgumentsNode then lose(node)
        when Prism::SplatNode then @place == LIST && Reader.names?(node.expression, @name) ? lose(node) : read_children(node)
        when Prism::AssocSplatNode then @place == KEYS && Reader.names?(node.value, @name) ? lose(node) : read_children(node)
        # A block with a local of the name reads another value by it.
        when Prism::BlockNode, Prism::LambdaNode then node.locals.include?(@name) ? lose(node) : read_children(node)
        else read_children(node)
        end
      end

      # @rbs node: Prism::node
      #: (Prism::node) -> void
      def read_children(node) = node.compact_child_nodes.each { read(_1, false) }

      # @rbs node: Prism::node
      #: (Prism::node) -> void
      def lose(node)
        @lost ||= node.location.start_line
      end

      # @rbs node: Prism::CallNode
      # @rbs dropped: bool
      #: (Prism::CallNode, bool) -> void
      def read_call(node, dropped)
        return lose(node) if FRAMES.include?(node.name)

        receiver = node.receiver
        if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == @name
          return lose(node) unless @place == LIST ? asked?(node, dropped) : counted?(node)

          return read(node.block, false)
        end
        read(receiver, false)
        read_arguments(node)
        read(node.block, false)
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> void
      def read_arguments(node)
        (node.arguments&.arguments || []).each do |argument|
          case argument
          when Prism::SplatNode then handed?(LIST, argument.expression) ? @splats[node] = true : read(argument, false)
          when Prism::KeywordHashNode
            argument.elements.each do |each|
              each.is_a?(Prism::AssocSplatNode) && handed?(KEYS, each.value) ? @splats[node] = true : read(each, false)
            end
          else read(argument, false)
          end
        end
      end

      # @rbs place: String
      # @rbs value: Prism::node?
      #: (String, Prism::node?) -> bool
      def handed?(place, value) = @place == place && Reader.names?(value, @name)

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def counted?(node) = COUNTS.include?(node.name) && node.arguments.nil? && node.block.nil? && !node.safe_navigation?

      # Whether a call on the list is one that is followed.
      # @rbs node: Prism::CallNode
      # @rbs dropped: bool
      #: (Prism::CallNode, bool) -> bool
      def asked?(node, dropped)
        return true if counted?(node)
        return false if node.safe_navigation? || !node.arguments.nil?

        block = node.block
        if block.nil? && %i[inspect to_s].include?(node.name)
          @asks[node] = :inspect
          return true
        end
        return false if !EACH.include?(node.name) || (SAME.include?(node.name) && !dropped)

        case block
        when Prism::BlockArgumentNode
          named = block.expression
          return false unless named.is_a?(Prism::SymbolNode) && node.name != :each_with_index

          @asks[node] = named.unescaped.to_sym
        when Prism::BlockNode
          name = element(node.name, block) or return false
          @loops[node] = name
        else return false
        end
        true
      end

      # The name that a block gives the element, whole. `|x, y|` and `|x,|`
      # take an element that is a list apart.
      # @rbs called: Symbol
      # @rbs block: Prism::BlockNode
      #: (Symbol, Prism::BlockNode) -> Symbol?
      def element(called, block)
        given = block.parameters
        case given
        when Prism::NumberedParametersNode then given.maximum == 1 ? :_1 : nil
        when Prism::BlockParametersNode
          parts = given.parameters or return nil
          first = parts.requireds.first
          plain = parts.optionals.empty? && parts.rest.nil? && parts.posts.empty? && parts.keywords.empty? && parts.keyword_rest.nil? && parts.block.nil?
          first.name if plain && first.is_a?(Prism::RequiredParameterNode) && parts.requireds.size <= (called == :each_with_index ? 2 : 1)
        end
      end
    end
  end
end
