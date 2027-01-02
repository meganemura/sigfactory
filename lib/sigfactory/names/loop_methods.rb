# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../redefined"
require_relative "../trees"
require_relative "../written_out"

module Sigfactory
  # The methods that a loop over a literal array of symbols in a class body
  # defines with `define_method`, written out as defs behind the loop.
  #
  #   class Order
  #     [:open, :paid].each do |name|
  #       define_method(:"#{name}?") { @state == name }
  #     end
  #   end
  #
  # becomes, on the same lines,
  #
  #   class Order
  #     [:open, :paid].each do |name|
  #       "_".to_sym
  #     end; def open?; @state == :open; end; def paid?; @state == :paid; end
  #   end
  #
  # It leaves the loop alone whenever the array is not a literal list of
  # symbols, the loop body holds anything besides `define_method` calls,
  # a name is computed from anything other than the loop parameter, two
  # generated names collide, a generated block reads or writes another outer
  # local or uses a construct whose meaning changes in a def, the loop is
  # the last statement of the class body, or the definitions in the texts
  # may redefine, prepend over, alias, or remove a generated method, `each`,
  # or `define_method`.
  #
  # It is pure: texts in, texts out, with every line kept. It knows Prism
  # and nothing of the checker, files, or Rails.
  module LoopMethods
    # A text that may hold a loop defining methods.
    MAY = /\bdefine_method\b/ #: Regexp
    # Owners whose `each` may be the one an Array literal runs.
    ARRAY_OWNERS = %w[Array Enumerable Object Kernel BasicObject].to_set.freeze #: Set[String]
    # Owners whose `define_method` may be the one a class body runs.
    MODULE_OWNERS = %w[Module Class Object Kernel BasicObject].to_set.freeze #: Set[String]
    # Owners whose definitions may reach any class's instance methods.
    GLOBAL_OWNERS = %w[Object Module Class Kernel BasicObject].to_set.freeze #: Set[String]

    # One loop in a class body whose `define_method` calls are candidates.
    Loop = Data.define(
      :path, #: String
      :owner, #: String
      :call, #: Prism::CallNode
      :definers, #: Array[Prism::CallNode]
      :names, #: Array[String]
      :codes #: Array[String]
    )

    # The texts that change, by path.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.of(texts)
      return {} if texts.each_value.none?(MAY) || texts.each_value.none?(/\beach\b/)

      trees = texts.filter_map { |path, text| (result = Trees.parse(text)).success? ? [path, result.value] : nil } #: Array[[String, Prism::Node]]
      return {} if trees.empty?

      unread = texts.except(*trees.map(&:first)).values.map(&:scrub)
      return {} if unread.any?(WrittenOut::COMPUTES)

      candidates = trees.flat_map { |path, tree| loops_in(tree, path, texts.fetch(path)) }
      return {} if candidates.empty?

      definitions = Redefined.definitions(texts)
      all_modules = module_names(trees)
      edits = Hash.new { |all, path| all[path] = [] } #: Hash[String, Array[WrittenOut::Edit]]

      candidates.each do |candidate|
        next if unread_mentions?(unread, candidate)
        next if redefined?(definitions, candidate, all_modules)

        at = candidate.call.location.end_offset
        edits[candidate.path] << WrittenOut::Edit.new(start: at, stop: at, text: "; #{candidate.codes.join("; ")}")
        text = texts.fetch(candidate.path)
        candidate.definers.each do |definer|
          wrapped = WrittenOut::Definer.new(node: definer, lines: definer.location.start_line..definer.location.end_line)
          edits[candidate.path].concat(WrittenOut.blanked(wrapped, text))
        end
      end

      changed = {} #: Hash[String, String]
      edits.each do |path, found|
        next_text = WrittenOut.changed(texts.fetch(path), found)
        changed[path] = next_text if Trees.parse(next_text).success?
      end
      changed
    end

    # Collect candidate loops directly inside class bodies.
    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs text: String
    # @rbs nesting: Array[String]
    #: (Prism::Node, String, String, ?Array[String]) -> Array[Loop]
    def self.loops_in(node, path, text, nesting = [])
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = next_nesting(node.constant_path, nesting)
        return [] unless inner

        body = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [] #: Array[Prism::Node]
        found = [] #: Array[Loop]
        owner = inner.join("::")
        body.each_with_index do |statement, index|
          if node.is_a?(Prism::ClassNode) && index < body.size - 1
            candidate = candidate_loop(statement, path, text, owner)
            found << candidate if candidate
          end
          found.concat(loops_in(statement, path, text, inner))
        end
        found
      when Prism::ProgramNode then loops_in(node.statements, path, text, nesting)
      when Prism::StatementsNode then node.body.flat_map { loops_in(_1, path, text, nesting) }
      else []
      end
    end
    private_class_method :loops_in

    # Resolve a static class or module constant path against the current nesting.
    # @rbs path_node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]?
    def self.next_nesting(path_node, nesting)
      return nesting + [path_node.name.to_s] if path_node.is_a?(Prism::ConstantReadNode)
      return nil unless path_node.is_a?(Prism::ConstantPathNode)

      slice = path_node.slice
      return nil unless slice.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)

      slice.start_with?("::") ? [slice.delete_prefix("::")] : nesting + [slice]
    end
    private_class_method :next_nesting

    # Build a candidate Loop when statement is a literal symbol array `each`
    # whose body contains only `define_method` calls expandable to defs.
    # @rbs statement: Prism::Node
    # @rbs path: String
    # @rbs text: String
    # @rbs owner: String
    #: (Prism::Node, String, String, String) -> Loop?
    def self.candidate_loop(statement, path, text, owner)
      return unless statement.is_a?(Prism::CallNode) && !statement.safe_navigation? && statement.name == :each
      return unless statement.arguments.nil? && WrittenOut.ends_line?(text, statement)

      receiver = statement.receiver
      return unless receiver.is_a?(Prism::ArrayNode) && !receiver.elements.empty?
      return unless receiver.elements.all?(Prism::SymbolNode)

      block = statement.block
      return unless block.is_a?(Prism::BlockNode)

      param = single_parameter(block.parameters)
      return unless param

      body = block.body
      return unless body.is_a?(Prism::StatementsNode) && !body.body.empty?

      definers = body.body.map { |inner| definer_call(inner, param) }
      return unless definers.all?

      typed_definers = definers.compact
      names = [] #: Array[String]
      codes = [] #: Array[String]
      receiver.elements.each do |element|
        next unless element.is_a?(Prism::SymbolNode)

        values = { param => element.unescaped }
        typed_definers.each do |definer|
          pair = WrittenOut.from_block(definer, values) or return nil
          made_names, code = pair
          names.concat(made_names)
          codes << code
        end
      end
      return if names.empty? || names.uniq.size != names.size
      return unless names.all? { WrittenOut::DEFINABLE.match?(_1) }

      Loop.new(path:, owner:, call: statement, definers: typed_definers, names:, codes:)
    end
    private_class_method :candidate_loop

    # Return the parameter name when block parameters declare exactly one
    # required local and no block-local variables.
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

    # Match a `define_method(name) { ... }` call whose name depends only on
    # literals and the loop parameter.
    # @rbs node: Prism::Node
    # @rbs param: Symbol
    #: (Prism::Node, Symbol) -> Prism::CallNode?
    def self.definer_call(node, param)
      return unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && node.name == :define_method
      return unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      first, *rest = node.arguments&.arguments || []
      return unless first && rest.empty? && node.block.is_a?(Prism::BlockNode)
      return unless name_node?(first, param)

      node
    end
    private_class_method :definer_call

    # @rbs node: Prism::Node
    # @rbs param: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.name_node?(node, param)
      case node
      when Prism::SymbolNode, Prism::StringNode then true
      when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        node.parts.all? do |part|
          part.is_a?(Prism::StringNode) || Redefined.slot_local(part) == param
        end
      else false
      end
    end
    private_class_method :name_node?

    # @rbs unread: Array[String]
    # @rbs candidate: Loop
    #: (Array[String], Loop) -> bool
    def self.unread_mentions?(unread, candidate)
      return false if unread.empty?

      owner_last = candidate.owner.split("::").last.to_s
      words = [owner_last, "define_method", "each", *candidate.names].uniq
      unread.any? { |text| words.any? { |word| text.match?(/\b#{Regexp.escape(word)}/) } }
    end
    private_class_method :unread_mentions?

    # @rbs definitions: Array[Redefined::Definition]
    # @rbs candidate: Loop
    # @rbs all_modules: Set[String]
    #: (Array[Redefined::Definition], Loop, Set[String]) -> bool
    def self.redefined?(definitions, candidate, all_modules)
      own = candidate.definers.to_set { [candidate.path, _1.location.start_offset] }
      owner_last = candidate.owner.split("::").last.to_s

      definitions.any? do |defn|
        next false if own.include?([defn.path, defn.offset])

        if defn.singleton != true && matches_any?(defn, ["each"]) && reaches_any?(defn, ARRAY_OWNERS, all_modules)
          next true
        end
        if matches_any?(defn, ["define_method"]) && reaches_any?(defn, MODULE_OWNERS, all_modules)
          next true
        end
        next false if defn.singleton == true
        next false unless matches_any?(defn, candidate.names)

        reaches_target?(defn, candidate.owner, owner_last)
      end
    end
    private_class_method :redefined?

    # @rbs defn: Redefined::Definition
    # @rbs targets: Array[String]
    #: (Redefined::Definition, Array[String]) -> bool
    def self.matches_any?(defn, targets)
      names = defn.names
      return true if names.nil?

      names.any? do |entry|
        targets.any? { |target| entry.is_a?(Regexp) ? entry.match?(target) : entry == target }
      end
    end
    private_class_method :matches_any?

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

    # @rbs defn: Redefined::Definition
    # @rbs owner: String
    # @rbs owner_last: String
    #: (Redefined::Definition, String, String) -> bool
    def self.reaches_target?(defn, owner, owner_last)
      owners = defn.owners
      return true if owners.nil?

      owners.any? do |entry|
        last = entry.split("::").last.to_s
        entry == owner || last == owner_last || GLOBAL_OWNERS.include?(last) || entry == Redefined::OBJECT || entry.match?(/[^\w:]/)
      end
    end
    private_class_method :reaches_target?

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
