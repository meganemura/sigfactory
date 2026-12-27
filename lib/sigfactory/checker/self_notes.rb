# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "implements"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the text the checker reads out, with a note that
  # gives a local that holds `self` its class, where a block reads the local:
  #
  #     def answer(klass)
  #       me = self # @type var me: ::Order
  #       klass.define_method(:number) { me.number }
  #     end
  #
  # The checker keeps the word `self` as the type of `me` and reads that word
  # again in the block, where self is another object, so it refuses
  # `me.number` there, or gives it the type of another class's method.
  #
  # A note never says more than the code. The type is the class the def is
  # written in, or the one a note on the def's line gives, and the local is
  # written once in the def, by that `me = self`. The class is wider than
  # `self` (a def whose signature returns `self` cannot return it), so a note
  # for the whole def stands only where each read outside the blocks that run
  # on another object calls a method, and where no signature of the app's own
  # declares the def: `done = me.itself` gives the class there too, and the
  # value may leave the def through any local. Else the note goes on the
  # line such a block opens on, and holds in the block. Where neither can
  # stand, the text stays as it is. A note goes only at the end of a line with
  # no comment, so no line and no column moves.
  #
  # It knows Prism and nothing of Steep, Rails, or files.
  module SelfNotes
    # The calls whose block runs on another object, on any receiver, and the
    # ones that make a class, by the constant they are called on.
    ELSEWHERE = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec define_method define_singleton_method].freeze #: Array[Symbol]
    MAKERS = { Class: :new, Module: :new, Struct: :new, Data: :define }.freeze #: Hash[Symbol, Symbol]
    # The nodes with locals of their own.
    CLOSED = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]
    TOLD = /\A#\s*@type self:\s*(\S.*?)\s*\z/ #: Regexp

    # A def with the type of self in it, and whether its own signature may ask
    # it for `self`.
    Owned = Data.define(
      :node, #: Prism::DefNode
      :type, #: String
      :signed #: bool
    )

    # A read of a local: the nodes around it, from the def down.
    Read = Data.define(
      :node, #: Prism::LocalVariableReadNode
      :around #: Array[Prism::Node]
    )

    # @rbs text: String
    # @rbs instance_of: ^(String) -> String?
    #: (String, ^(String) -> String?) -> String
    def self.noted(text, instance_of)
      return text unless text.match?(/=\s*self\b/)

      result = Trees.of(text)
      return text unless result.success?

      comments = result.comments.to_h { [_1.location.start_line, _1.location.slice] }
      # Only self annotations affect ownership. Keep every comment for
      # notes_of, which must leave an already occupied line alone.
      told = comments.select { |_, comment| comment.match?(TOLD) }
      lines = text.lines
      notes = {} #: Hash[Integer, String]
      owned(result.value, nil, false, instance_of, told).each { |each| notes.merge!(notes_of(each, comments, lines)) }
      notes.each { |line, note| lines[line - 1] = lines.fetch(line - 1).sub(/[ \t]*(\r?\n)?\z/) { " # @type var #{note}#{::Regexp.last_match(1)}" } }
      notes.empty? ? text : lines.join
    end

    # The defs in the bodies of named classes, and in `class << self` there,
    # and each def anywhere with a note of its own on its line, with the type
    # of self in it. A def in a block belongs to whoever runs the block.
    # @rbs node: Prism::Node
    # @rbs name: String?
    # @rbs singleton: bool
    # @rbs instance_of: ^(String) -> String?
    # @rbs comments: Hash[Integer, String]
    #: (Prism::Node, String?, bool, ^(String) -> String?, Hash[Integer, String]) -> Array[Owned]
    def self.owned(node, name, singleton, instance_of, comments)
      case node
      when Prism::DefNode
        inside = comments.select { |line, _| line.between?(node.location.start_line, node.location.end_line) }
        on_class = singleton || !node.receiver.nil?
        # Where the text does not say whose def it is, a signature may ask it
        # for `self`.
        owner = name.nil? || name == UNNAMED ? nil : name.delete_prefix("<module>")
        signed = owner.nil? || !instance_of.call("<signed:#{owner}#{on_class ? "." : "#"}#{node.name}>").nil?
        type = if inside.keys == [node.location.start_line] && node.location.end_line > node.location.start_line
                 inside.values.first.to_s[TOLD, 1]
               elsif inside.empty? && name&.match?(CLASS) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
                 own = instance_of.call("<self:#{name}>")
                 own && !(singleton && node.receiver) ? (on_class ? "singleton(#{own})" : own) : nil
               end
        return type ? [Owned.new(node: node, type: type, signed: signed)] : []
      when Prism::ClassNode, Prism::ModuleNode
        written = Implements.path(node.constant_path)
        absolute = (at = node.constant_path).is_a?(Prism::ConstantPathNode) && at.parent.nil?
        outer = name.nil? || absolute ? nil : name.delete_prefix("<module>")
        inner = written && (outer.to_s.empty? ? written : "#{outer}::#{written}") unless name == UNNAMED
        # A module gives no class to its defs, and a name to what is in it.
        name = inner.nil? ? UNNAMED : "#{"<module>" if node.is_a?(Prism::ModuleNode)}#{inner}"
        singleton = false
      when Prism::SingletonClassNode
        name = UNNAMED unless node.expression.is_a?(Prism::SelfNode) && !singleton
        singleton = true
      when Prism::BlockNode, Prism::LambdaNode
        name = UNNAMED
      end
      node.compact_child_nodes.flat_map { owned(_1, name, singleton, instance_of, comments) }
    end
    private_class_method :owned

    # The name of a body whose class the text does not say, and the names of
    # classes.
    UNNAMED = "<unnamed>" #: String
    CLASS = /\A[^<]/ #: Regexp

    # @rbs each: Owned
    # @rbs comments: Hash[Integer, String]
    # @rbs lines: Array[String]
    #: (Owned, Hash[Integer, String], Array[String]) -> Hash[Integer, String]
    def self.notes_of(each, comments, lines)
      notes = {} #: Hash[Integer, String]
      body = each.node.body
      return notes unless body.is_a?(Prism::StatementsNode)

      held = [] #: Array[Prism::LocalVariableWriteNode]
      body.body.each { |one| held << one if one.is_a?(Prism::LocalVariableWriteNode) && one.value.is_a?(Prism::SelfNode) }
      return notes if held.empty?

      reads = [] #: Array[Read]
      bound = [] #: Array[Symbol]
      gather(each.node, [], reads, bound)
      held.each do |write|
        name = write.name
        mine = reads.select { _1.node.name == name }
        next unless bound.count(name) == 1 && mine.any? { inside(_1) }

        note = "#{name}: #{each.type}"
        if !each.signed && mine.all? { elsewhere(_1) || called?(_1) }
          line = write.location.start_line
          notes[line] = note if !comments.key?(line) && lines.fetch(line - 1).strip == write.slice && !notes.key?(line)
        else
          mine.group_by { elsewhere(_1) }.each do |block, those|
            line = open_line(block, lines) if block && those.none? { returned?(_1) }
            notes[line] = note if line && !comments.key?(line) && !notes.key?(line)
          end
        end
      end
      notes
    end
    private_class_method :notes_of

    # Every read of a local in the def, and the name of every local it binds,
    # each time it does.
    # @rbs node: Prism::Node
    # @rbs around: Array[Prism::Node]
    # @rbs reads: Array[Read]
    # @rbs bound: Array[Symbol]
    #: (Prism::Node, Array[Prism::Node], Array[Read], Array[Symbol]) -> void
    def self.gather(node, around, reads, bound)
      reads << Read.new(node: node, around: around) if node.is_a?(Prism::LocalVariableReadNode)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::LocalVariableTargetNode, Prism::BlockLocalVariableNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode,
           Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
        bound << node.name
      when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
        node.name&.then { bound << _1 }
      end
      node.compact_child_nodes.each { gather(_1, [*around, node], reads, bound) unless CLOSED.include?(_1.class) }
    end
    private_class_method :gather

    # The outermost block around the read, nil where none is.
    # @rbs read: Read
    #: (Read) -> Prism::Node?
    def self.inside(read) = read.around.find { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) }
    private_class_method :inside

    # The outermost block around the read that runs on another object, nil
    # where none does.
    # @rbs read: Read
    #: (Read) -> Prism::BlockNode?
    def self.elsewhere(read)
      read.around.each_cons(2) do |call, block|
        next unless call.is_a?(Prism::CallNode) && block.is_a?(Prism::BlockNode)

        receiver = call.receiver
        return block if ELSEWHERE.include?(call.name) || (receiver.is_a?(Prism::ConstantReadNode) && MAKERS[receiver.name] == call.name)
      end
      nil
    end
    private_class_method :elsewhere

    # Whether the read is only the receiver of a call.
    # @rbs read: Read
    #: (Read) -> bool
    def self.called?(read)
      call = read.around.last
      call.is_a?(Prism::CallNode) && call.receiver.equal?(read.node)
    end
    private_class_method :called?

    # Whether the read stands in a `return`, which leaves the def.
    # @rbs read: Read
    #: (Read) -> bool
    def self.returned?(read) = read.around.any?(Prism::ReturnNode)
    private_class_method :returned?

    # The line a block opens on, where the block goes on to a later line and
    # nothing but its parameters follows its opening.
    # @rbs block: Prism::BlockNode
    # @rbs lines: Array[String]
    #: (Prism::BlockNode, Array[String]) -> Integer?
    def self.open_line(block, lines)
      opening = block.opening_loc
      rest = lines.fetch(opening.start_line - 1).byteslice(opening.end_column..).to_s
      opening.start_line if block.location.end_line > opening.start_line && rest.match?(/\A[ \t]*(\|[^|#\n]*\|)?[ \t]*\r?\n?\z/)
    end
    private_class_method :open_line
  end
end
