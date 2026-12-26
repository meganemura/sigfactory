# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../assigned"
require_relative "../binding_uses"
require_relative "../names/given_names"
require_relative "../names/written_arguments"
require_relative "../outline"
require_relative "../redefined"
require_relative "../trees"
require_relative "reassigned"
require_relative "collection_flow"
require_relative "written_values"
require_relative "../next_values"

module Sigfactory
  # Pure: the app's Ruby texts in, the defs whose locals code may write
  # with no write in the def's text out, with the lines of the calls and
  # instance variable writes around their reads. The checkers type a local
  # from the writes the def shows, and a Binding writes one by its name:
  # `x = 1; run { }; x` reads as Integer and holds what the method that took
  # the block wrote with `block.binding.local_variable_set(:x, "s")`.
  # Results leaves such a def untyped, and Workspace leaves untyped a value
  # written to an instance variable or passed to a method on one of those
  # lines. It knows Prism and nothing of Steep, files, or Rails.
  #
  # The question is whether any text names a way to a Binding, wherever it
  # stands. Which frame a Binding is of is not asked: a block of the def
  # gives one, a TracePoint gives one of a def with no block, and so does a
  # bare `binding` in a method that a Proc answers. Where a Binding goes is
  # not asked either, since a template engine writes locals through one with
  # no name of a local in the app's text.
  module FrameWrites
    # The nodes whose body is a frame of its own, that no write by name on
    # the def around it reaches.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # The names that lead to a Binding or write through one: as a call, or
    # as a symbol or a string, which a send, a Method, or a Proc may take.
    NAMES = %w[binding local_variable_set set_trace_func add_trace_func].freeze #: Array[String]

    # What a Binding answers and no local changes by, called on it where
    # it is made.
    READS = %i[local_variable_get local_variable_defined? local_variables receiver source_location irb].freeze #: Array[Symbol]

    # The calls that run a string in the frame they stand in.
    EVALS = BindingUses::EVALS #: Array[Symbol]

    # The calls that take the name of the method to call.
    BY_NAME = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).freeze #: Array[Symbol]

    # Every name that a computed one is held back for.
    HELD = (NAMES + EVALS.map(&:to_s)).freeze #: Array[String]

    # The assertions of Active Support that run a string of code.
    HANDED = BindingUses::ASSERTIONS.map(&:to_s).freeze #: Array[String]

    # The writes that also read the local.
    READ_WRITES = [Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # Where the texts may write the locals of a frame. With blocks, the
    # Binding comes from a computed name alone, as in `card.send(name)`: Ruby
    # gives one of the frame that holds the call, or of the block that a Proc
    # was made of, so a def with neither keeps its locals.
    Place = Data.define(
      :label, #: String
      :blocks #: bool
    )

    # What a text holds: the reason for each def, and each memoized helper of
    # RSpec, whose block is a method's body, by its first line, and the lines
    # of the calls and writes around the reads of its locals.
    Found = Data.define(
      :defs, #: Hash[Integer, String]
      :lines #: Set[Integer]
    )

    # The first place where a text of the app may write the locals of any
    # frame, or nil. unread are the texts that Prism refuses, such as a
    # template no handler gave the Ruby of, which are searched for the names.
    #
    # A name the text does not spell may be one of NAMES. One such call
    # reaches a Binding at most, and another one has to write through it,
    # with an argument: the texts count where they hold both. A send whose
    # names every caller of its method shows (GivenNames) spells them.
    # @rbs texts: Hash[String, String]
    # numbers says that every `id` of the app is a number (numbers?).
    # @rbs unread: Array[String]
    # @rbs numbers: bool
    #: (Hash[String, String], ?Array[String], ?numbers: bool) -> Place?
    def self.anywhere(texts, unread = [], numbers: false)
      gives = nil #: String?
      takes = nil #: String?
      hands = unread.any? { _1.include?("TracePoint") } #: bool
      texts.sort.each do |path, text|
        next unless text.match?(MAY)

        result = Trees.of(text)
        unless result.success?
          return Place.new(label: path, blocks: false) if named?(text)

          hands ||= text.include?("TracePoint")
          next
        end
        known = GivenNames.names_in(path, text)
        found, giver, taker = reach(result.value, numbers, known, GivenNames.mails_in(path, text) | joined(path, texts, unread))
        return Place.new(label: "#{path}:#{found}", blocks: false) if found

        hands ||= hands_on?(result.value, known)

        gives ||= "#{path}:#{giver}" if giver
        takes ||= "#{path}:#{taker}" if taker
      end
      return Place.new(label: "a template with no Ruby read of it", blocks: false) if unread.any? { named?(_1) }

      Place.new(label: "#{gives} and #{takes}", blocks: !hands) if gives && takes
    end

    # The sends of a text by `name + "="`, where every caller writes a string
    # for the name: String's own `+` ends what it gives with that text, and
    # none of HELD ends so. The first write by a Binding would come before the
    # local could hold anything else, and none of these calls is that one.
    # @rbs path: String
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    #: (String, Hash[String, String], Array[String]) -> Set[Integer]
    def self.joined(path, texts, unread)
      found = Set.new #: Set[Integer]
      text = texts.fetch(path)
      return found unless text.match?(/\s*["']/)

      root = Trees.of(text).value
      Trees.nodes(root).each do |node|
        next unless node.is_a?(Prism::CallNode) && BY_NAME.include?(node.name) && (sum = node.arguments&.arguments&.first).is_a?(Prism::CallNode) && sum.name == :+

        name = sum.receiver
        tail = sum.arguments&.arguments || []
        last = tail.first
        next unless name.is_a?(Prism::LocalVariableReadNode) && tail.size == 1 && last.is_a?(Prism::StringNode) && HELD.none? { _1.end_with?(last.unescaped) }

        mails = texts.to_h { |file, held| [file, GivenNames.mails_in(file, held)] }
        given = WrittenArguments.of(root, name, texts, mails, blocks: true)
        next if given.nil? || !given.all? { _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::InterpolatedStringNode) }

        found << node.location.start_offset if texts.each_value.none? { plus?(_1, texts) } && Redefined.definitions(texts).none? { computed_plus?(_1) } && unread.none? { |other| other.b.match?(/\b(?:def|alias\w*)\b[^\n]*/n) || other.b.include?(around(root, name)) }
      end
      found
    end

    # Whether a text may give a String another `+`. A def in the body of a
    # class of another name does not, unless a text gives that name a value,
    # which may be String.
    #: (String, Hash[String, String]) -> bool
    def self.plus?(text, texts)
      return false unless text.match?(/\b(?:def|alias)\s*(?:\S+\.)?:?\+|:\+|["']\+["']/)

      nodes = Trees.nodes(Trees.of(text).value)
      nodes.any? do |node|
        case node
        when Prism::DefNode then node.name == :+ && !elsewhere?(node, nodes, texts)
        when Prism::AliasMethodNode then node.new_name.then { _1.is_a?(Prism::SymbolNode) && _1.unescaped == "+" }
        when Prism::CallNode then PLUS.include?(node.name) && (node.arguments&.arguments || []).any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped == "+" }
        else false
        end
      end
    end

    # Whether a definition by a computed name may put a `+` on a String.
    #: (Redefined::Definition) -> bool
    def self.computed_plus?(each)
      return false if each.singleton == true || each.names&.none?(Regexp)

      each.label != Redefined::COMPUTED_LOAD && (each.owners.nil? || each.owners.any? { |owner| [Redefined::ANY, "String", "Comparable", "Object", "Kernel", "BasicObject"].include?(owner.delete_prefix("::")) })
    end

    # Whether a def is one of a class that no String is an object of.
    #: (Prism::DefNode, Array[Prism::Node], Hash[String, String]) -> bool
    def self.elsewhere?(method, nodes, texts)
      at = method.location.start_offset
      around = nodes.select { |node| BODIES.any? { node.is_a?(_1) } && node.location.start_offset < at && at < node.location.end_offset }.max_by { _1.location.start_offset }
      return false unless around.is_a?(Prism::ClassNode) && method.receiver.nil?

      name = around.name.to_s
      !%w[String Object BasicObject].include?(name) && texts.each_value.none? { _1.match?(/\b#{name}\s*(?:[|&]{2})?=(?![=~])|const_set/) }
    end

    # What may give the defs in it another owner.
    BODIES = [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode, Prism::BlockNode, Prism::LambdaNode].freeze #: Array[Class]

    # The calls that give an object a method of a name they are handed.
    PLUS = %i[define_method define_singleton_method alias_method send __send__ public_send delegate def_delegator def_delegators receive stub stubs expects].freeze #: Array[Symbol]

    # The name of the def around a read.
    #: (Prism::Node, Prism::Node) -> String
    def self.around(root, read)
      at = read.location.start_offset
      Trees.nodes(root).filter_map { _1 if _1.is_a?(Prism::DefNode) && _1.location.start_offset < at && at < _1.location.end_offset }.max_by { _1.location.start_offset }&.name.to_s.b
    end

    SENDERS = %i[send __send__ public_send].freeze #: Array[Symbol]

    # Whether a text may have a Binding made of a frame that holds no block
    # and no computed name: by a TracePoint, or by a second name of
    # Kernel#binding, which gives the frame that calls it.
    # @rbs tree: Prism::Node
    # @rbs known: Hash[Integer, Array[String]]
    #: (Prism::Node, Hash[Integer, Array[String]]) -> bool
    def self.hands_on?(tree, known)
      held = got = false #: bool
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        return true if (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.name == :TracePoint
        next unless node.is_a?(Prism::CallNode)

        args = node.arguments&.arguments || []
        case node.name
        when :alias_method then return true if args.any?(Prism::SplatNode) || computed?(args[1], known)
        # Either by a send or a method object, whose arguments no text shows here.
        when :send, :__send__, :public_send, :method, :public_method, :singleton_method, :instance_method, :public_instance_method
          first = args.first
          got = true unless SENDERS.include?(node.name)
          return true if (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && %w[alias_method define_method define_singleton_method].include?(first.unescaped)
        when :define_method, :define_singleton_method
          body = args[1] || (block = node.block).is_a?(Prism::BlockArgumentNode) && block.expression
          held = true if body.is_a?(Prism::LocalVariableReadNode)
          return true if args.any?(Prism::SplatNode) || (body && !body.is_a?(Prism::LambdaNode) && !body.is_a?(Prism::LocalVariableReadNode))
        end
      end
      # A local that is made a method may hold a method object of the text.
      held && got
    end

    # Whether a text may put an id into the code of an assertion.
    #: (String) -> bool
    def self.puts_id?(text) = text.include?(".id}") && BindingUses::ASSERTIONS.any? { text.include?(_1.to_s) }

    # A text with none of these has no call or name that counts.
    MAY = /#{(%w[Binding TracePoint alias_method define_method define_singleton_method] + BindingUses::ASSERTIONS.map(&:to_s) + NAMES + EVALS.map(&:to_s) + BY_NAME.map(&:to_s)).uniq.map { Regexp.escape(_1) }.join("|")}/ #: Regexp

    # Whether a text no one parsed names a way to a Binding: the word after
    # a dot or a colon, or as a string, as a call or a name of it stands.
    #: (String) -> bool
    def self.named?(text) = text.match?(/\b(?:local_variable_set|(?:set|add)_trace_func)\b|[.:"'(]binding\b/)

    # The lines of the first name of a tree that leads to a Binding, of the
    # first call that may give one by a computed name, and of the first that
    # may write through one.
    # @rbs tree: Prism::Node
    # @rbs numbers: bool
    # @rbs known: Hash[Integer, Array[String]]
    # @rbs mails: Set[Integer] -- the calls that GivenNames.mails_in gives: such a call hands the record on, which Kernel#binding takes none of and a write by name takes for no name
    #: (Prism::Node, bool, ?Hash[Integer, Array[String]], ?Set[Integer]) -> [Integer?, Integer?, Integer?]
    def self.reach(tree, numbers, known = {}, mails = Set.new)
      gives = nil #: Integer?
      takes = nil #: Integer?
      harmless = Set.new #: Set[Prism::Node]
      queue = [tree] #: Array[Prism::Node]
      while (node = queue.shift)
        line = node.location.start_line
        case node
        when Prism::SymbolNode, Prism::StringNode
          return [line, nil, nil] if names?(node.unescaped)
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          return [line, nil, nil] if node.name == :Binding
        when Prism::DefNode
          # An assertion of the app's own may hand Active Support's another string.
          return [line, nil, nil] if HANDED.include?(node.name.to_s) && node.breadth_first_search { _1.is_a?(Prism::SuperNode) }
        when Prism::CallNode
          receiver = node.receiver
          harmless << receiver if receiver && READS.include?(node.name)
          args = node.arguments&.arguments || []
          return [line, nil, nil] if NAMES.include?(node.name.to_s) && !(node.name == :binding && (harmless.include?(node) || !args.empty?))

          # On a Proc, a string that asks for its binding gives the frame of its block.
          return [line, nil, nil] if EVALS.include?(node.name) && args.first&.slice&.match?(/\bbinding\b/)

          # The first argument is the code; what follows says the difference.
          return [line, nil, nil] if asserts?(node) && !own_frame?(node, numbers)

          return [line, nil, nil] if BY_NAME.include?(node.name) && maybe_asserts?(args, known)

          if BY_NAME.include?(node.name) && computed?(args.first, known) && !mails.include?(node.location.start_offset)
            # Keywords make one Hash, which is no name, no code, and no Proc.
            more = args.drop(1).any? { !_1.is_a?(Prism::KeywordHashNode) } || args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
            # A method object takes its arguments later.
            object = ClosedWorld::METHOD_OBJECTS.include?(node.name)
            gives ||= line if object || args.drop(1).none? { ![Prism::KeywordHashNode, Prism::SplatNode, Prism::ForwardingArgumentsNode].include?(_1.class) }
            takes ||= line if object || more
          end
        end
        queue.concat(node.compact_child_nodes)
      end
      [nil, gives, takes]
    end

    # Whether one of Active Support's assertions gets a string that may write
    # a local.
    #: (Prism::CallNode) -> bool
    def self.asserts?(node)
      code = node.arguments&.arguments&.first
      BindingUses::ASSERTIONS.include?(node.name) && !code.nil? && BindingUses.writes?(code)
    end

    # Whether a send by a computed name passes on a string that writes a
    # local: the name may be an assertion's.
    # @rbs args: Array[Prism::Node]
    # @rbs known: Hash[Integer, Array[String]]
    #: (Array[Prism::Node], Hash[Integer, Array[String]]) -> bool
    def self.maybe_asserts?(args, known)
      name, code, = args
      return false if name.nil? || name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)
      return false unless code&.breadth_first_search { _1.is_a?(Prism::StringNode) && BindingUses.writes?(_1) }

      names = known[name.location.start_offset] if name.is_a?(Prism::LocalVariableReadNode)
      names ? names.any? { HANDED.include?(_1) } : !Assigned::Code.affixed?(name, HANDED)
    end

    # Whether that string runs in a frame of the text that holds the call,
    # and nothing in it can reach another: the assertion runs it in the
    # frame of its block, which is written out here. What is put into the
    # string is code too, and a String there may ask any Proc for its
    # binding, so each part has to be a number or a literal.
    # @rbs node: Prism::CallNode
    # @rbs numbers: bool
    #: (Prism::CallNode, bool) -> bool
    def self.own_frame?(node, numbers)
      node.block.is_a?(Prism::BlockNode) && strings(node.arguments&.arguments&.first).all? do |code|
        next true unless BindingUses.writes?(code)
        next false unless code.is_a?(Prism::InterpolatedStringNode)

        # The code as it runs, with 1 for each number: an escape or a line
        # break inside the literal can hide a name from the text. The id of a
        # record that is not saved is nil, and puts nothing there: then the
        # text on its two sides may join to a name.
        written = code.parts.map do |part|
          next [part.unescaped] if part.is_a?(Prism::StringNode)

          body = part.statements&.body if part.is_a?(Prism::EmbeddedStatementsNode)
          (body&.first.is_a?(Prism::IntegerNode) ? ["1"] : ["1", ""]) if number?(body, numbers)
        end
        given = written.compact
        next false if given.size < written.size || given.count { _1.size > 1 } > MOST_IDS

        texts = [""]
        given.each { |part| texts = texts.flat_map { |text| part.map { "#{text}#{_1}" } } }
        first, *others = texts.map { Trees.of(_1) }
        # A text that does not parse without an id raises and runs nothing.
        first&.success? && [first, *others.select(&:success?)].all? { reach(_1.value, false).none? }
      end
    end

    # A string with more ids than this is not read: each doubles its texts.
    MOST_IDS = 6 #: Integer

    # Whether what one `#{}` holds is a number: an Integer written there, or
    # the id of something where every id of the app is one.
    # @rbs body: Array[Prism::Node]?
    # @rbs numbers: bool
    #: (Array[Prism::Node]?, bool) -> bool
    def self.number?(body, numbers)
      return false unless body && body.size == 1

      value = body[0]
      value.is_a?(Prism::IntegerNode) || (numbers && value.is_a?(Prism::CallNode) && value.name == :id && !value.receiver.nil? && value.arguments.nil? && value.block.nil?)
    end

    # The types of a key that casts whatever it is given to an Integer.
    INTEGERS = %w[ActiveModel::Type::Integer ActiveModel::Type::BigInteger ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer].freeze #: Array[String]
    # The calls that give an object an `id` with no def of it.
    MEMBERS = %w[Struct.new Data.define OpenStruct.new].freeze #: Array[String]
    # And the calls of the test libraries that give one its answers.
    ANSWERS = %i[stub stubs double instance_double class_double object_double spy instance_spy class_spy object_spy receive receive_messages receive_message_chain expects mock].freeze #: Array[Symbol]

    # A text with none of these gives no object an `id` but by a def.
    MAKES = /Struct|Data|define|def |attr|alias|#{ANSWERS.join("|")}/ #: Regexp
    # What a text no one parsed, as a template or a file of words, holds
    # where it may give an object an `id`.
    DEFINES = /(?:Struct\.new|Data\.define)\b|\bdef\s+(?:[\w:]+\.)?(?:id|method_missing)\b|\b(?:attr_\w+|define_\w*method|alias_method)\b|\balias\s+:?id\b/ #: Regexp

    # Whether every `id` that the texts may call gives a number: each
    # model's key is an integer, no text defines the name or may define one
    # it does not spell, and none hands it to a call that makes members or
    # answers for a test.
    # @rbs texts: Hash[String, String]
    # @rbs models: Array[Facts::Model]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs unread: Array[String]
    #: (Hash[String, String], Array[Facts::Model], Array[Redefined::Definition], ?Array[String]) -> bool
    def self.numbers?(texts, models, definitions, unread = [])
      return false if models.empty?
      return false unless models.all? { |model| model.primary_key.nil? || model.attributes.any? { _1.name == model.primary_key && INTEGERS.include?(_1.type) } }
      return false if definitions.any? { |definition| definition.names.nil? || definition.names.any? { _1.nil? || %w[id method_missing].include?(_1.to_s) || (_1.is_a?(Regexp) && _1.match?("id")) } }

      return false if unread.any? { _1.match?(DEFINES) }

      texts.none? do |_, text|
        next false unless text.match?(MAKES)

        result = Trees.of(text)
        next text.match?(DEFINES) unless result.success?

        !!result.value.breadth_first_search { |node| node.is_a?(Prism::CallNode) && gives_id?(node) }
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.gives_id?(node)
      made = MEMBERS.include?("#{node.receiver&.slice&.delete_prefix("::")}.#{node.name}")
      return false unless made || ANSWERS.include?(node.name)

      # Only what stands in the call itself is a name it gives: an "id"
      # inside a value is a key of that value. A list or a name the text
      # does not write out may hold it.
      (node.arguments&.arguments || []).each_with_index.any? do |argument, index|
        case argument
        when Prism::SymbolNode, Prism::StringNode then argument.unescaped.split(".").include?("id")
        when Prism::HashNode, Prism::KeywordHashNode
          argument.elements.any? { |pair| !pair.is_a?(Prism::AssocNode) || !(key = pair.key).is_a?(Prism::SymbolNode) && !key.is_a?(Prism::StringNode) || key.unescaped == "id" }
        when Prism::ConstantReadNode, Prism::ConstantPathNode then false
        when Prism::SplatNode, Prism::ForwardingArgumentsNode then true
        else made || index.zero?
        end
      end
    end

    # The strings of code an assertion's first argument holds.
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.strings(node)
      case node
      when nil then []
      when Prism::ArrayNode then node.elements.flat_map { strings(_1) }
      when Prism::HashNode, Prism::KeywordHashNode then node.elements.map { _1.is_a?(Prism::AssocNode) ? _1.key : _1 }
      else [node]
      end
    end

    # Whether a symbol or a string is one of the names, or that of an
    # assertion that a send, a method object, or an alias takes with a string of
    # code the text does not show beside it, or holds code that calls one. Prose with the word, as "key binding", does not count.
    #: (String) -> bool
    def self.names?(value)
      HELD.include?(value) || HANDED.include?(value) || (value.valid_encoding? && value.match?(/\b(?:local_variable_set|(?:set|add)_trace_func)\b|[.:]binding\b/))
    end

    # Whether a name is one the text does not spell, that one of HELD may be.
    # Known are the names that a local holds, by the offset of its read.
    # @rbs name: Prism::Node?
    # @rbs known: Hash[Integer, Array[String]]
    #: (Prism::Node?, ?Hash[Integer, Array[String]]) -> bool
    def self.computed?(name, known = {})
      return false if name.nil? || name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

      names = known[name.location.start_offset] if name && GivenNames.read?(name)
      names ? names.any? { HELD.include?(_1) } : !Assigned::Code.affixed?(name, HELD)
    end

    # A bound method can be called later in the expression, including
    # through a variable or a block supplied to another call.
    LIST_DISPATCH = (SENDERS + %i[method public_method]).freeze #: Array[Symbol]

    # Active Support runs an assertion string in the binding of its block.
    # A bare name in the string can be a local of that frame even though
    # Prism sees a call when it parses the string on its own.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Set[String]
    def self.changed_lists(call)
      names = Set.new #: Set[String]
      strings(call.arguments&.arguments&.first).each do |code|
        next unless code.is_a?(Prism::StringNode)

        tree = Trees.parse(code.unescaped)
        next unless tree.success?

        yielding = [] #: Array[[Prism::BlockNode | Prism::BlockArgumentNode, Prism::CallNode]]
        nodes = [tree.value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::InstanceVariableWriteNode then names << node.name.to_s
          when Prism::CallNode
            block = node.block
            yielding << [block, node] if block
            on = WrittenValues.unwrapped(node.receiver)
            next unless on

            method = node.name
            if LIST_DISPATCH.include?(method)
              (node.arguments&.arguments || []).each do |argument|
                sent = CollectionFlow.literal_name(argument)
                break unless sent

                method = sent
                break unless LIST_DISPATCH.include?(method)
              end
            end
            # An unresolved send can also name a mutator.
            next unless LIST_DISPATCH.include?(method) || CollectionFlow::MUTATORS.include?(method)

            # The receiver can be a branch, or a call that hands back
            # its receiver or an argument. Any list the expression
            # reads could be the one changed, even through a bound method.
            list_reads(on, names)
          end
        end
        # A block argument may be the receiver, an element of it or
        # one of the arguments. Follow nested blocks inside out.
        yielding.reverse_each do |block, source|
          if block.is_a?(Prism::BlockArgumentNode)
            # A proc may be built elsewhere in the expression, so its
            # parameter need not belong to the call that yields to it.
            sent = CollectionFlow.literal_name(block.expression)
            next unless sent ? CollectionFlow::MUTATORS.include?(sent) : !names.empty?
          else
            next unless block.locals.any? { names.include?(_1.to_s) } || (block.parameters.is_a?(Prism::ItParametersNode) && names.include?("it"))
          end

          list_reads(source.receiver, names)
          list_reads(source.arguments, names)
        end
      end
      names
    end

    #: (Prism::Node?, Set[String]) -> void
    def self.list_reads(node, names)
      return unless node

      Trees.nodes(node).each do |read|
        case read
        when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then names << read.name.to_s
        when Prism::ItLocalVariableReadNode then names << "it"
        when Prism::CallNode
          names << read.name.to_s if read.receiver.nil? && read.arguments.nil?
        end
      end
    end

    # @rbs body: Prism::Node
    # @rbs lines: Set[Integer]
    #: (Prism::Node, Set[Integer]) -> Integer?
    def self.changed_read(body, lines)
      writes = {} #: Hash[String, Prism::CallNode]
      nodes = [body] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes.reject { |child| SCOPES.any? { child.is_a?(_1) } })
        next unless node.is_a?(Prism::CallNode) && BindingUses::ASSERTIONS.include?(node.name)

        changed_lists(node).each { |name| writes[name] ||= node }
      end
      return if writes.empty?

      nodes.each do |node|
        next unless node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::InstanceVariableReadNode)

        call = writes[node.name.to_s]
        next unless call && node.location.start_offset > call.location.start_offset

        NextValues.carriers(body, body, lines)
        return call.location.start_line
      end
      nil
    end

    # The defs of a text whose locals may be written so: each one that reads
    # a local where place says that any frame may be, or where an assertion of
    # the text runs a string in a frame of the text, and otherwise each one
    # that runs a string in its own frame.
    # @rbs text: String
    # @rbs place: (Place | String)?
    # @rbs known: Hash[Integer, Array[String]]
    #: (String, (Place | String)?, ?Hash[Integer, Array[String]]) -> Found
    def self.scan(text, place, known = {})
      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      found = Found.new(defs:, lines:)
      return found unless place || text.match?(MAY)

      result = Trees.of(text)
      return found unless result.success?

      assertions = BindingUses::ASSERTIONS.any? { text.include?(_1.to_s) }
      own = result.value.breadth_first_search { |node| node.is_a?(Prism::CallNode) && asserts?(node) }&.location&.start_line
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        # A test's block is no def, and what it passes on is a call all the same.
        if own && (node.is_a?(Prism::ProgramNode) || SCOPES.any? { node.is_a?(_1) })
          around = [] #: Array[Integer]
          reads(node, [], around)
          lines.merge(around)
        end
        body = body_of(node)
        next unless body

        if assertions && (changed = changed_read(body, lines))
          defs[node.location.start_line] = "an assertion string at line #{changed} can change a value the method reads"
        end
        by_place = place.is_a?(Place) ? (place.label unless place.blocks && !gives_frame?(body, known)) : place
        at = by_place || own || runs_string(body, known)
        next unless at

        around = [] #: Array[Integer]
        next unless reads(body, [], around)

        line = node.location.start_line
        defs[line] = "a local of the method at line #{line} may be written by its name (#{at.is_a?(Integer) ? "a string or a computed name at line #{at}" : at}), which the checker does not see"
        lines.merge(around)
      end
      found
    end

    # The def, or the block RSpec makes a method of, that a node opens.
    #: (Prism::Node) -> (Prism::DefNode | Prism::BlockNode)?
    def self.body_of(node)
      return node if node.is_a?(Prism::DefNode)
      return unless node.is_a?(Prism::CallNode) && Outline::MEMOIZED.include?(node.name.to_s)

      block = node.block
      block if block.is_a?(Prism::BlockNode)
    end

    # Whether a Binding of the frame of a def may come from a computed name
    # there or from a Proc: the def holds such a call, or a block. A `for`
    # and an `END` are blocks to Ruby, and a string of code that runs there
    # may hold one.
    # @rbs body: Prism::DefNode | Prism::BlockNode
    # @rbs known: Hash[Integer, Array[String]]
    #: (Prism::DefNode | Prism::BlockNode, Hash[Integer, Array[String]]) -> bool
    def self.gives_frame?(body, known)
      return true if body.is_a?(Prism::BlockNode)

      queue = body.compact_child_nodes.dup #: Array[Prism::Node]
      while (node = queue.shift)
        next if SCOPES.any? { node.is_a?(_1) }
        return true if [Prism::BlockNode, Prism::LambdaNode, Prism::ForNode, Prism::PostExecutionNode].any? { node.is_a?(_1) }
        if node.is_a?(Prism::CallNode) && (first = node.arguments&.arguments&.first)
          return true if EVALS.include?(node.name)
          return true if BY_NAME.include?(node.name) && computed?(first, known)
        end

        queue.concat(node.compact_child_nodes)
      end
      false
    end

    # The line of the first call in a def or a block that runs a string there
    # which may write a local, or that may run one by a computed name.
    # @rbs body: Prism::Node
    # @rbs known: Hash[Integer, Array[String]]
    #: (Prism::Node, Hash[Integer, Array[String]]) -> Integer?
    def self.runs_string(body, known)
      queue = body.compact_child_nodes.dup #: Array[Prism::Node]
      while (node = queue.shift)
        next if SCOPES.any? { node.is_a?(_1) }

        if node.is_a?(Prism::CallNode)
          args = node.arguments&.arguments || []
          first = args.first
          return node.location.start_line if first && EVALS.include?(node.name) && !BindingUses.reads?(first)
          return node.location.start_line if BY_NAME.include?(node.name) && args.size > 1 && computed?(first, known)
        end
        queue.concat(node.compact_child_nodes)
      end
      nil
    end

    # Whether the def reads a local or a parameter of its own, with the
    # first lines of the calls and writes around each read put in lines.
    # @rbs node: Prism::Node
    # @rbs around: Array[Integer]
    # @rbs lines: Array[Integer]
    #: (Prism::Node, Array[Integer], Array[Integer]) -> bool
    def self.reads(node, around, lines)
      around = [*around, *Reassigned.carried(node)]
      # A bare super passes the parameters as they are by then.
      own = node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::ForwardingSuperNode) || READ_WRITES.any? { node.is_a?(_1) }
      lines.concat(around) if own
      node.compact_child_nodes.each do |child|
        next if SCOPES.any? { child.is_a?(_1) }

        own = true if reads(child, around, lines)
      end
      own
    end

    private_class_method :list_reads, :changed_lists, :changed_read, :named?, :reach, :asserts?, :own_frame?, :number?, :gives_id?, :strings, :names?, :computed?, :body_of, :runs_string, :reads, :hands_on?, :gives_frame?
  end
end
