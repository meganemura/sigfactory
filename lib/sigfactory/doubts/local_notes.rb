# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "reassigned"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text and the locals whose type the checker gets wrong in,
  # the line of the def where a `@type var` note can declare each one
  # untyped out. The checker then gives untyped to each read of such a
  # local, and the rest of the def keeps the types it has, where Workspace
  # would else leave the whole def untyped. It knows Prism and nothing of
  # Steep, files, or Rails.
  #
  # The checker gives a declared local its declared type at each read, but
  # for the places where it settles the type itself: a parameter of a block,
  # the local of `rescue => x` and of `for x in`, a write in a condition, and
  # what a test of the class or of nil leaves. A def with such a place gets
  # no note where the checker's type there can be wrong, and stays untyped
  # as before.
  module LocalNotes
    # The locals of one def: the ones written where the checker does not
    # follow, and the ones it follows but types wrong: a target of a multiple
    # assignment, and a write it typed while a part of the value is untyped
    # (Reassigned). types holds, for a local whose every write the checker
    # typed and that no condition reads, all it can hold.
    Wanted = Data.define(
      :unfollowed, #: Set[Symbol]
      :loose, #: Set[Symbol]
      :types #: Hash[Symbol, String]
    )

    # The locals an annotation can name. The checker takes a note on `_x` for
    # a plain comment.
    NAME = /\A[a-z][A-Za-z0-9_]*\z/ #: Regexp

    # The calls that narrow a local, as the receiver or an argument, though
    # it is untyped.
    CLASS_TESTS = %i[is_a? kind_of? instance_of? nil? ===].freeze #: Array[Symbol]

    # The line for the note of each local, with the local's name and type, by
    # the first line of the def. A def that cannot say it for each of its
    # locals is left out.
    # @rbs text: String
    # @rbs wanted: Hash[Integer, Wanted]
    #: (String, Hash[Integer, Wanted]) -> Hash[Integer, Hash[Integer, [String, String]]]
    def self.places(text, wanted)
      found = {} #: Hash[Integer, Hash[Integer, [String, String]]]
      return found if wanted.empty?

      result = Trees.of(text)
      return found unless result.success?

      defs = Hash.new { |hash, key| hash[key] = [] } #: Hash[Integer, Array[Prism::DefNode]]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        defs[node.location.start_line] << node
      end
      lines = text.lines
      wanted.each do |line, locals|
        nodes = defs[line]
        node = nodes.first
        # A def is named by its first line, so two on one line are one here.
        next unless node && nodes.size == 1 && sayable?(node, locals)

        notes = (locals.unfollowed | locals.loose).sort.map do |name|
          type = locals.types.fetch(name, nil)
          [name.to_s, type && written_first?(node, name) ? type : "untyped"] #: [String, String]
        end
        open = open_lines(node, lines)
        found[line] = open.first(notes.size).zip(notes).to_h if open.size >= notes.size
      end
      found
    end

    # Whether a write of the local that always runs comes before all else the
    # def does with it, and the def has one local of the name. Else a read may
    # find nil, or a block's own local of the name would get the type.
    # @rbs node: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> bool
    def self.written_first?(node, name)
      body = node.body
      return false unless body.is_a?(Prism::StatementsNode)

      each_node(node.parameters) { |part| return false if parameter(part).include?(name) }
      each_node(body) do |each|
        next unless each.is_a?(Prism::BlockNode) || each.is_a?(Prism::LambdaNode)

        each_node(each.parameters) { |part| return false if parameter(part).include?(name) }
      end
      first = body.body.find { |statement| names?(statement, name) }
      first.is_a?(Prism::LocalVariableWriteNode) && first.name == name && !names?(first.value, name)
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.names?(node, name)
      each_node(node) do |each|
        return true if each.is_a?(Prism::LocalVariableReadNode) && each.name == name
      end
      written(node).any? { _1.name == name }
    end

    # The notes of the rounds: what the text the checker read last holds, and
    # what the next one gets. A local may need its note no more once the rounds
    # have typed what it holds. One that needs it again after that keeps it,
    # so the notes settle.
    class Rounds
      # @rbs @texts: Hash[String, String]
      # @rbs @last: Set[[String, Integer, Symbol]]
      # @rbs @gone: Set[[String, Integer, Symbol]]
      # @rbs @kept: Hash[[String, Integer], Wanted]
      # @rbs @wanted: Hash[[String, Integer], Wanted]

      # By path, the line of each note, with the local's name and type, as
      # Project#locals_at takes them.
      attr_reader :notes #: Hash[String, Hash[Integer, [String, String]]]

      # @rbs texts: Hash[String, String]
      #: (Hash[String, String]) -> void
      def initialize(texts)
        @texts = texts
        @notes = {}
        @last = Set.new
        @gone = Set.new
        @kept = {}
        @wanted = {}
      end

      # Takes the locals that need a note now, by path and the def's first
      # line, and gives the defs whose text had the note of each one already.
      # had holds the notes the checker read (Project#locals_read).
      # @rbs wanted: Hash[[String, Integer], Wanted]
      # @rbs had: Hash[String, Hash[Integer, [String, String]]]
      #: (Hash[[String, Integer], Wanted], ?Hash[String, Hash[Integer, [String, String]]]) -> Set[[String, Integer]]
      def take(wanted, had = {})
        note(with_kept(wanted), had)
      end

      # Takes the notes of these locals away, by path, the def's first line,
      # and the name, once for each: the notes were asked for before the
      # rounds had typed what the locals read, and hide what they hold now.
      # One that is asked for again stays. Says whether any went.
      # @rbs locals: Array[[String, Integer, Symbol]]
      #: (Array[[String, Integer, Symbol]]) -> bool
      def free(locals)
        going = locals.to_set & @last - @gone
        return false if going.empty?

        @gone.merge(going)
        left = @wanted.to_h do |(path, line), wanted|
          stays = ->(names) { names.reject { going.include?([path, line, _1]) }.to_set } #: ^(Set[Symbol]) -> Set[Symbol]
          [[path, line], wanted.with(unfollowed: stays.(wanted.unfollowed), loose: stays.(wanted.loose))]
        end
        note(left.reject { |_, wanted| wanted.unfollowed.empty? && wanted.loose.empty? })
        true
      end

      private

      # Writes the notes of these locals, and gives the defs as take does.
      # @rbs wanted: Hash[[String, Integer], Wanted]
      # @rbs had: Hash[String, Hash[Integer, [String, String]]]
      #: (Hash[[String, Integer], Wanted], ?Hash[String, Hash[Integer, [String, String]]]) -> Set[[String, Integer]]
      def note(wanted, had = {})
        @wanted = wanted
        found = {} #: Hash[String, Hash[Integer, [String, String]]]
        told = Set.new #: Set[[String, Integer]]
        wanted.group_by { |(path, _), _| path }.each do |path, defs|
          places = LocalNotes.places(@texts.fetch(path), defs.to_h { |(_, line), locals| [line, locals] })
          places.each do |line, notes|
            (found[path] ||= {}).merge!(notes)
            told << [path, line] if notes.all? { |at, note| had.dig(path, at) == note }
          end
        end
        @notes = found
        told
      end

      # The wanted locals, with the ones kept: those that come back.
      # @rbs wanted: Hash[[String, Integer], Wanted]
      #: (Hash[[String, Integer], Wanted]) -> Hash[[String, Integer], Wanted]
      def with_kept(wanted)
        now = wanted.flat_map { |(path, line), locals| (locals.unfollowed | locals.loose).map { |name| [path, line, name] } }.to_set #: Set[[String, Integer, Symbol]]
        @gone.merge(@last - now)
        @last = now
        wanted.each do |(path, line), locals|
          back = ->(names) { names.select { @gone.include?([path, line, _1]) }.to_set } #: ^(Set[Symbol]) -> Set[Symbol]
          again = Wanted.new(unfollowed: back.(locals.unfollowed), loose: back.(locals.loose), types: {})
          @kept[[path, line]] = joined(@kept.fetch([path, line], again), again) unless again.unfollowed.empty? && again.loose.empty?
        end
        wanted.merge(@kept) { |_, one, other| joined(one, other) }
      end

      # @rbs one: Wanted
      # @rbs other: Wanted
      #: (Wanted, Wanted) -> Wanted
      def joined(one, other) = Wanted.new(unfollowed: one.unfollowed | other.unfollowed, loose: one.loose | other.loose, types: other.types.merge(one.types))
    end

    # Whether a note on each local makes every read of it untyped, or as
    # exact as what the checker settles itself.
    # @rbs node: Prism::DefNode
    # @rbs locals: Wanted
    #: (Prism::DefNode, Wanted) -> bool
    def self.sayable?(node, locals)
      # An author's own note on the local would stand beside this one.
      return false if node.slice.include?("@type") || (locals.unfollowed | locals.loose).any? { !_1.match?(NAME) }

      settled = settled(node)
      return false if settled.include?(Reassigned::ANY)

      !settled.intersect?(locals.unfollowed | locals.loose) && !narrowed(node).intersect?(locals.unfollowed)
    end

    # The locals the checker gives a type of its own whatever a note says:
    # the parameters of blocks that the block writes, the def's block, which
    # `block_given?` tells from nil, and each one a condition writes. ANY
    # stands for each local of a def that calls binding or eval. A parameter
    # that nothing writes holds what the checker says, and is a local apart
    # from the def's of the same name.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Set[Symbol]
    def self.settled(node)
      names = Set.new #: Set[Symbol]
      block = node.parameters&.block
      names << block.name if block.is_a?(Prism::BlockParameterNode) && block.name
      each_node(node.body) do |each|
        case each
        when Prism::BlockNode, Prism::LambdaNode
          names.merge(rewritten(each))
        when Prism::CallNode
          names << Reassigned::ANY if each.receiver.nil? && Reassigned::OPENERS.include?(each.name)
        end
        conditions(each).each { |condition| names.merge(written(condition).map(&:name)) }
      end
      names
    end

    # The parameters of a block that its code writes, or that a default gives
    # a value: a note of the def names no local of the block.
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    #: (Prism::BlockNode | Prism::LambdaNode) -> Set[Symbol]
    def self.rewritten(block)
      names = Set.new #: Set[Symbol]
      each_node(block.parameters) { |part| names.merge(parameter(part)) }
      return names if names.empty?

      found = Set.new #: Set[Symbol]
      queue = [block.parameters, block.body].compact.map { [_1, 0] } #: Array[[Prism::Node, Integer]]
      while (pair = queue.pop)
        node, depth = pair
        found << (_ = node).name if Reassigned::WRITES.any? { node.is_a?(_1) } && (_ = node).depth == depth
        inner = node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) ? depth + 1 : depth
        queue.concat(node.compact_child_nodes.reject { |child| Reassigned::SCOPES.any? { child.is_a?(_1) } }.map { [_1, inner] })
      end
      each_node(block.parameters) { |part| found << part.name if part.is_a?(Prism::OptionalParameterNode) }
      names & found
    end

    # The name a node of a parameter list gives a local.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def self.parameter(node)
      case node
      when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
           Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        [node.name].compact
      else []
      end
    end

    # The locals the checker narrows by the class or by nil, or gives the
    # value of a rescue or of a for. It keeps that type past a write it does
    # not follow. In a rescue clause and in a for no such write can come
    # between where the code there writes the local nowhere and no block does.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Set[Symbol]
    def self.narrowed(node)
      names = Set.new #: Set[Symbol]
      captured = written(node.body).select { _1.depth.positive? }.to_set(&:name) #: Set[Symbol]
      each_node(node.body) do |each|
        case each
        when Prism::CallNode
          parts(each).each { |part| names.merge(direct(part)) } if CLASS_TESTS.include?(each.name)
        when Prism::CaseNode, Prism::CaseMatchNode then names.merge(direct(each.predicate))
        when Prism::MatchPredicateNode, Prism::MatchRequiredNode then names.merge(direct(each.value))
        when Prism::RescueNode, Prism::ForNode
          target = each.is_a?(Prism::ForNode) ? each.index : each.reference
          targets = target ? written(target).map(&:name) : [] #: Array[Symbol]
          again = written(each.statements).to_set(&:name) | captured #: Set[Symbol]
          names.merge(targets.select { again.include?(_1) })
        end
      end
      names
    end

    # The nodes whose truth decides what the checker reads next.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.conditions(node)
      case node
      when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode then [node.predicate]
      when Prism::CaseNode, Prism::CaseMatchNode then [node.predicate].compact
      when Prism::WhenNode then node.conditions
      when Prism::AndNode, Prism::OrNode then [node.left, node.right]
      when Prism::CallNode
        node.safe_navigation? || node.name == :! || CLASS_TESTS.include?(node.name) ? parts(node) : []
      else []
      end
    end

    # The receiver of a call and its arguments.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.parts(call) = [call.receiver, *(call.arguments&.arguments || [])].compact

    # The local a node is, through parentheses and writes.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Symbol]
    def self.direct(node)
      case node
      when Prism::LocalVariableReadNode then [node.name]
      when Prism::LocalVariableWriteNode then [node.name, *direct(node.value)]
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) ? direct(body.body.last) : direct(body)
      else []
      end
    end

    # The writes of a local in the node, a nested def's left out.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::LocalVariableWriteNode]
    def self.written(node)
      found = [] #: Array[Prism::LocalVariableWriteNode]
      each_node(node) { |each| found << _ = each if Reassigned::WRITES.any? { |kind| each.is_a?(kind) } }
      found
    end

    # @rbs node: Prism::Node?
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node?) { (Prism::Node) -> void } -> void
    def self.each_node(node, &block)
      queue = [node].compact #: Array[Prism::Node]
      while (each = queue.pop)
        block.call(each)
        queue.concat(each.compact_child_nodes.reject { |child| Reassigned::SCOPES.any? { child.is_a?(_1) } })
      end
    end

    # The lines a note of the def can end: the last line of a statement of
    # its body that nothing follows, and after those the line that ends its
    # parameters, which the notes on self take too. A note inside a statement
    # would hold in the block, the branch, or the clause it is in alone. With
    # an ensure, the checker reads the whole body as the ensure's, but for
    # its last line.
    # @rbs node: Prism::DefNode
    # @rbs lines: Array[String]
    #: (Prism::DefNode, Array[String]) -> Array[Integer]
    def self.open_lines(node, lines)
      closing = node.end_keyword_loc&.start_line or return []
      body = node.body
      statements =
        case body
        when Prism::StatementsNode then body.body
        when Prism::BeginNode
          clause = body.ensure_clause
          clause ? [clause.statements&.body&.last].compact : body.statements&.body
        end || []
      header = node.rparen_loc || node.parameters&.location || node.name_loc
      ends = statements.group_by { _1.location.end_line }.transform_values { |at| at.map { _1.location.end_column }.max }
      ends[header.end_line] = header.end_column unless ends.key?(header.end_line)
      ends.filter_map do |line, column|
        next if line >= closing || statements.any? { _1.location.end_line == line && heredoc?(_1) }

        line if lines[line - 1].to_s.byteslice(column..).to_s.strip.empty?
      end
    end

    # Whether the node holds a heredoc, whose text goes on past the line its
    # opening is on.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.heredoc?(node)
      each_node(node) do |each|
        case each
        when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode
          return true if each.opening_loc&.slice&.start_with?("<<")
        end
      end
      false
    end
  end
end
