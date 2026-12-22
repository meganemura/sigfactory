# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Which variables of a class hold an array or a hash that the class made
  # itself, whatever is stored in it later, and which methods the checker may
  # read with such a variable as `::Array[untyped]` or `::Hash[untyped,
  # untyped]`. A store changes what a collection holds and never its class,
  # so its count is an Integer and its elements are untyped.
  # Pure: the defs of one class in, names and defs out. CollectionFlow says
  # which collections change; this file only gives back the methods whose
  # every use of one is on the lists below, so a use that no list names
  # keeps the hold.
  class GrowingCollections
    # The calls on such a collection that give back the collection itself.
    ITSELF = %i[itself tap freeze push append << prepend unshift insert concat replace fill keep_if delete_if map! collect!
                select! filter! reject! sort! sort_by! reverse! rotate! shuffle! clear update merge! store].freeze #: Array[Symbol]

    # Those that give it back where they take a block, and an enumerator
    # where they take none.
    WALKS = %i[each each_index reverse_each each_pair each_key each_value each_with_index each_entry].freeze #: Array[Symbol]

    # The calls that give an element, or a new collection of elements, so
    # untyped or a collection of untyped.
    ELEMENTS = %i[[] at first last dig fetch sample shift pop delete delete_at slice slice! find detect select filter reject
                  sort sort_by uniq compact reverse take take_while drop drop_while dup clone values_at flatten rotate shuffle
                  keys values key min max min_by max_by except].freeze #: Array[Symbol]

    # Those of the above that give a hash's pairs, which RBS types as two
    # elements and no more, so a store into one makes its type wrong.
    PAIRS = %i[first find detect sort sort_by take take_while drop drop_while shift min max min_by max_by uniq].freeze #: Array[Symbol]

    # The calls that give a value nothing can be stored in. They end every
    # chain, since their type reads no element.
    SCALARS = %i[count size length empty? any? none? all? one? include? member? key? has_key? value? has_value? join
                 index find_index rindex ! nil? == !=].freeze #: Array[Symbol]

    # The calls whose block is given elements, or an index, and nothing else.
    GIVES = (WALKS + SCALARS + %i[map collect flat_map collect_concat filter_map select filter reject find detect find_all partition
                                  sort_by min_by max_by sum group_by to_h uniq take_while drop_while each_slice each_cons
                                  delete_if keep_if map! collect! select! filter! reject! sort_by! transform_values
                                  to_set index_by] - %i[join ! nil? == != empty? size length include? member?]).uniq.freeze #: Array[Symbol]

    # The two types a collection keeps, by the literal it starts as.
    ARRAY = "::Array[untyped]" #: String
    HASH = "::Hash[untyped, untyped]" #: String

    # @rbs @methods: Array[Assigned::Def]
    # @rbs @open: Set[String]
    # @rbs @nodes: Hash[Assigned::Def, Array[Prism::Node]]
    # @rbs @changing: Array[Symbol]
    # @rbs @named: Set[String]
    # @rbs @hashes: Set[String]

    # What a related class has to know: the variables that some write here
    # gives another value than a collection it makes, and as `name()` the
    # methods called on self, whose parameters this class fills too.
    attr_reader :others #: Set[String]

    # @rbs methods: Array[Assigned::Def]
    # @rbs foreign: Set[String] -- variables a related class or a module writes otherwise
    # @rbs changing: Array[Symbol] -- the calls that may change their receiver or hand it out
    # @rbs named: Set[String] -- the methods some text names as a value, which anyone may call
    #: (Array[Assigned::Def], changing: Array[Symbol], named: Set[String], ?foreign: Set[String]) -> void
    def initialize(methods, changing:, named:, foreign: Set.new)
      @methods = methods
      @changing = changing
      @named = named
      @nodes = methods.to_h { [_1, below(_1.node)] }
      @open = Set.new
      @hashes = Set.new
      @others = Set.new
      settle(foreign)
    end

    # Whether every use the def makes of the changed collections is one the
    # lists name, so the types the checker gives it hold after any store.
    # @rbs entry: Assigned::Def
    # @rbs unsafe: Set[String] -- the names of changed collections the def uses
    #: (Assigned::Def, Set[String]) -> bool
    def reads_only?(entry, unsafe)
      fn = entry.node.name
      return false unless unsafe.all? { open?(_1) }

      nodes = @nodes.fetch(entry)
      return false if literal_handed_on?(entry, nodes)

      nodes.none? do |node|
        case node
        when Prism::CallNode
          # A store into what a chain made, as `@xs.map { 1 } << "a"`, is one
          # the type of the chain does not know of.
          (@changing.include?(node.name) && kind(fn, node.receiver) == :made) || made_within?(fn, node.arguments) ||
            (node.block.is_a?(Prism::BlockArgumentNode) && made_within?(fn, node.block))
        when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::YieldNode, Prism::SuperNode, Prism::SplatNode
          node.compact_child_nodes.any? { made_within?(fn, _1) }
        when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::CallOrWriteNode,
             Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          kind(fn, node.receiver) == :made
        else false
        end
      end
    end

    # The type of each write that gives an open instance variable a
    # collection, by the write's place. A line that writes one variable an
    # array and a hash settles neither.
    #: () -> Hash[[String, Integer, String], String?]
    def writes
      found = {} #: Hash[[String, Integer, String], String?]
      @nodes.each do |entry, nodes|
        nodes.each do |node|
          next unless node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode)
          next unless @open.include?(node.name.to_s) && (type = literal(node.value))

          place = [entry.path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
          found[place] = found.key?(place) && found[place] != type ? nil : type
        end
      end
      found
    end

    private

    #: (Prism::Node) -> Array[Prism::Node]
    def below(root)
      nodes = [root] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end

    # A name is open when every value it may take is a collection the class
    # makes, an element of one, or another open name. Taken as open first and
    # dropped until nothing changes, so two names that write each other stand.
    # @rbs foreign: Set[String]
    #: (Set[String]) -> void
    def settle(foreign)
      values = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[Symbol, Prism::Node?]]]
      given = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[Symbol, Prism::CallNode]]]
      closed = Set.new #: Set[String]
      @nodes.each do |entry, nodes|
        fn = entry.node.name
        calls = nodes.filter_map { |node| [node.block, node] if node.is_a?(Prism::CallNode) }.to_h #: Hash[Prism::Node?, Prism::CallNode]
        nodes.each do |node|
          case node
          when Prism::LocalVariableWriteNode then values["#{fn}:#{node.name}"] << [fn, node.value]
          when Prism::InstanceVariableWriteNode then values[node.name.to_s] << [fn, node.value]
          when Prism::InstanceVariableOrWriteNode
            # `@xs ||= [1]` gives its value the literal's own type.
            empty?(node.value) ? values[node.name.to_s] << [fn, node.value] : closed << node.name.to_s
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            closed << node.name.to_s
          when Prism::LocalVariableTargetNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode,
               Prism::LocalVariableOperatorWriteNode
            closed << "#{fn}:#{node.name}"
          when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
               Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode, Prism::RestParameterNode,
               Prism::KeywordRestParameterNode, Prism::BlockParameterNode
            # Each block below takes its own plain parameters back out.
            closed << "#{fn}:#{node.name}" if node.name && !plain_block(calls, nodes, node) && !filled_here?(entry, node, foreign)
          when Prism::BlockNode
            next unless (call = calls[node])

            block_names(node).each { given["#{fn}:#{_1}"] << [fn, call] }
          when Prism::LambdaNode
            %i[_1 _2 _3 _4 _5 _6 _7 _8 _9 it].each { closed << "#{fn}:#{_1}" }
          end
        end
        # A binding or a string run in the def may write any local of it.
        next unless nodes.any? { _1.is_a?(Prism::CallNode) && FRAMED.include?(_1.name) }

        nodes.each { closed << "#{fn}:#{_1.name}" if _1.is_a?(Prism::LocalVariableWriteNode) }
      end
      @nodes.each { |entry, nodes| parameters(entry, nodes, foreign, values, closed) }
      @methods.each { values[_1.node.name.to_s].concat(results(_1)) }
      @open = (values.keys | given.keys | @methods.map { _1.node.name.to_s }).to_set - closed - foreign
      loop do
        size = @hashes.size
        values.each { |name, all| @hashes << name if all.any? { |fn, value| hash_in?(fn, value) } }
        given.each { |name, all| @hashes << name if all.any? { |fn, call| hash_in?(fn, call.arguments) || (call.name == :tap && hash_in?(fn, call.receiver)) } }
        break if @hashes.size == size
      end
      loop do
        size = @open.size
        @open.select! do |name|
          values[name].all? { |fn, value| value.nil? || value?(name, fn, value) } && given[name].all? { |fn, call| gives?(fn, call) }
        end
        break if @open.size == size
      end
      @others = ((values.keys.to_set | closed) - @open).select { _1.start_with?("@") }.to_set
      @nodes.each do |entry, nodes|
        nodes.each do |node|
          case node
          when Prism::CallNode then @others << "#{node.name}()" if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          when Prism::SuperNode, Prism::ForwardingSuperNode then @others << "#{entry.node.name}()"
          end
        end
      end
    end

    FRAMED = %i[binding eval instance_eval class_eval module_eval instance_exec send __send__ public_send method public_method].freeze #: Array[Symbol]

    # Whether only calls the class itself writes on self give a parameter
    # its value: a required one of a private method that no text names.
    # @rbs entry: Assigned::Def
    # @rbs param: Prism::Node
    # @rbs foreign: Set[String]
    #: (Assigned::Def, Prism::Node, Set[String]) -> bool
    def filled_here?(entry, param, foreign)
      name = entry.node.name.to_s
      return false unless entry.visibility == :private && entry.node.name != :initialize && !entry.node.receiver
      return false if @named.include?(name) || @named.include?(CollectionFlow::ANY_NAME) || foreign.include?("#{name}()")
      return false if @methods.count { _1.node.name == entry.node.name } != 1

      entry.node.parameters&.requireds&.any? { _1.equal?(param) } || false
    end

    # The values the class's own calls give the parameters above. A call
    # whose arguments do not line up with them closes them all.
    # @rbs entry: Assigned::Def
    # @rbs nodes: Array[Prism::Node]
    # @rbs foreign: Set[String]
    # @rbs values: Hash[String, Array[[Symbol, Prism::Node?]]]
    # @rbs closed: Set[String]
    #: (Assigned::Def, Array[Prism::Node], Set[String], Hash[String, Array[[Symbol, Prism::Node?]]], Set[String]) -> void
    def parameters(entry, nodes, foreign, values, closed)
      nodes.each do |node|
        if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
          entry.node.parameters&.requireds&.each { closed << "#{entry.node.name}:#{_1.name}" if _1.is_a?(Prism::RequiredParameterNode) }
        end
        next unless node.is_a?(Prism::CallNode) && (callee = @methods.find { _1.node.name == node.name })

        required = callee.node.parameters&.requireds&.grep(Prism::RequiredParameterNode) || [] #: Array[Prism::RequiredParameterNode]
        required.select! { filled_here?(callee, _1, foreign) }
        next if required.empty?

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        params = callee.node.parameters
        whole = (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && given.size == required.size && params &&
                params.compact_child_nodes.all?(Prism::RequiredParameterNode) &&
                given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        required.each_with_index do |param, index|
          whole ? values["#{node.name}:#{param.name}"] << [entry.node.name, given[index]] : closed << "#{node.name}:#{param.name}"
        end
      end
    end

    # What a def ends with, and what each return gives.
    # @rbs entry: Assigned::Def
    #: (Assigned::Def) -> Array[[Symbol, Prism::Node?]]
    def results(entry)
      returns = @nodes.fetch(entry).filter_map do |node|
        next unless node.is_a?(Prism::ReturnNode)

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        given.size > 1 ? node : given.first
      end
      [entry.node.body, *returns].map { [entry.node.name, _1] }
    end

    # The values an expression may give, through its branches. One that gives
    # nil or a scalar holds nothing, so it is left out.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def outcomes(node)
      case node
      when nil, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode then []
      when Prism::ParenthesesNode, Prism::ElseNode then outcomes(node.is_a?(Prism::ElseNode) ? node.statements : node.body)
      when Prism::StatementsNode then outcomes(node.body.last)
      when Prism::IfNode then outcomes(node.statements) + outcomes(node.subsequent)
      when Prism::UnlessNode then outcomes(node.statements) + outcomes(node.else_clause)
      when Prism::CaseNode then node.conditions.flat_map { _1.is_a?(Prism::WhenNode) ? outcomes(_1.statements) : [_1] } + outcomes(node.else_clause)
      when Prism::AndNode, Prism::OrNode then outcomes(node.left) + outcomes(node.right)
      when Prism::BeginNode
        rescues = [] #: Array[Prism::RescueNode]
        clause = node.rescue_clause
        while clause
          rescues << clause
          clause = clause.subsequent
        end
        (node.else_clause ? outcomes(node.else_clause) : outcomes(node.statements)) + rescues.flat_map { outcomes(_1.statements) }
      # Each return is read on its own.
      when Prism::ReturnNode then (node.arguments&.arguments&.size || 0) > 1 ? [node] : []
      else [node]
      end
    end

    # Whether a parameter is one that a block's call gives, and not one of a
    # def, a lambda, or a parameter with a default.
    # @rbs calls: Hash[Prism::Node?, Prism::CallNode]
    # @rbs nodes: Array[Prism::Node]
    # @rbs param: Prism::Node
    #: (Hash[Prism::Node?, Prism::CallNode], Array[Prism::Node], Prism::Node) -> bool
    def plain_block(calls, nodes, param)
      return false unless param.is_a?(Prism::RequiredParameterNode)

      nodes.any? { |node| node.is_a?(Prism::BlockNode) && calls.key?(node) && names_in(node.parameters).any? { _1.equal?(param) } }
    end

    # @rbs name: String
    # @rbs fn: Symbol
    # @rbs value: Prism::Node
    #: (String, Symbol, Prism::Node) -> bool
    def value?(name, fn, value)
      # A local keeps the type of its literal, so only an empty one is
      # untyped inside. An instance variable is read by the type written.
      return true if name.start_with?("@") && literal(value)

      outcomes(value).all? { empty?(_1) || %i[itself element scalar].include?(kind(fn, _1)) }
    end

    # Whether the block of a call is given only elements of an open name.
    # @rbs fn: Symbol
    # @rbs call: Prism::CallNode
    #: (Symbol, Prism::CallNode) -> bool
    def gives?(fn, call)
      from = kind(fn, call.receiver)
      return false unless from == :itself || from == :element
      return false if hash_in?(fn, call.receiver) && !splits_pairs?(call)

      GIVES.include?(call.name) || call.name == :tap || (%i[inject reduce].include?(call.name) && !call.arguments) || collects?(call)
    end

    # Whether the block of a call on a hash takes each pair apart, as
    # `|key, value|` does. A block with one name holds the pair itself.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def splits_pairs?(call)
      return true if %i[each_key each_value transform_values tap].include?(call.name)
      return false if %i[each_slice each_cons inject reduce].include?(call.name)

      block = call.block
      params = block.parameters if block.is_a?(Prism::BlockNode)
      return true if params.nil?
      return params.maximum > 1 && !%i[each_with_index each_with_object].include?(call.name) if params.is_a?(Prism::NumberedParametersNode)
      return false unless params.is_a?(Prism::BlockParametersNode)

      requireds = params.parameters&.requireds || [] #: Array[Prism::Node]
      requireds.first.is_a?(Prism::MultiTargetNode) || (requireds.size > 1 && !%i[each_with_index each_with_object].include?(call.name))
    end

    # `each_with_object([])`, whose object is untyped inside as the literal is.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def collects?(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::Node]
      call.name == :each_with_object && arguments.one? && arguments.all? { empty?(_1) }
    end

    # What a chain of calls that starts at an open name gives: the collection
    # itself, an element or a collection of elements, a scalar, or a value the
    # chain made, whose type may say what it holds. nil starts elsewhere.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> Symbol?
    def kind(fn, node)
      case node
      when Prism::LocalVariableReadNode then @open.include?("#{fn}:#{node.name}") ? :itself : nil
      when Prism::ItLocalVariableReadNode then @open.include?("#{fn}:it") ? :itself : nil
      when Prism::InstanceVariableReadNode then @open.include?(node.name.to_s) ? :itself : nil
      when Prism::InstanceVariableOrWriteNode then @open.include?(node.name.to_s) ? :itself : nil
      when Prism::InstanceVariableWriteNode, Prism::LocalVariableWriteNode
        name = node.is_a?(Prism::LocalVariableWriteNode) ? "#{fn}:#{node.name}" : node.name.to_s
        @open.include?(name) && (literal(node.value).nil? || empty?(node.value)) ? :itself : nil
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? kind(fn, body.body.first) : nil
      when Prism::CallNode
        return gives_open?(node) ? :itself : nil if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

        from = kind(fn, node.receiver) or return
        return :scalar if SCALARS.include?(node.name)
        return :made if from == :made
        return from if from == :scalar && !@changing.include?(node.name)
        return from if ITSELF.include?(node.name) || (WALKS.include?(node.name) && node.block)

        return :made if PAIRS.include?(node.name) && hash_in?(fn, node.receiver)

        ELEMENTS.include?(node.name) || (%i[inject reduce].include?(node.name) && !node.arguments) || collects?(node) ? :element : :made
      end
    end

    # Whether an expression names a hash literal, or a name that may hold one.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> bool
    def hash_in?(fn, node)
      return false unless node

      below(node).any? do |part|
        case part
        when Prism::HashNode then true
        when Prism::LocalVariableReadNode then @hashes.include?("#{fn}:#{part.name}")
        when Prism::ItLocalVariableReadNode then @hashes.include?("#{fn}:it")
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableWriteNode then @hashes.include?(part.name.to_s)
        when Prism::CallNode
          (part.receiver.nil? || part.receiver.is_a?(Prism::SelfNode)) && (@hashes.include?(part.name.to_s) || @hashes.include?("@#{part.name}"))
        else false
        end
      end
    end

    # Whether a name CollectionFlow follows is open, a reader that Ruby made
    # for an open variable included.
    # @rbs name: String
    #: (String) -> bool
    def open?(name) = @open.include?(name) || (@open.include?("@#{name}") && @methods.none? { _1.node.name.to_s == name })

    # Whether a call on self gives an open collection back.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def gives_open?(call)
      defined = @methods.any? { _1.node.name == call.name }
      return @open.include?(call.name.to_s) if defined

      !call.arguments && !call.block && @open.include?("@#{call.name}")
    end

    # Whether a part of an argument or an element is a value a chain made:
    # what takes it may store in it by the type the chain gave.
    # @rbs fn: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> bool
    def made_within?(fn, node)
      return false unless node

      case kind(fn, node)
      when :made then true
      when nil then node.compact_child_nodes.any? { made_within?(fn, _1) }
      else false
      end
    end

    # Whether a literal that holds something is more than written down: its
    # value where it stands has the literal's own type, `(@xs = [1]).first`.
    # initialize gives its last value to nobody.
    # @rbs entry: Assigned::Def
    # @rbs nodes: Array[Prism::Node]
    #: (Assigned::Def, Array[Prism::Node]) -> bool
    def literal_handed_on?(entry, nodes)
      filled = nodes.select { _1.is_a?(Prism::InstanceVariableWriteNode) && @open.include?(_1.name.to_s) && !empty?(_1.value) && literal(_1.value) }
      return false if filled.empty?

      dropped = nodes.flat_map { |node| node.is_a?(Prism::StatementsNode) ? node.body[..-2] || [] : [] } #: Array[Prism::Node?]
      body = entry.node.body
      dropped << body.body.last if entry.node.name == :initialize && body.is_a?(Prism::StatementsNode)
      filled.any? { |write| dropped.none? { _1.equal?(write) } }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def literal(node)
      case node
      when Prism::ArrayNode then ARRAY
      when Prism::HashNode then HASH
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def empty?(node) = (node.is_a?(Prism::ArrayNode) || node.is_a?(Prism::HashNode)) && node.elements.empty?

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Array[Symbol]
    def block_names(block)
      params = block.parameters
      return %i[_1 _2 _3 _4 _5 _6 _7 _8 _9] if params.is_a?(Prism::NumberedParametersNode)
      return [:it] if params.is_a?(Prism::ItParametersNode)

      names_in(params).map(&:name)
    end

    # The plain names of a block's parameters, those of `(k, v)` included.
    # @rbs params: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::RequiredParameterNode]
    def names_in(params)
      return [] unless params.is_a?(Prism::BlockParametersNode)

      below(params).filter_map { |node| node if node.is_a?(Prism::RequiredParameterNode) }
    end
  end
end
