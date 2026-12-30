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
  # statement of the file.
  #
  # So the checker reads the file again on the migration, and a refusal on
  # Object that is gone there goes. Nothing new is said, so a type that the
  # app writes for `define` itself stays as it is, and a misspelled
  # statement stays refused.
  #
  # Only the call at the top of a file counts, where the constant can name
  # nothing but Active Record's class. A text that names another body for a
  # method on the way, or uses the class in any other way, keeps every
  # refusal.
  #
  # It is pure: texts and refusals in, the text to read and the refusals
  # that go out. It knows Prism and nothing of Steep, files, or the booted
  # app.
  module SchemaSelf
    SELF = "ActiveRecord::Migration::Current" #: String

    # The method whose contract says what the block runs on.
    DEFINE = "ActiveRecord::Schema::Definition::ClassMethods#define" #: String

    # The methods between the constant and the block.
    NAMES = %w[[] define new instance_eval].freeze #: Array[String]

    # The class in a string or a symbol, or the module around it, which is
    # one step away from it.
    SPELLED = /\A(?:Schema|(?:::)?ActiveRecord(?:::Schema(?:::\w+)*)?)\z/ #: Regexp

    # The calls without an argument that give their receiver on.
    HANDS_ON = %i[itself then tap dup clone singleton_class freeze method_missing].freeze #: Array[Symbol]

    # What answers a call of NAMES on the way. The schema's own class counts
    # only for a definition that names one, since `handed?` finds every
    # other use of it.
    MIGRATIONS = %w[ActiveRecord::Migration ActiveRecord::Migration::Current ActiveRecord::Migration::Compatibility].freeze #: Array[String]
    ANSWERING = [
      "ActiveRecord::Schema", "ActiveRecord::Schema::Definition", "ActiveRecord::Schema::Definition::ClassMethods",
      "Object", "Kernel", "BasicObject", "Module", "Class"
    ].freeze #: Array[String]

    REFUSED = /\AType `::Object` does not have method `([^`]+)`/ #: Regexp

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = REFUSED.match?(diagnostic.message)

    # The lines of each such block of the texts, by path.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, Array[Range[Integer]]]
    def self.blocks(texts) = texts.transform_values { ranges(_1) }.reject { |_, found| found.empty? }

    # Whether a text may have the block run on another object.
    # @rbs texts: Hash[String, String] -- every text of the app
    #: (Hash[String, String]) -> bool
    def self.replaced?(texts) = texts.each_value.any? { handed?(_1) } || Redefined.definitions(texts).any? { replaces?(_1) }

    # The text with the self of its blocks said on the lines that open them.
    # @rbs text: String
    # @rbs blocks: Array[Range[Integer]]
    #: (String, Array[Range[Integer]]) -> String
    def self.written(text, blocks) = Implements.noted(text, blocks.to_h { [_1.begin, "::#{SELF}"] })

    # The refusals in the blocks that the checker takes back once it reads
    # them on the migration.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    # @rbs blocks: Array[Range[Integer]]
    #: (Array[Diagnostic], Array[Diagnostic], Array[Range[Integer]]) -> Array[Diagnostic]
    def self.gone(before, after, blocks)
      left = after.to_set { [_1.line, name(_1)] }
      before.select { |row| may?(row) && blocks.any? { _1.cover?(row.line) } && !left.include?([row.line, name(row)]) }
    end

    # The method that a refusal names, whatever type it names with it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String
    def self.name(diagnostic) = diagnostic.message[/does not have method `([^`]+)`/, 1] || diagnostic.message
    private_class_method :name

    # @rbs text: String
    #: (String) -> Array[Range[Integer]]
    def self.ranges(text)
      return [] unless text.include?("ActiveRecord::Schema")

      Trees.of(text).value.statements.body.filter_map do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :define && schema?(node.receiver)

        line = Implements.do_line(node.block)
        line && (line..node.location.end_line)
      end
    end
    private_class_method :ranges

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.schema?(node)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :[] && node.block.nil?
      !node.nil? && Implements.path(node) == "ActiveRecord::Schema"
    end
    private_class_method :schema?

    # Whether a text does anything with the class of the schema but call
    # `define` on it, or on what `[]` gives, which is one class for each
    # version: it may open the class, mix a module into it, or put another
    # class in its place, and no list of the ways would be whole. The module
    # ActiveRecord counts so where a text uses it as a value.
    # @rbs text: String
    #: (String) -> bool
    def self.handed?(text)
      return false unless text.include?("Schema") || text.include?("ActiveRecord")

      harmless = Set.new #: Set[Prism::Node]
      nodes = [] #: Array[Prism::Node]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        nodes << node
        harmless.merge(harmless_in(node))
        queue.concat(node.compact_child_nodes)
      end
      opened = nodes.any? { _1.is_a?(Prism::ModuleNode) && Implements.path(_1.constant_path) == "ActiveRecord" }
      nodes.any? { !harmless.include?(_1) && names?(_1, opened) }
    end
    private_class_method :handed?

    # The names right below the node that it uses in a way that changes
    # nothing: the schema's class in a call of `define`, and ActiveRecord as
    # the front of a longer name, as the module that a text opens, or as the
    # receiver of a call that hands it nothing.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.harmless_in(node)
      case node
      when Prism::ConstantPathNode, Prism::ConstantPathTargetNode then [node.parent].compact
      when Prism::ModuleNode then Implements.path(node.constant_path) == "ActiveRecord" ? [node.constant_path] : []
      when Prism::CallNode
        given = node.receiver or return []
        if node.name == :define && schema?(given)
          [given.is_a?(Prism::CallNode) ? given.receiver : given].compact
        elsif node.arguments.nil? && node.block.nil? && !HANDS_ON.include?(node.name) && Implements.path(given) == "ActiveRecord"
          [given]
        else
          []
        end
      else []
      end
    end
    private_class_method :harmless_in

    # Whether the node names the class or the module around it: by its path,
    # by its last name in a text that opens ActiveRecord, or in a string or a
    # symbol.
    # @rbs node: Prism::Node
    # @rbs opened: bool
    #: (Prism::Node, bool) -> bool
    def self.names?(node, opened)
      case node
      when Prism::ConstantPathNode, Prism::ConstantPathTargetNode then %w[ActiveRecord ActiveRecord::Schema].include?(spelled(node))
      when Prism::ConstantReadNode then node.name == :ActiveRecord || (opened && node.name == :Schema)
      when Prism::ConstantWriteNode, Prism::ConstantTargetNode then node.name == :ActiveRecord || (opened && node.name == :Schema)
      when Prism::StringNode, Prism::SymbolNode then SPELLED.match?(node.unescaped)
      else false
      end
    end
    private_class_method :names?

    # The name that a path spells, nil where it starts from an expression.
    # @rbs node: Prism::ConstantPathNode | Prism::ConstantPathTargetNode
    #: (Prism::ConstantPathNode | Prism::ConstantPathTargetNode) -> String?
    def self.spelled(node)
      parent = node.parent or return node.name.to_s
      above = Implements.path(parent)
      above && "#{above}::#{node.name}"
    end
    private_class_method :spelled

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
