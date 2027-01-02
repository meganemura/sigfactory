# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../redefined"
require_relative "../trees"
require_relative "../written_out"

module Sigfactory
  # Expands `each` over a literal array of literal hashes whose parameter is
  # passed only through `**param` into explicit keyword calls, one per hash,
  # keeping each line and the returned array value (including element identity).
  #
  #   [{ name: "tea" }, { name: "cup", tags: ["gift"] }].each { |row| Order.new(**row) }
  #
  # becomes, on the same line,
  #
  #   [(__sf_kw_0_0_0 = "tea"; __sf_kw_0_0 = { name: __sf_kw_0_0_0 }; Order.new(name: __sf_kw_0_0_0); __sf_kw_0_0), (__sf_kw_0_1_0 = "cup"; __sf_kw_0_1_1 = ["gift"]; __sf_kw_0_1 = { name: __sf_kw_0_1_0, tags: __sf_kw_0_1_1 }; Order.new(name: __sf_kw_0_1_0, tags: __sf_kw_0_1_1); __sf_kw_0_1)]
  #
  # It leaves the loop alone whenever the receiver is not a non-empty literal
  # array of literal hashes with unique identifier symbol keys and pure static
  # values, the block parameter is used or written anywhere outside a sole
  # `**param` argument of a call, the block contains frames or control-flow
  # jumps, the loop spans multiple lines, or `each` / `to_hash` may be
  # redefined.
  #
  # It is pure: texts in, texts out. It knows Prism and nothing of the checker,
  # files, or Rails.
  module KeywordSplatRows
    # A text that may hold a double-splat call inside an `each`.
    MAY = /\*\*/ #: Regexp
    # Owners whose `each` may answer on an Array literal.
    ARRAY_OWNERS = %w[Array Enumerable Object Kernel BasicObject].to_set.freeze #: Set[String]
    # Owners whose `to_hash` may answer when splatting a Hash.
    HASH_OWNERS = %w[Hash Object Kernel BasicObject].to_set.freeze #: Set[String]
    # Identifier-shaped symbol keys safe to print as `key: value` (`?`/`!` are syntax errors in Ruby).
    KEY_NAME = /\A[a-z_]\w*\z/ #: Regexp
    # Nodes that cannot be moved into sequential expressions or duplicated safely.
    BLOCKED = [
      Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode, Prism::ReturnNode,
      Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode,
      Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
      Prism::FlipFlopNode
    ].freeze #: Array[Class]
    # Words whose presence lets code observe synthetic locals, frames, or `:each` calls.
    OBSERVED = /\b(?:#{WrittenOut::FRAMES.map { Regexp.escape(_1.to_s) }.join("|")}|TracePoint)\b/ #: Regexp
    # Prefix for synthetic locals introduced by expansion.
    PREFIX = "__sf_kw_" #: String

    # One `**param` occurrence that can be rewritten per hash element.
    SplatSite = Data.define(
      :splat, #: Prism::AssocSplatNode
      :replace_start, #: Integer
      :replace_end #: Integer
    )

    # The texts that change, by path.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.of(texts)
      return {} if texts.each_value.none?(MAY) || texts.each_value.none?(/\beach\b/)
      return {} if texts.each_value.any?(OBSERVED)

      trees = texts.filter_map { |path, text| (result = Trees.parse(text)).success? ? [path, result.value] : nil } #: Array[[String, Prism::Node]]
      return {} if trees.empty?

      unread = texts.except(*trees.map(&:first)).values.map(&:scrub)
      return {} if unread.any?(WrittenOut::COMPUTES) || unread.any?(/\b(?:each|to_hash)\b/)

      definitions = Redefined.definitions(texts)
      all_modules = module_names(trees)
      return {} if replaced?(definitions, all_modules) || visibility_changed?(trees, all_modules)

      # Avoid colliding with any existing identifier in the codebase.
      counter = [0] #: Array[Integer]
      prefix = fresh_prefix(texts)
      changed = {} #: Hash[String, String]
      trees.each do |path, tree|
        text = texts.fetch(path)
        edits = collect_edits(tree, text, prefix, counter)
        next if edits.empty?

        next_text = WrittenOut.changed(text, edits)
        changed[path] = next_text if Trees.parse(next_text).success?
      end
      changed
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String
    def self.fresh_prefix(texts)
      prefix = PREFIX.dup
      prefix << "_" while texts.each_value.any? { _1.include?(prefix) }
      prefix
    end
    private_class_method :fresh_prefix

    # @rbs definitions: Array[Redefined::Definition]
    # @rbs all_modules: Set[String]
    #: (Array[Redefined::Definition], Set[String]) -> bool
    def self.replaced?(definitions, all_modules)
      definitions.any? do |defn|
        next false if defn.singleton == true

        (matches_name?(defn, "each") && reaches_any?(defn, ARRAY_OWNERS, all_modules)) ||
          (matches_name?(defn, "to_hash") && reaches_any?(defn, HASH_OWNERS, all_modules))
      end
    end
    private_class_method :replaced?

    # @rbs defn: Redefined::Definition
    # @rbs target: String
    #: (Redefined::Definition, String) -> bool
    def self.matches_name?(defn, target)
      names = defn.names
      return true if names.nil?

      names.any? { |entry| entry.is_a?(Regexp) ? entry.match?(target) : entry == target }
    end
    private_class_method :matches_name?

    # @rbs defn: Redefined::Definition
    # @rbs base_owners: Set[String]
    # @rbs all_modules: Set[String]
    #: (Redefined::Definition, Set[String], Set[String]) -> bool
    def self.reaches_any?(defn, base_owners, all_modules)
      owners = defn.owners
      return true if owners.nil?

      owners.any? do |owner|
        last = owner.split("::").last.to_s
        base_owners.include?(last) || all_modules.include?(last) || owner == Redefined::OBJECT || owner.match?(/[^\w:]/)
      end
    end
    private_class_method :reaches_any?

    # @rbs node: Prism::Node
    # @rbs text: String
    # @rbs prefix: String
    # @rbs counter: Array[Integer]
    #: (Prism::Node, String, String, Array[Integer]) -> Array[WrittenOut::Edit]
    def self.collect_edits(node, text, prefix, counter)
      replacement = expand_call(node, text, prefix, counter)
      if replacement
        return [WrittenOut::Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: replacement)]
      end

      node.compact_child_nodes.flat_map { collect_edits(_1, text, prefix, counter) }
    end
    private_class_method :collect_edits

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs all_modules: Set[String]
    #: (Array[[String, Prism::Node]], Set[String]) -> bool
    def self.visibility_changed?(trees, all_modules)
      targets = ARRAY_OWNERS | HASH_OWNERS | all_modules
      trees.any? do |_, tree|
        visibility_in?(tree, [], targets)
      end
    end
    private_class_method :visibility_changed?

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs targets: Set[String]
    #: (Prism::Node, Array[String], Set[String]) -> bool
    def self.visibility_in?(node, nesting, targets)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        name = node.constant_path.slice.split("::").last.to_s
        next_nesting = nesting + [name]
        return node.compact_child_nodes.any? { visibility_in?(_1, next_nesting, targets) }
      end
      if node.is_a?(Prism::CallNode) && %i[private protected].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        args = node.arguments&.arguments || []
        named = args.any? { |arg| (arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)) && %w[each to_hash].include?(arg.unescaped) }
        return true if named
        return true if args.empty? && nesting.any? { targets.include?(_1) }
      end
      node.compact_child_nodes.any? { visibility_in?(_1, nesting, targets) }
    end
    private_class_method :visibility_in?

    # @rbs node: Prism::Node
    # @rbs text: String
    # @rbs prefix: String
    # @rbs counter: Array[Integer]
    #: (Prism::Node, String, String, Array[Integer]) -> String?
    def self.expand_call(node, text, prefix, counter)
      return unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && node.name == :each
      return unless node.arguments.nil? && node.location.start_line == node.location.end_line

      receiver = node.receiver
      return unless receiver.is_a?(Prism::ArrayNode) && !receiver.elements.empty?

      rows = receiver.elements.map { literal_hash(_1) }
      return unless rows.all?

      typed_rows = rows.compact
      block = node.block
      return unless block.is_a?(Prism::BlockNode)

      param = single_parameter(block.parameters)
      body = block.body
      return unless param && body

      sites = valid_sites(body, param, text)
      return unless sites && !sites.empty?

      id = counter[0]
      counter[0] = id + 1
      body_base = body.location.start_offset
      body_slice = body.location.slice

      expanded = typed_rows.each_with_index.map do |pairs, row_index|
        bindings = [] #: Array[String]
        hash_parts = [] #: Array[String]
        kw_parts = [] #: Array[String]
        pairs.each_with_index do |(key, value_node), pair_index|
          var = "#{prefix}#{id}_#{row_index}_#{pair_index}"
          bindings << "#{var} = #{value_node.location.slice}"
          hash_parts << "#{key}: #{var}"
          kw_parts << "#{key}: #{var}"
        end
        hash_var = "#{prefix}#{id}_#{row_index}"
        hash_expr = "#{hash_var} = { #{hash_parts.join(", ")} }"
        kw_text = kw_parts.join(", ")

        body_edits = sites.map do |site|
          if kw_text.empty?
            WrittenOut::Edit.new(start: site.replace_start - body_base, stop: site.replace_end - body_base, text: "")
          else
            WrittenOut::Edit.new(start: site.splat.location.start_offset - body_base, stop: site.splat.location.end_offset - body_base, text: kw_text)
          end
        end
        call_body = WrittenOut.changed(body_slice, body_edits)
        "(#{[*bindings, hash_expr, call_body, hash_var].join("; ")})"
      end

      result = "[#{expanded.join(", ")}]"
      result unless result.include?("\n")
    end
    private_class_method :expand_call

    # Extract `[key, value_node]` pairs from a literal hash with unique
    # identifier symbol keys and pure static literal values.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[String, Prism::Node]]?
    def self.literal_hash(node)
      return unless node.is_a?(Prism::HashNode)

      seen = Set.new #: Set[String]
      pairs = [] #: Array[[String, Prism::Node]]
      node.elements.each do |element|
        return unless element.is_a?(Prism::AssocNode)
        return unless (key = element.key).is_a?(Prism::SymbolNode)

        name = key.unescaped
        return unless name.match?(KEY_NAME) && seen.add?(name)
        return unless pure_value?(element.value)

        pairs << [name, element.value]
      end
      pairs
    end
    private_class_method :literal_hash

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.pure_value?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode,
           Prism::NilNode, Prism::TrueNode, Prism::FalseNode
        true
      when Prism::ArrayNode
        node.elements.all? { pure_value?(_1) }
      when Prism::HashNode
        seen = Set.new #: Set[String]
        node.elements.all? do |element|
          element.is_a?(Prism::AssocNode) &&
            element.key.is_a?(Prism::SymbolNode) &&
            seen.add?(element.key.unescaped) &&
            pure_value?(element.value)
        end
      else
        false
      end
    end
    private_class_method :pure_value?

    # @rbs parameters: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.single_parameter(parameters)
      return unless parameters.is_a?(Prism::BlockParametersNode) && parameters.locals.empty?

      inner = parameters.parameters
      return unless inner.is_a?(Prism::ParametersNode)
      return unless inner.requireds.size == 1 && inner.requireds.first.is_a?(Prism::RequiredParameterNode)
      return unless inner.optionals.empty? && inner.rest.nil? && inner.posts.empty?
      return unless inner.keywords.empty? && inner.keyword_rest.nil? && inner.block.nil?

      first = inner.requireds.first
      first.name if first.is_a?(Prism::RequiredParameterNode)
    end
    private_class_method :single_parameter

    # Return every `**param` site inside body if `param` is never read, written,
    # or captured anywhere else and the body contains no blocked construct or
    # local variable write that would leak out of the block scope.
    # @rbs body: Prism::Node
    # @rbs param: Symbol
    # @rbs text: String
    #: (Prism::Node, Symbol, String) -> Array[SplatSite]?
    def self.valid_sites(body, param, text)
      sites = [] #: Array[SplatSite]
      allowed_reads = Set.new #: Set[Integer]
      ok = scan_body(body, param, 0, nil, nil, nil, sites, allowed_reads, text)
      return unless ok

      sites
    end
    private_class_method :valid_sites

    # @rbs node: Prism::Node
    # @rbs param: Symbol
    # @rbs level: Integer
    # @rbs parent: Prism::Node?
    # @rbs grandparent: Prism::Node?
    # @rbs great_grandparent: Prism::Node?
    # @rbs sites: Array[SplatSite]
    # @rbs allowed_reads: Set[Integer]
    # @rbs text: String
    #: (Prism::Node, Symbol, Integer, Prism::Node?, Prism::Node?, Prism::Node?, Array[SplatSite], Set[Integer], String) -> bool
    def self.scan_body(node, param, level, parent, grandparent, great_grandparent, sites, allowed_reads, text)
      return false if BLOCKED.any? { node.is_a?(_1) }
      return false if node.is_a?(Prism::InterpolatedRegularExpressionNode) && node.once?
      return false if node.is_a?(Prism::CallNode) && WrittenOut::FRAMES.include?(node.name)

      # Block-local writes would leak into the enclosing scope and share state across iterations.
      if node.respond_to?(:depth) && !node.is_a?(Prism::LocalVariableReadNode) && node.public_send(:depth) == level
        return false
      end

      if node.is_a?(Prism::AssocSplatNode)
        value = node.value
        if value.is_a?(Prism::LocalVariableReadNode) && value.name == param && value.depth == level
          return false unless parent.is_a?(Prism::KeywordHashNode) && parent.elements.size == 1
          return false unless grandparent.is_a?(Prism::ArgumentsNode)
          return false unless great_grandparent.is_a?(Prism::CallNode)
          return false unless great_grandparent.opening == "(" && great_grandparent.closing == ")"
          return false if great_grandparent.block.is_a?(Prism::BlockArgumentNode)
          # Reject trailing commas such as `f(**row,)` where erasing `**row` would leave `f(,)`.
          return false if text.byteslice(node.location.end_offset..).to_s.b.match?(/\A[ \t]*,/n)

          all_args = grandparent.arguments
          index = all_args.index(parent) or return false
          prev = all_args[index - 1]
          replace_start = index.positive? && prev ? prev.location.end_offset : node.location.start_offset
          sites << SplatSite.new(splat: node, replace_start:, replace_end: node.location.end_offset)
          allowed_reads << value.location.start_offset
          return true
        end
      end

      if node.is_a?(Prism::LocalVariableReadNode) && node.name == param && node.depth == level
        return allowed_reads.include?(node.location.start_offset)
      end

      if node.respond_to?(:depth) && node.respond_to?(:name) && node.public_send(:name) == param && node.public_send(:depth) == level
        return false
      end

      inner_level = node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) ? level + 1 : level
      node.compact_child_nodes.all? do |child|
        scan_body(child, param, inner_level, node, parent, grandparent, sites, allowed_reads, text)
      end
    end
    private_class_method :scan_body

    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> Set[String]
    def self.module_names(trees)
      names = Set.new #: Set[String]
      trees.each do |_, tree|
        stack = [tree] #: Array[Prism::Node]
        until stack.empty?
          node = stack.pop
          next unless node

          names << node.name.to_s if node.is_a?(Prism::ModuleNode)
          stack.concat(node.compact_child_nodes)
        end
      end
      names
    end
    private_class_method :module_names
  end
end
