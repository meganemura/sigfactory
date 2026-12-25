# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require_relative "app_paths"

module Sigfactory
  # The loads that run the files of a list, as the block of rake_tasks in an
  # engine does with its own tasks:
  #
  #   Dir[File.join(__dir__, "tasks/**/*.rake")].each { |file| load file }
  #
  # Pure: the texts of the app in, each such load by its offset with the
  # pattern of its files from the app's root out. The caller lists the files,
  # and says of a load that it shows what it runs only where each one is a
  # text. A list that the text gives in another form, a block that does more
  # than the load, and a list whose `Dir` or `each` a text may have changed
  # give no pattern. It knows Prism and nothing of files.
  class ListedLoads
    # The calls that put methods behind the ones that Array has itself.
    BEHIND = %i[include extend].freeze #: Array[Symbol]
    # The calls that give the same files in another order.
    SAME = %i[sort to_a].freeze #: Array[Symbol]
    # What a text may call on Dir with no change to it.
    READS = %i[[] glob exist? empty? pwd getwd chdir mktmpdir tmpdir entries children each_child foreach home mkdir rmdir delete unlink open].freeze #: Array[Symbol]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, Hash[Integer, String]]
    def self.of(texts)
      wanted = texts.select { |_, text| text.match?(/\bload\b/) && text.match?(/\bDir\b/) }
      return {} if wanted.empty?

      own = nil #: Set[String]?
      defined = ->(name) { (own ||= AppPaths.defined(texts.values.map { Trees.of(_1).value })).include?(name) } #: ^(String) -> bool
      found = wanted.to_h { |path, text| [path, loads(path, Trees.of(text).value, defined)] }.reject { _2.empty? }
      return {} if found.empty? || %w[Dir Array].any? { defined.(_1) } || texts.each_value.any? { |text| changes?(text) }

      found
    end

    # @rbs path: String
    # @rbs tree: Prism::Node
    # @rbs own: ^(String) -> bool
    #: (String, Prism::Node, ^(String) -> bool) -> Hash[Integer, String]
    def self.loads(path, tree, own)
      Trees.nodes(tree).each_with_object({}) do |node, found| #$ Hash[Integer, String]
        next unless node.is_a?(Prism::CallNode) && node.name == :each && node.arguments.nil? && (load = only_load(node.block)) && (given = listed(node.receiver))

        pattern = AppPaths.new(path, tree, own:, linked: true).placed(given)
        found[load.location.start_offset] = pattern if pattern && !pattern.start_with?("..") && !pattern.match?(/\.\.|\A[^\/]*[*?\[{\\]/)
      end
    end
    private_class_method :loads

    # What the list is made from: `Dir[pattern]` or `Dir.glob(pattern)`.
    #: (Prism::Node?) -> Prism::Node?
    def self.listed(list)
      return unless list.is_a?(Prism::CallNode) && list.block.nil? && !list.safe_navigation?

      given = list.arguments&.arguments || []
      return given.empty? ? listed(list.receiver) : nil if SAME.include?(list.name)

      given.first if given.size == 1 && %i[[] glob].include?(list.name) && %w[Dir ::Dir].include?(list.receiver&.slice)
    end
    private_class_method :listed

    # The load of Ruby's own that is all that the block does with its one value.
    #: (Prism::Node?) -> Prism::CallNode?
    def self.only_load(block)
      return unless block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode) && body.body.size == 1

      load = body.body.first
      return unless load.is_a?(Prism::CallNode) && load.name == :load && load.block.nil? && (load.receiver.nil? || %w[Kernel ::Kernel].include?(load.receiver&.slice))

      given = load.arguments&.arguments || []
      value = given.first
      return unless given.size == 1

      case parameters = block.parameters
      when Prism::ItParametersNode then load if value.is_a?(Prism::ItLocalVariableReadNode)
      when Prism::NumberedParametersNode then load if parameters.maximum == 1 && value.is_a?(Prism::LocalVariableReadNode)
      when Prism::BlockParametersNode
        inside = parameters.parameters
        only = inside&.requireds&.first
        load if inside && inside.compact_child_nodes.size == 1 && parameters.locals.empty? && only.is_a?(Prism::RequiredParameterNode) &&
                value.is_a?(Prism::LocalVariableReadNode) && value.name == only.name
      end
    end
    private_class_method :only_load

    # Whether the text does anything with Dir but what is known to leave it as
    # it is (a stub, a name of its own), or gives Array, whose `each` runs the
    # block, other methods.
    #: (String) -> bool
    def self.changes?(text)
      return false unless text.match?(/\b(?:Dir|Array)\b/)

      quiet = Set.new.compare_by_identity #: Set[Prism::Node?]
      Trees.nodes(Trees.of(text).value).any? do |node|
        case node
        when Prism::CallNode
          on = node.receiver&.slice.to_s.delete_prefix("::")
          quiet << node.receiver if on == "Dir" && READS.include?(node.name)
          (on == "Array" && (AppPaths::OPENERS + AppPaths::STUBS - BEHIND).include?(node.name)) ||
            ((node.name == :refine || AppPaths::FOR.include?(node.name)) && node.arguments&.arguments&.first&.slice.to_s.delete_prefix("::") == "Array")
        when Prism::ConstantReadNode then !quiet.include?(node) && node.name == :Dir
        when Prism::ConstantPathNode then !quiet.include?(node) && node.parent.nil? && node.name == :Dir
        when Prism::SymbolNode, Prism::StringNode then node.unescaped.b.delete_prefix("::") == "Dir"
        else false
        end
      end
    end
    private_class_method :changes?
  end
end
