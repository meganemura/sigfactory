# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../redefined"
require_relative "../trees"
require_relative "../written_out"

module Sigfactory
  # Rewrites literal-key `fetch` calls on a private, unshared instance of a
  # closed `Hash`-backed memoizing cache (`@values[key] ||= yield`) into
  # per-key memoized instance variables on the owning class.
  #
  #   class Shop
  #     def initialize = @cache = Cache.new
  #     def size = @cache.fetch("size") { 3 }
  #     def motto = @cache.fetch("motto") { "fresh tea" }
  #   end
  #
  # becomes, on the same lines,
  #
  #   class Shop
  #     def initialize = @cache = Cache.new
  #     def size = (@__sf_c0_0 ||= (3))
  #     def motto = (@__sf_c0_1 ||= ("fresh tea"))
  #   end
  #
  # Two calls using the same literal key map to the same synthetic ivar, so
  # their value types join (`::Integer | ::String`) rather than trusting a
  # bogus generic signature. Any non-literal key, escaping cache ivar, block
  # local write, control-flow jump, extra cache method, or redefinition of
  # `[]`, `[]=`, or the cache class leaves the owner untouched.
  #
  # It never hardcodes class, method, or ivar names. It is pure: texts in,
  # texts out, with every line kept. It knows Prism and nothing of the checker,
  # files, or Rails.
  module TypedCache
    # Methods whose redefinition anywhere breaks the cache's Hash lookup, assignment, or allocation.
    GUARDED = %w[[] []= hash eql? new method_missing respond_to_missing?].to_set.freeze #: Set[String]
    # Owners whose redefinition may affect Hash, String, Symbol, or Object.
    BASE_OWNERS = %w[Hash String Symbol Integer Float Object Module Class Kernel BasicObject].to_set.freeze #: Set[String]
    # Calls that may observe synthetic ivars, mutate the cache, or alter behavior dynamically.
    FORBIDDEN_CALLS = %i[
      eval instance_eval module_eval class_eval instance_exec class_exec module_exec
      send __send__ public_send const_set remove_const const_get
      instance_variable_get instance_variable_set instance_variables
      remove_instance_variable instance_variable_defined?
      freeze dup clone inspect
      define_singleton_method define_method singleton_class
      binding local_variables caller caller_locations
      require require_relative load autoload
      private_class_method public_class_method
      refine using alias_method undef_method remove_method
      TracePoint Marshal
    ].to_set.freeze #: Set[Symbol]
    # Nodes whose meaning changes or that cannot safely move out of a block.
    BLOCKED = [
      Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode, Prism::ReturnNode,
      Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode,
      Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
      Prism::FlipFlopNode, Prism::BeginNode, Prism::DefinedNode
    ].freeze #: Array[Class]
    # Prefix for synthetic per-key memoized instance variables.
    PREFIX = "@__sf_c" #: String

    # A closed cache class matching `initialize: @ivar = {}` and `fetch(k): @ivar[k] ||= yield`.
    CacheClass = Data.define(
      :owner, #: String -- top-level class name
      :fetch, #: String -- memoizing fetch method name
      :ivar #: Symbol -- backing Hash instance variable
    )

    # One safe `fetch` call site on an owning class's private cache ivar.
    CallSite = Data.define(
      :path, #: String
      :key, #: [String, String, String] -- [kind, unescaped, encoding]
      :call, #: Prism::CallNode
      :body #: Prism::Node
    )

    # The texts that change, by path.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.of(texts)
      return {} if texts.each_value.none?(/\byield\b/) || texts.each_value.none?(/\|\|=/)

      trees = texts.filter_map { |path, text| (result = Trees.parse(text)).success? ? [path, result.value] : nil } #: Array[[String, Prism::Node]]
      return {} if trees.empty?

      unread = texts.except(*trees.map(&:first)).values.map(&:scrub)
      return {} if unread.any?(WrittenOut::COMPUTES) || unread.any?(/\b(?:instance_variable|fetch|yield)\b/)

      return {} if unsafe_program?(trees, texts)

      definitions = Redefined.definitions(texts)
      all_modules = module_names(trees)
      all_classes, nested_classes = class_defs(trees)
      return {} if guarded_redefined?(definitions)
      return {} if visibility_changed?(trees, all_modules)

      caches = trees.flat_map { |_, tree| caches_in(tree) }
      caches = caches.select { |cache| unique_cache?(cache, all_classes, nested_classes, trees, definitions) }
      return {} if caches.empty?

      return {} if dynamic_subclass_or_alias?(trees, caches.to_set(&:owner))

      prefix = fresh_prefix(texts)
      owner_index = 0
      edits = Hash.new { |all, path| all[path] = [] } #: Hash[String, Array[WrittenOut::Edit]]

      trees.each do |_, tree|
        each_class_owner(tree) do |owner_node, owner_name|
          next unless all_classes[owner_name] == 1 && !nested_classes.include?(owner_name)
          next if subclassed_or_mixed?(owner_name, trees)
          next if owner_defs_reopened?(owner_node, owner_name, definitions)
          next if constant_aliased?(trees, owner_name)

          caches.each do |cache|
            sites = owner_cache_sites(owner_node, owner_name, cache, trees)
            next unless sites && !sites.empty?

            key_ids = {} #: Hash[[String, String, String], String]
            planned = [] #: Array[[String, WrittenOut::Edit]]
            all_fit = sites.all? do |site|
              ivar_name = (key_ids[site.key] ||= "#{prefix}#{owner_index}_#{key_ids.size}")
              body_slice = site.body.location.slice
              replacement = "(#{ivar_name} ||= (#{body_slice}))"
              # Keep line counts intact; skip the entire owner if any call does not fit.
              next false if replacement.count("\n") != site.call.location.slice.count("\n")

              planned << [site.path, WrittenOut::Edit.new(
                start: site.call.location.start_offset,
                stop: site.call.location.end_offset,
                text: replacement
              )]
              true
            end
            next unless all_fit

            planned.each { |path, edit| edits[path] << edit }
            owner_index += 1
          end
        end
      end

      changed = {} #: Hash[String, String]
      edits.each do |path, found|
        next if found.empty?

        next_text = WrittenOut.changed(texts.fetch(path), found)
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

    # @rbs texts: Hash[String, String]
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]], Hash[String, String]) -> bool
    def self.unsafe_program?(trees, texts)
      return true if texts.each_value.any?(/\b(?:TracePoint|ObjectSpace|Marshal)\b/)

      trees.any? do |_, tree|
        each_node(tree).any? do |node|
          node.is_a?(Prism::SingletonClassNode) ||
            (node.is_a?(Prism::DefNode) && !node.receiver.nil?) ||
            (node.is_a?(Prism::CallNode) && FORBIDDEN_CALLS.include?(node.name)) ||
            (node.is_a?(Prism::CallNode) && node.name == :new && node.receiver.is_a?(Prism::ConstantReadNode) && %i[Class Module].include?(node.receiver.name)) ||
            constant_write?(node)
        end
      end
    end
    private_class_method :unsafe_program?

    # Reject any constant write touching a base class or aliasing one.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.constant_write?(node)
      return false unless node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantPathWriteNode) ||
                          node.is_a?(Prism::ConstantOrWriteNode) || node.is_a?(Prism::ConstantAndWriteNode) ||
                          node.is_a?(Prism::ConstantOperatorWriteNode)

      name = if node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) ||
                node.is_a?(Prism::ConstantAndWriteNode) || node.is_a?(Prism::ConstantOperatorWriteNode)
               node.name.to_s
             else
               node.target.slice.split("::").last.to_s
             end
      return true if BASE_OWNERS.include?(name)

      val = node.respond_to?(:value) ? node.public_send(:value) : nil
      val.is_a?(Prism::ConstantReadNode) && BASE_OWNERS.include?(val.name.to_s)
    end
    private_class_method :constant_write?

    # Reject constant aliases pointing at any cache class.
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs cache_names: Set[String]
    #: (Array[[String, Prism::Node]], Set[String]) -> bool
    def self.dynamic_subclass_or_alias?(trees, cache_names)
      cache_names.any? { |name| constant_aliased?(trees, name) }
    end
    private_class_method :dynamic_subclass_or_alias?

    # Reject any constant write targeting or reading `name` (aliasing or shadowing).
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs name: String
    #: (Array[[String, Prism::Node]], String) -> bool
    def self.constant_aliased?(trees, name)
      trees.any? do |_, tree|
        each_node(tree).any? do |node|
          next false unless node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantPathWriteNode) ||
                            node.is_a?(Prism::ConstantOrWriteNode) || node.is_a?(Prism::ConstantAndWriteNode) ||
                            node.is_a?(Prism::ConstantOperatorWriteNode)

          written = if node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) ||
                       node.is_a?(Prism::ConstantAndWriteNode) || node.is_a?(Prism::ConstantOperatorWriteNode)
                      node.name.to_s
                    else
                      node.target.slice.split("::").last.to_s
                    end
          next true if written == name

          val = node.respond_to?(:value) ? node.public_send(:value) : nil
          val.is_a?(Prism::Node) && val.slice.delete_prefix("::") == name
        end
      end
    end
    private_class_method :constant_aliased?

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[CacheClass]
    def self.caches_in(tree)
      body = tree.is_a?(Prism::ProgramNode) ? tree.statements.body : [] #: Array[Prism::Node]
      body.filter_map do |node|
        next unless node.is_a?(Prism::ClassNode) && node.superclass.nil?
        next unless node.constant_path.is_a?(Prism::ConstantReadNode)
        next unless node.body.is_a?(Prism::StatementsNode)

        defs = node.body.body
        next unless defs.size == 2 && defs.all?(Prism::DefNode)

        init_def = defs.find { _1.is_a?(Prism::DefNode) && _1.name == :initialize }
        next unless init_def.is_a?(Prism::DefNode) && init_def.parameters.nil?

        ivar = empty_hash_init(init_def.body) or next
        fetch_def = defs.find { !_1.equal?(init_def) }
        next unless fetch_def.is_a?(Prism::DefNode) && memo_fetch_def?(fetch_def, ivar)

        CacheClass.new(owner: node.constant_path.name.to_s, fetch: fetch_def.name.to_s, ivar:)
      end
    end
    private_class_method :caches_in

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.empty_hash_init(body)
      stmt = single_statement(body)
      return unless stmt.is_a?(Prism::InstanceVariableWriteNode)
      return unless stmt.value.is_a?(Prism::HashNode) && stmt.value.elements.empty?

      stmt.name
    end
    private_class_method :empty_hash_init

    # Matches `def fetch(key) = @ivar[key] ||= yield`.
    # @rbs node: Prism::DefNode
    # @rbs ivar: Symbol
    #: (Prism::DefNode, Symbol) -> bool
    def self.memo_fetch_def?(node, ivar)
      params = node.parameters or return false
      return false unless params.requireds.size == 1 && params.requireds.first.is_a?(Prism::RequiredParameterNode)
      return false unless params.optionals.empty? && params.rest.nil? && params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?

      key_param = params.requireds.first
      return false unless key_param.is_a?(Prism::RequiredParameterNode)

      stmt = single_statement(node.body)
      return false unless stmt.is_a?(Prism::IndexOrWriteNode)
      return false unless stmt.receiver.is_a?(Prism::InstanceVariableReadNode) && stmt.receiver.name == ivar

      args = stmt.arguments&.arguments || []
      first = args.first
      return false unless args.size == 1 && first.is_a?(Prism::LocalVariableReadNode) && first.name == key_param.name

      stmt.value.is_a?(Prism::YieldNode) && stmt.value.arguments.nil?
    end
    private_class_method :memo_fetch_def?

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.single_statement(body)
      return body unless body.is_a?(Prism::StatementsNode)

      body.body.size == 1 ? body.body.first : nil
    end
    private_class_method :single_statement

    # @rbs cache: CacheClass
    # @rbs all_classes: Hash[String, Integer]
    # @rbs nested_classes: Set[String]
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs definitions: Array[Redefined::Definition]
    #: (CacheClass, Hash[String, Integer], Set[String], Array[[String, Prism::Node]], Array[Redefined::Definition]) -> bool
    def self.unique_cache?(cache, all_classes, nested_classes, trees, definitions)
      return false unless all_classes[cache.owner] == 1 && !nested_classes.include?(cache.owner)

      cache_defs = definitions.count do |d|
        owners = d.owners
        owners.nil? || owners.any? { |o| o.delete_prefix("::") == cache.owner }
      end
      return false unless cache_defs == 2
      return false if subclassed_or_mixed?(cache.owner, trees)

      true
    end
    private_class_method :unique_cache?

    # @rbs name: String
    # @rbs trees: Array[[String, Prism::Node]]
    #: (String, Array[[String, Prism::Node]]) -> bool
    def self.subclassed_or_mixed?(name, trees)
      trees.any? do |_, tree|
        each_node(tree).any? do |node|
          (node.is_a?(Prism::ClassNode) && node.superclass && node.superclass.slice.delete_prefix("::") == name) ||
            (node.is_a?(Prism::CallNode) && %i[include prepend extend].include?(node.name) && (
              (node.arguments&.arguments || []).any? { _1.slice.delete_prefix("::") == name } ||
              node.receiver&.slice&.delete_prefix("::") == name
            ))
        end
      end
    end
    private_class_method :subclassed_or_mixed?

    # @rbs owner_node: Prism::ClassNode
    # @rbs owner_name: String
    # @rbs definitions: Array[Redefined::Definition]
    #: (Prism::ClassNode, String, Array[Redefined::Definition]) -> bool
    def self.owner_defs_reopened?(owner_node, owner_name, definitions)
      body = owner_node.body
      return true unless body.is_a?(Prism::StatementsNode) && body.body.all?(Prism::DefNode)

      owner_defs = definitions.select do |defn|
        owners = defn.owners
        owners.nil? || owners.any? { |o| o.delete_prefix("::") == owner_name }
      end
      owner_defs.any? { _1.label != "def" } || owner_defs.size != body.body.size
    end
    private_class_method :owner_defs_reopened?

    # @rbs tree: Prism::Node
    # @rbs &block: (Prism::ClassNode, String) -> void
    #: (Prism::Node) { (Prism::ClassNode, String) -> void } -> void
    def self.each_class_owner(tree, &block)
      body = tree.is_a?(Prism::ProgramNode) ? tree.statements.body : [] #: Array[Prism::Node]
      body.each do |node|
        next unless node.is_a?(Prism::ClassNode) && node.superclass.nil? && node.constant_path.is_a?(Prism::ConstantReadNode)

        block.call(node, node.constant_path.name.to_s)
      end
    end
    private_class_method :each_class_owner

    # Collect all `cache_ivar.fetch(literal_key) { body }` sites inside owner
    # when `cache_ivar` is initialized only to `Cache.new` in `initialize` and
    # never escapes or receives any other call.
    # @rbs owner_node: Prism::ClassNode
    # @rbs owner_name: String
    # @rbs cache: CacheClass
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Prism::ClassNode, String, CacheClass, Array[[String, Prism::Node]]) -> Array[CallSite]?
    def self.owner_cache_sites(owner_node, owner_name, cache, trees)
      owner_body = owner_node.body
      return unless owner_body.is_a?(Prism::StatementsNode)

      init_defs = owner_body.body.select { _1.is_a?(Prism::DefNode) && _1.name == :initialize }
      return unless init_defs.size == 1

      init_def = init_defs.first
      return unless init_def.is_a?(Prism::DefNode) && init_def.parameters.nil?

      init_stmt = single_statement(init_def.body)
      return unless init_stmt.is_a?(Prism::InstanceVariableWriteNode)
      return unless cache_new?(init_stmt.value, cache.owner)

      ivar = init_stmt.name
      # Ensure no other write to `ivar` anywhere inside the owner class, and no
      # access to `ivar` in any other class or module.
      owner_path = trees.find { |_, t| each_node(t).any? { _1.equal?(owner_node) } }&.first or return
      outside_touch = trees.any? do |_, tree|
        each_node(tree).any? do |node|
          next false unless (node.is_a?(Prism::InstanceVariableReadNode) || node.is_a?(Prism::InstanceVariableWriteNode) ||
                             node.is_a?(Prism::InstanceVariableOperatorWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode) ||
                             node.is_a?(Prism::InstanceVariableAndWriteNode) || node.is_a?(Prism::InstanceVariableTargetNode)) && node.name == ivar

          !each_node(owner_body).any? { _1.equal?(node) }
        end
      end
      return if outside_touch

      writes = each_node(owner_body).select { _1.is_a?(Prism::InstanceVariableWriteNode) && _1.name == ivar }
      return unless writes.size == 1 && writes.first.equal?(init_stmt)
      return if each_node(owner_body).any? do |n|
        (n.is_a?(Prism::InstanceVariableOperatorWriteNode) || n.is_a?(Prism::InstanceVariableOrWriteNode) ||
          n.is_a?(Prism::InstanceVariableAndWriteNode) || n.is_a?(Prism::InstanceVariableTargetNode)) && n.name == ivar
      end

      # Find every read of `ivar` and verify each is the receiver of a safe `fetch`.
      reads = each_node(owner_body).select { _1.is_a?(Prism::InstanceVariableReadNode) && _1.name == ivar }
      return if reads.empty?

      sites = [] #: Array[CallSite]
      allowed_reads = Set.new #: Set[Integer]
      each_node(owner_body).each do |node|
        next unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && node.name.to_s == cache.fetch
        recv = node.receiver
        next unless recv.is_a?(Prism::InstanceVariableReadNode) && recv.name == ivar

        args = node.arguments&.arguments || []
        key_node = args.first
        return nil unless args.size == 1 && key_node

        key = literal_key(key_node) or return nil
        block = node.block
        return nil unless block.is_a?(Prism::BlockNode) && block.parameters.nil?

        body = block.body or return nil
        return nil unless safe_block_body?(body, ivar)

        allowed_reads << recv.location.start_offset
        sites << CallSite.new(path: owner_path, key:, call: node, body:)
      end

      # Every read of `ivar` must be a validated `fetch` receiver.
      return nil unless reads.all? { allowed_reads.include?(_1.location.start_offset) }

      # Ensure no other class calls `fetch` on anything that could alias `@cache`
      # via instance variables (already ensured by `@cache` never escaping).
      sites
    end
    private_class_method :owner_cache_sites

    # @rbs node: Prism::Node?
    # @rbs cache_owner: String
    #: (Prism::Node?, String) -> bool
    def self.cache_new?(node, cache_owner)
      return false unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && node.name == :new
      return false unless node.arguments.nil? && node.block.nil?

      recv = node.receiver
      recv.is_a?(Prism::ConstantReadNode) && recv.name.to_s == cache_owner
    end
    private_class_method :cache_new?

    # @rbs node: Prism::Node
    #: (Prism::Node) -> [String, String, String]?
    def self.literal_key(node)
      case node
      when Prism::StringNode
        value = node.unescaped
        return nil unless value.valid_encoding? && value.ascii_only? && !node.location.slice.include?("\\")

        # 7-bit ASCII strings without escapes compare equal across ASCII-compatible encodings.
        ["String", value, ""]
      when Prism::SymbolNode
        value = node.unescaped
        return nil unless value.valid_encoding? && value.ascii_only? && !node.location.slice.include?("\\")

        ["Symbol", value, ""]
      when Prism::IntegerNode
        ["Integer", node.value.to_s, ""]
      else
        nil
      end
    end
    private_class_method :literal_key

    # @rbs body: Prism::Node
    # @rbs cache_ivar: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.safe_block_body?(body, cache_ivar)
      each_node(body).none? do |node|
        BLOCKED.any? { node.is_a?(_1) } ||
          (node.is_a?(Prism::InterpolatedRegularExpressionNode) && node.once?) ||
          (node.is_a?(Prism::InstanceVariableReadNode) && node.name == cache_ivar) ||
          (node.respond_to?(:depth) && !node.is_a?(Prism::LocalVariableReadNode) && node.public_send(:depth) == 0)
      end
    end
    private_class_method :safe_block_body?

    # Reject if any guarded method (`[]`, `[]=`, `hash`, `eql?`, `new`,
    # `method_missing`, `respond_to_missing?`) is defined or redefined anywhere.
    # @rbs definitions: Array[Redefined::Definition]
    #: (Array[Redefined::Definition]) -> bool
    def self.guarded_redefined?(definitions)
      definitions.any? do |defn|
        names = defn.names
        names.nil? || names.any? { |entry| GUARDED.any? { |g| entry.is_a?(Regexp) ? entry.match?(g) : entry == g } }
      end
    end
    private_class_method :guarded_redefined?

    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs all_modules: Set[String]
    #: (Array[[String, Prism::Node]], Set[String]) -> bool
    def self.visibility_changed?(trees, all_modules)
      targets = BASE_OWNERS | all_modules
      trees.any? { |_, tree| visibility_in?(tree, [], targets) }
    end
    private_class_method :visibility_changed?

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs targets: Set[String]
    #: (Prism::Node, Array[String], Set[String]) -> bool
    def self.visibility_in?(node, nesting, targets)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        next_nesting = nesting + [node.constant_path.slice.split("::").last.to_s]
        return node.compact_child_nodes.any? { visibility_in?(_1, next_nesting, targets) }
      end
      if node.is_a?(Prism::CallNode) && %i[private protected].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        args = node.arguments&.arguments || []
        return true if args.any? { |arg| arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode) ? GUARDED.include?(arg.unescaped) : true }
        return true if args.empty? && nesting.any? { targets.include?(_1) }
      end
      node.compact_child_nodes.any? { visibility_in?(_1, nesting, targets) }
    end
    private_class_method :visibility_in?

    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> Set[String]
    def self.module_names(trees)
      names = Set.new #: Set[String]
      trees.each do |_, tree|
        each_node(tree).each { names << _1.name.to_s if _1.is_a?(Prism::ModuleNode) }
      end
      names
    end
    private_class_method :module_names

    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> [Hash[String, Integer], Set[String]]
    def self.class_defs(trees)
      counts = Hash.new(0) #: Hash[String, Integer]
      nested = Set.new #: Set[String]
      trees.each { |_, tree| collect_class_defs(tree, 0, counts, nested) }
      [counts, nested]
    end
    private_class_method :class_defs

    # @rbs node: Prism::Node
    # @rbs depth: Integer
    # @rbs counts: Hash[String, Integer]
    # @rbs nested: Set[String]
    #: (Prism::Node, Integer, Hash[String, Integer], Set[String]) -> void
    def self.collect_class_defs(node, depth, counts, nested)
      next_depth = depth
      if node.is_a?(Prism::ClassNode)
        path_node = node.constant_path
        if path_node.is_a?(Prism::ConstantReadNode)
          name = path_node.name.to_s
          counts[name] += 1 if depth.zero?
          nested << name unless depth.zero?
        else
          last = path_node.slice.split("::").last.to_s
          counts[last] += 1
          nested << last
        end
        next_depth = depth + 1
      elsif node.is_a?(Prism::ModuleNode)
        next_depth = depth + 1
      end
      node.compact_child_nodes.each { collect_class_defs(_1, next_depth, counts, nested) }
    end
    private_class_method :collect_class_defs

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.each_node(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end
    private_class_method :each_node
  end
end
