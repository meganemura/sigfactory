# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../checker/implements"
require_relative "../redefined"
require_relative "../trees"

module Sigfactory
  # What self is in the block of a schema file:
  #
  #     ActiveRecord::Schema[8.1].define(version: 1) do
  #       create_table "orders"
  #     end
  #
  # Active Record makes an instance of the schema's class and runs the block
  # on it. The shipped contract on migrations types `define` so, but no
  # written type may stand on it where a call by a computed name on an
  # unknown object may reach it (`on.send(name)`). The checker then reads the
  # block on the self around it, which is Object, and refuses every
  # statement of the file. A check is not a written type, so it keeps the
  # self until a text gives one of the methods on the way another body.
  # Any other use of the class in a text counts as one that may do so.
  # Only the call at the top of a file counts, where the constant can name
  # nothing but Active Record's class. A misspelled statement stays refused,
  # on the migration.
  #
  # It is pure: texts and their definitions in, the notes out. It knows
  # Prism and nothing of Steep, files, or the booted app.
  module SchemaSelf
    SELF = "ActiveRecord::Migration::Current" #: String

    # The method whose contract says what the block runs on.
    DEFINE = "ActiveRecord::Schema::Definition::ClassMethods#define" #: String

    # The methods between the constant and the block.
    NAMES = %w[[] define instance_eval].freeze #: Array[String]

    # What a text may call on the class and leave it as it is.
    CALLED = %i[[] define].freeze #: Array[Symbol]

    # What answers a call of NAMES on the way. The schema's own class counts
    # only for a definition that names one, since `handed?` finds every
    # other use of it.
    MIGRATIONS = %w[ActiveRecord::Migration ActiveRecord::Migration::Current ActiveRecord::Migration::Compatibility].freeze #: Array[String]
    ANSWERING = [
      "ActiveRecord::Schema", "ActiveRecord::Schema::Definition", "ActiveRecord::Schema::Definition::ClassMethods",
      "Object", "Kernel", "BasicObject", "Module", "Class"
    ].freeze #: Array[String]

    # The lines that open such a block, by path, each with the type of self.
    # @rbs texts: Hash[String, String] -- the texts the checker reads
    # @rbs others: Hash[String, String] -- the app's other Ruby texts
    #: (Hash[String, String], Hash[String, String]) -> Hash[String, Hash[Integer, String]]
    def self.notes(texts, others)
      found = texts.transform_values { lines(_1) }.reject { |_, lines| lines.empty? }
      return {} if found.empty?

      every = others.merge(texts)
      return {} if every.each_value.any? { handed?(_1) } || Redefined.definitions(every).any? { replaces?(_1) }

      found.transform_values { |lines| lines.to_h { [_1, "::#{SELF}"] } }
    end

    # @rbs text: String
    #: (String) -> Array[Integer]
    def self.lines(text)
      return [] unless text.include?("ActiveRecord::Schema")

      Trees.of(text).value.statements.body.filter_map do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :define && schema?(node.receiver)

        Implements.do_line(node.block)
      end
    end
    private_class_method :lines

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.schema?(node)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :[] && node.block.nil?
      !node.nil? && Implements.path(node) == "ActiveRecord::Schema"
    end
    private_class_method :schema?

    # Whether a text does anything with the class of the schema but call
    # `define` on it: it may open the class, mix a module into it, or put
    # another class in its place, and no list of the ways would be whole.
    # @rbs text: String
    #: (String) -> bool
    def self.handed?(text)
      return false unless text.include?("Schema") && text.include?("ActiveRecord")

      root = Trees.of(text).value
      called = Set.new #: Set[Prism::Node]
      nodes = [] #: Array[Prism::Node]
      queue = [root] #: Array[Prism::Node]
      while (node = queue.shift)
        nodes << node
        called << node.receiver if node.is_a?(Prism::CallNode) && CALLED.include?(node.name) && node.receiver
        queue.concat(node.compact_child_nodes)
      end
      opened = nodes.any? { _1.is_a?(Prism::ModuleNode) && Implements.path(_1.constant_path) == "ActiveRecord" }
      nodes.any? { !called.include?(_1) && names?(_1, opened) }
    end
    private_class_method :handed?

    # Whether the node names the class: by its path, by its last name in a
    # text that opens ActiveRecord, or in a string or a symbol.
    # @rbs node: Prism::Node
    # @rbs opened: bool
    #: (Prism::Node, bool) -> bool
    def self.names?(node, opened)
      case node
      when Prism::ConstantPathNode, Prism::ConstantPathTargetNode
        parent = node.parent
        node.name == :Schema && !parent.nil? && Implements.path(parent) == "ActiveRecord"
      when Prism::ConstantReadNode, Prism::ConstantWriteNode, Prism::ConstantTargetNode then opened && node.name == :Schema
      when Prism::StringNode, Prism::SymbolNode then %w[Schema ActiveRecord::Schema ::ActiveRecord::Schema].include?(node.unescaped)
      else false
      end
    end
    private_class_method :names?

    # Where a name that a text computes may be one that defines, Redefined
    # counts every call as a definition of any name. That says no more than
    # the computed call did, which is what this check does not go by.
    # @rbs definition: Redefined::Definition
    #: (Redefined::Definition) -> bool
    def self.replaces?(definition)
      names = definition.names
      return false if names.nil? && definition.label == Redefined::ANY_CALL

      named = names ? names.any? { |name| NAMES.any? { name === _1 } } : nil #: bool?
      return false if named == false

      owners = definition.owners&.map { _1.delete_prefix("::") }
      return named == true if owners.nil? || owners.include?(Redefined::ANY)

      owners.intersect?(MIGRATIONS) || (named == true && owners.intersect?(ANSWERING))
    end
    private_class_method :replaces?
  end
end
