# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "binding_uses"
require_relative "outline"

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
    NAMES = %w[binding local_variable_set set_trace_func].freeze #: Array[String]

    # What a Binding answers and no local changes by, called on it where
    # it is made.
    READS = %i[local_variable_get local_variable_defined? local_variables receiver source_location irb].freeze #: Array[Symbol]

    # The calls that run a string in the frame they stand in.
    EVALS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # The calls that take the name of the method to call.
    BY_NAME = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).freeze #: Array[Symbol]

    # Every name that a computed one is held back for.
    HELD = (NAMES + EVALS.map(&:to_s)).freeze #: Array[String]

    # The nodes that carry a value on to a call's argument or an instance
    # variable: what the checker reports a type for at the node's first line.
    CARRIERS = [Prism::CallNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::InstanceVariableWriteNode,
                Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
                Prism::InstanceVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The writes that also read the local.
    READ_WRITES = [Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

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
    # with an argument: the texts count where they hold both.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    #: (Hash[String, String], ?Array[String]) -> String?
    def self.anywhere(texts, unread = [])
      gives = nil #: String?
      takes = nil #: String?
      texts.sort.each do |path, text|
        next unless text.match?(MAY)

        result = Prism.parse(text)
        unless result.success?
          return path if named?(text)

          next
        end
        found, giver, taker = reach(result.value)
        return "#{path}:#{found}" if found

        gives ||= "#{path}:#{giver}" if giver
        takes ||= "#{path}:#{taker}" if taker
      end
      return "a template with no Ruby read of it" if unread.any? { named?(_1) }

      "#{gives} and #{takes}" if gives && takes
    end

    # A text with none of these has no call or name that counts.
    MAY = /#{(["Binding"] + BindingUses::ASSERTIONS.map(&:to_s) + NAMES + EVALS.map(&:to_s) + BY_NAME.map(&:to_s)).uniq.map { Regexp.escape(_1) }.join("|")}/ #: Regexp

    # Whether a text no one parsed names a way to a Binding: the word after
    # a dot or a colon, or as a string, as a call or a name of it stands.
    #: (String) -> bool
    def self.named?(text) = text.match?(/\b(?:local_variable_set|set_trace_func)\b|[.:"'(]binding\b/)

    # The lines of the first name of a tree that leads to a Binding, of the
    # first call that may give one by a computed name, and of the first that
    # may write through one.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> [Integer?, Integer?, Integer?]
    def self.reach(tree)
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
        when Prism::CallNode
          receiver = node.receiver
          harmless << receiver if receiver && READS.include?(node.name)
          args = node.arguments&.arguments || []
          return [line, nil, nil] if NAMES.include?(node.name.to_s) && !(node.name == :binding && (harmless.include?(node) || !args.empty?))

          # On a Proc, a string that asks for its binding gives the frame of its block.
          return [line, nil, nil] if EVALS.include?(node.name) && args.first&.slice&.match?(/\bbinding\b/)

          # The first argument is the code; what follows says the difference.
          return [line, nil, nil] if asserts?(node) && !own_frame?(node)

          if BY_NAME.include?(node.name) && computed?(args.first)
            more = args.size > 1 || args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
            # A method object takes its arguments later.
            object = ClosedWorld::METHOD_OBJECTS.include?(node.name)
            gives ||= line if object || !more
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

    # Whether that string runs in a frame of the text that holds the call,
    # and nothing in it names a way to another: the assertion runs it in the
    # frame of its block, which is written out here. What the string takes
    # from a value, as the id in "Repo.find(#{repo.id}).count", counts for
    # that frame alone, as it does in a string that `eval` runs in its own.
    #: (Prism::CallNode) -> bool
    def self.own_frame?(node)
      node.block.is_a?(Prism::BlockNode) && strings(node.arguments&.arguments&.first).all? do |code|
        !BindingUses.writes?(code) || (code.is_a?(Prism::InterpolatedStringNode) && !code.slice.match?(/\b(?:#{HELD.join("|")})\b/))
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

    # Whether a symbol or a string is one of the names, or holds code that
    # calls one. Prose with the word, as "key binding", does not count.
    #: (String) -> bool
    def self.names?(value)
      HELD.include?(value) || (value.valid_encoding? && value.match?(/\b(?:local_variable_set|set_trace_func)\b|[.:]binding\b/))
    end

    # Whether a name is one the text does not spell, that one of HELD may be.
    #: (Prism::Node?) -> bool
    def self.computed?(name)
      !(name.nil? || name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) || Assigned::Code.affixed?(name, HELD))
    end

    # The defs of a text whose locals may be written so: each one that reads
    # a local where place says that any frame may be, or where an assertion of
    # the text runs a string in a frame of the text, and otherwise each one
    # that runs a string in its own frame.
    # @rbs text: String
    # @rbs place: String?
    #: (String, String?) -> Found
    def self.scan(text, place)
      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      found = Found.new(defs:, lines:)
      return found unless place || text.match?(MAY)

      result = Prism.parse(text)
      return found unless result.success?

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

        at = place || own || runs_string(body)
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

    # The line of the first call in a def or a block that runs a string there
    # which may write a local, or that may run one by a computed name.
    # @rbs body: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.runs_string(body)
      queue = body.compact_child_nodes.dup #: Array[Prism::Node]
      while (node = queue.shift)
        next if SCOPES.any? { node.is_a?(_1) }

        if node.is_a?(Prism::CallNode)
          args = node.arguments&.arguments || []
          first = args.first
          return node.location.start_line if first && EVALS.include?(node.name) && !harmless?(first)
          return node.location.start_line if BY_NAME.include?(node.name) && args.size > 1 && computed?(first)
        end
        queue.concat(node.compact_child_nodes)
      end
      nil
    end

    # Whether a string is written out and writes no local.
    #: (Prism::Node) -> bool
    def self.harmless?(code)
      return false unless code.is_a?(Prism::StringNode)

      result = Prism.parse(code.unescaped)
      result.success? && result.value.breadth_first_search { |node| node.class.name.to_s.match?(/LocalVariable\w*(?:Write|Target)Node\z/) || node.is_a?(Prism::CallNode) && HELD.include?(node.name.to_s) }.nil?
    end

    # Whether the def reads a local or a parameter of its own, with the
    # first lines of the calls and writes around each read put in lines.
    # @rbs node: Prism::Node
    # @rbs around: Array[Integer]
    # @rbs lines: Array[Integer]
    #: (Prism::Node, Array[Integer], Array[Integer]) -> bool
    def self.reads(node, around, lines)
      around = [*around, node.location.start_line] if CARRIERS.any? { node.is_a?(_1) }
      # A bare super passes the parameters as they are by then.
      own = node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::ForwardingSuperNode) || READ_WRITES.any? { node.is_a?(_1) }
      lines.concat(around) if own
      node.compact_child_nodes.each do |child|
        next if SCOPES.any? { child.is_a?(_1) }

        own = true if reads(child, around, lines)
      end
      own
    end

    private_class_method :named?, :reach, :asserts?, :own_frame?, :strings, :names?, :computed?, :body_of, :runs_string, :harmless?, :reads
  end
end
