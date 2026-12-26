# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "results"
require_relative "receivers"
require_relative "trees"

module Sigfactory
  # The instance variables that a class or a module holds itself, as
  # `def self.root = @root ||= build` writes them, which RBS names
  # `self.@root`. A subclass holds one of its own under the name, written by
  # the same defs, so one type holds for all of them, with nil, since any of
  # them may be read before a write.
  #
  # It is an allowlist: every write of the name in any text stands in a def
  # that surely runs on the class or module around it, all of them on one
  # owner, and no text spells the name in another way. Then the writes the
  # checker typed are all there are. Pure: texts and the checker's writes in,
  # rows out. It knows Prism and nothing of the checker, Rails, or files.
  module ClassState
    # What a text of the project writes: the places of each name, by whether
    # the write stands in a def of the class itself, and the names that a
    # symbol or a string spells, with or without the `@`.
    Scan = Data.define(
      :own, #: Hash[String, Set[[String, Integer]]]
      :other, #: Set[String]
      :spelled #: Set[String]
    )

    # Active Support keeps a module's outer name in @parent_name, and
    # libraries mark what they keep on the app's classes with an underscore
    # in front, as ActiveSupport::Concern does (@_included_block).
    KEPT = /\A@(?:_|parent_name\z)/ #: Regexp

    # A type that says what a collection holds. CollectionFlow follows the
    # objects' variables alone, so a list that a class keeps and that grows
    # later would keep the type of its first elements.
    ELEMENTS = /\[(?!(?:untyped(?:, )?)+\])/ #: Regexp

    # The modules of Ruby's own that write no variable.
    PLAIN = %w[Comparable Enumerable Kernel].freeze #: Array[String]

    # raw are texts that are not read as Ruby, such as a template's own: each
    # variable's name in one counts as spelled.
    # @rbs texts: Hash[String, String]
    # @rbs raw: Array[String]
    #: (Hash[String, String], ?raw: Array[String]) -> Scan
    def self.scan(texts, raw: [])
      own = {} #: Hash[String, Set[[String, Integer]]]
      other = Set.new #: Set[String]
      spelled = Set.new #: Set[String]
      texts.each do |path, text|
        next unless text.include?("@") || text.match?(/attr|instance_variable/)

        # Whether a def written here runs on a class or module: :body in the
        # statements of a class or module, :self in its `class << self`.
        queue = [[Trees.parse(text).value, nil, false]] #: Array[[Prism::Node, Symbol?, bool]]
        queue.each do |node, place, inside|
          case node
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode,
               Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            name = node.name.to_s
            inside ? (own[name] ||= Set.new) << [path, node.location.start_line] : other << name
          when Prism::SymbolNode, Prism::StringNode
            word = node.unescaped
            spelled << word.delete_prefix("@").delete_suffix("=") if word.valid_encoding?
          end
          node.compact_child_nodes.each do |child|
            at, own_def = within(node, child, place, inside)
            queue << [child, at, own_def]
          end
        end
      end
      raw.each { |text| text.scan(/@(\w+)/) { spelled << $1.to_s } }
      Scan.new(own:, other:, spelled:)
    end

    # Where a child stands. A class statement starts anew wherever it is, a
    # def in a def is a method of another object's class, and a block keeps
    # the place of the def around it: a write on another object only adds a
    # type to the union.
    # @rbs node: Prism::Node
    # @rbs child: Prism::Node
    # @rbs place: Symbol?
    # @rbs inside: bool
    #: (Prism::Node, Prism::Node, Symbol?, bool) -> [Symbol?, bool]
    def self.within(node, child, place, inside)
      case node
      when Prism::ClassNode, Prism::ModuleNode then child.equal?(node.body) ? [:body, false] : [nil, false]
      when Prism::SingletonClassNode then place == :body && node.expression.is_a?(Prism::SelfNode) && child.equal?(node.body) ? [:self, false] : [nil, false]
      when Prism::DefNode then [nil, place == :self ? node.receiver.nil? : place == :body && node.receiver.is_a?(Prism::SelfNode)]
      when Prism::StatementsNode, Prism::BeginNode then [place, inside]
      when Prism::CallNode
        # `private def self.root` and `private_class_method def self.root`.
        plain = node.receiver.nil? && node.block.nil? && child.equal?(node.arguments)
        [plain ? place : nil, inside]
      when Prism::ArgumentsNode then [place, inside]
      else [nil, inside]
      end
    end

    # The rows of the variables that classes and modules hold themselves, in
    # place of the rows that are untyped because a write stands outside an
    # instance method. sets are the writes that no assignment shows
    # (Workspace.variable_sets, Workspace.made_writers): one by a name the
    # texts do not give, on whatever object, leaves every such variable as
    # it was, and so does any_writer, a macro that may make a writer of any
    # name on a class (on_classes?).
    # @rbs variables: Array[Results::Variable]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs scan: Scan
    # @rbs sets: Array[[Hash[String, String], String?, Hash[[String, String?], String]]]
    # @rbs any_writer: bool
    # @rbs hierarchy: Receivers::Hierarchy?
    #: (Array[Results::Variable], Array[Results::Assignment], Scan, sets: Array[[Hash[String, String], String?, Hash[[String, String?], String]]], any_writer: bool, ?hierarchy: Receivers::Hierarchy?) -> Array[Results::Variable]
    def self.decide(variables, assignments, scan, sets:, any_writer:, hierarchy: nil)
      return variables if any_writer || scan.own.empty?

      named = Set.new #: Set[String]
      sets.each do |names, all, own|
        return variables if all || own.any? { |(_, name), _| name.nil? }

        named.merge(names.keys)
        own.each_key { |_, name| named << name if name }
      end
      by_name = assignments.group_by(&:name)
      variables.map do |row|
        next row if row.type || row.name.match?(KEPT) || named.include?(row.name) || (hierarchy && outside?(hierarchy, row.owner.delete_prefix("::")))

        places = scan.own[row.name] or next row
        next row if scan.other.include?(row.name) || scan.spelled.include?(row.name.delete_prefix("@"))

        writes = by_name.fetch(row.name, [])
        next row unless writes.all? { _1.singleton && _1.owner == row.owner } && writes.to_set { [_1.path, _1.line] } == places

        type, reason = Results.variable(writes.map { _1.with(singleton: false, within: _1.within || "") }, false, false)
        if type&.match?(ELEMENTS)
          type = nil
          reason = "it holds a collection, which code may change after the write, so sigfactory leaves it untyped"
        end
        row.with(name: "self.#{row.name}", type: type, reason: reason)
      end
    end

    # Whether a superclass or a module of the class or module comes from
    # outside the texts. Its methods run on the class too and may write a
    # variable of the same name there, as Active Record does @content_columns
    # and Action Controller @controller_name, in a text sigfactory does not
    # read.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs name: String
    #: (Receivers::Hierarchy, String) -> bool
    def self.outside?(hierarchy, name)
      seen = Set[name]
      queue = [name]
      while (one = queue.pop)
        next if PLAIN.include?(one)
        return true unless hierarchy.parents.key?(one) || hierarchy.modules.include?(one)

        [hierarchy.parents[one], *hierarchy.mixins.fetch(one, [])].compact.each { queue << _1 if seen.add?(_1) }
      end
      false
    end

    # A class is an object too: a method that Object, Module, or Kernel
    # gives runs on it, and so does one of a module it extends. So a
    # variable of such an owner, typed from the writes of instance methods,
    # is untyped where a class or a module writes one of the name itself.
    # @rbs variables: Array[Results::Variable]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Array[Results::Variable], Array[Results::Assignment], Receivers::Hierarchy) -> Array[Results::Variable]
    def self.reached(variables, assignments, hierarchy)
      written = assignments.select { _1.singleton || _1.within.nil? }.group_by(&:name)
      return variables if written.empty?

      variables.map do |row|
        next row unless row.type

        place = written.fetch(row.name, []).find { |write| runs_on?(hierarchy, row.owner.delete_prefix("::"), write.owner.to_s.delete_prefix("::")) } or next row
        row.with(type: nil, reason: "#{place.path}:#{place.line} writes #{row.name} on a class or a module, which may run a method of #{row.owner}, so sigfactory leaves it untyped")
      end
    end

    # Whether an instance method of the owner may run on some class or
    # module as an object. It does not where the text shows a class with
    # superclasses that are all known and are none of a class's own. A
    # module may be extended by any class.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs owner: String
    #: (Receivers::Hierarchy, String) -> bool
    def self.on_classes?(hierarchy, owner)
      name = owner.delete_prefix("::")
      return true if hierarchy.modules.include?(name) || [*Receivers::ROOTS, *Receivers::OF_CLASSES].include?(name)

      above, rooted = Receivers.lineage(hierarchy, name)
      !rooted || Receivers::OF_CLASSES.any? { above.include?(_1) }
    end

    # The attribute writers that no outline shows (Workspace.made_writers)
    # without the ones by any name that run on no class or module.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs made: [Hash[String, String], String?, Hash[[String, String?], String]]
    #: (Receivers::Hierarchy, [Hash[String, String], String?, Hash[[String, String?], String]]) -> [Hash[String, String], String?, Hash[[String, String?], String]]
    def self.landing(hierarchy, made)
      names, all, own = made
      [names, all, own.reject { |(owner, name), _| name.nil? && !on_classes?(hierarchy, owner) }]
    end

    # Whether an instance method of the owner may run on the class or module
    # named, as an object.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs owner: String
    # @rbs named: String
    #: (Receivers::Hierarchy, String, String) -> bool
    def self.runs_on?(hierarchy, owner, named)
      return true if named.empty? || Receivers.shared?(hierarchy, "#{named}#{Receivers::SINGLETON}", owner)
      return false if hierarchy.modules.include?(owner)

      above, rooted = Receivers.lineage(hierarchy, owner)
      !rooted || Receivers::OF_CLASSES.any? { above.include?(_1) }
    end
  end
end
