# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../scope_bodies"
require_relative "../trees"

module Sigfactory
  # Where the checked code may group a relation out of a signature's sight:
  # by merge! of a grouped relation, or by a class method of a model run
  # inside one. A relation hands a name it does not answer to its
  # model with itself as the model's scope, so `Order.group(:status).total`
  # runs `def self.total = count` where count counts by the group and gives
  # a Hash. The text of such a call names no scoping.
  #
  # A value counts as grouped where its text is a chain that starts a group
  # and goes on with query methods, or one that starts from a name of such
  # a value: a local of the same def, an instance variable of the same
  # file, or a method or named scope, by name alone, whose body ends with
  # one. A relation handed on as an argument, in a collection outside a local merge!, or by a
  # computed name is not followed.
  #
  # The same walk follows what `select` gives into a merge! (merged).
  #
  # Knows Prism and nothing of Rails, files, or Steep: texts in, the first
  # path that holds such a call out.
  module GroupedScopes
    # The name the writes of a run hold such a call under. No method and no
    # variable is spelled so.
    KEY = "a grouped scope" #: String

    GROUPS = %w[group regroup].freeze #: Array[String]

    # The calls that give a relation whose records hold other columns than
    # the model's. A select with a block alone gives an Array.
    SELECTS = %w[select reselect from].freeze #: Array[String]

    # The calls that hand the group of their receiver on. unscope may drop
    # it, and taking it as kept only takes a type away.
    KEEPS = (ScopeBodies::RELATION + %w[merge extending having load reload spawn tap load_async]).freeze #: Array[String]

    PICKS = %i[first last take sample fetch [] at shift pop dig].freeze #: Array[Symbol]

    HASH_METHODS = %i[compact freeze dup clone deep_dup with_indifferent_access symbolize_keys
                      deep_symbolize_keys stringify_keys deep_stringify_keys to_h to_hash itself].freeze #: Array[Symbol]

    # Hash#to_h can hand back the same object. Updating the result can
    # therefore change options handed to a relation under the old name.
    #: (Prism::Node?) -> Prism::Node?
    def self.original_hash(node)
      current = node
      loop do
        call = current
        break unless call.is_a?(Prism::CallNode) && %i[to_h to_hash itself].include?(call.name)
        break if call.arguments || call.block

        current = call.receiver
      end
      current
    end

    # Hash#dup shares its values. Appending to a group array through
    # either hash can make a formerly empty group effective.
    #: (Symbol, Array[Prism::Node]) -> bool
    def self.group_appended?(local, nodes)
      nodes.any? do |call|
        next false unless call.is_a?(Prism::CallNode) && %i[<< push append unshift prepend concat replace insert []= fill].include?(call.name)
        args = call.arguments&.arguments
        next false unless args
        next false if call.name == :insert && args.size < 2
        if call.name == :fill
          # A length or a range can extend even an empty array.
          bounds = call.block ? args : args.drop(1)
          next false if bounds.empty? || (bounds.one? && bounds.first.is_a?(Prism::IntegerNode))
          next false if bounds.size == 2 && bounds.all? { _1.is_a?(Prism::IntegerNode) && _1.value.zero? }
        end
        next false if %i[concat replace].include?(call.name) && args.all? { _1.is_a?(Prism::ArrayNode) && _1.elements.empty? }

        read = call.receiver
        if read.is_a?(Prism::LocalVariableReadNode)
          next false if discarded_append?(call, read.name, nodes)

          aliases = local_aliases(read.name, nodes)
          next nodes.any? do |write|
            write.is_a?(Prism::LocalVariableWriteNode) && aliases.include?(write.name) &&
              group_array?(write.value, local, nodes)
          end
        end
        group_array?(read, local, nodes)
      end
    end

    # A separate empty literal cannot share an earlier group. A clear
    # immediately after a simple append removes it before a merge.
    #: (Prism::CallNode, Symbol, Array[Prism::Node]) -> bool
    def self.discarded_append?(call, name, nodes)
      return false unless !call.block && %i[<< push append prepend unshift].include?(call.name)
      return false unless call.arguments&.arguments&.all? { _1.is_a?(Prism::SymbolNode) }

      nodes.any? do |node|
        next false unless node.is_a?(Prism::StatementsNode)

        index = node.body.index(call)
        next false unless index

        before = node.body[index - 1] if index.positive?
        if before.is_a?(Prism::LocalVariableWriteNode) && before.name == name
          value = before.value
          next true if value.is_a?(Prism::ArrayNode) && value.elements.empty?
        end
        after = node.body[index + 1]
        next false unless after.is_a?(Prism::CallNode) && after.name == :clear && !after.arguments && !after.block

        receiver = after.receiver
        receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == name
      end
    end

    #: (Prism::Node?, Symbol, Array[Prism::Node]) -> bool
    def self.group_array?(read, local, nodes)
      return false unless read.is_a?(Prism::CallNode)

      args = read.arguments&.arguments || []
      source = read.receiver
      if source.is_a?(Prism::CallNode) && %i[values values_at].include?(source.name) && !source.block
        keys = if source.name == :values
          literal = source_of(source.receiver, nodes)
          return false unless literal.is_a?(Prism::HashNode)

          literal.elements.map { _1.key if _1.is_a?(Prism::AssocNode) }
        else
          source.arguments&.arguments || []
        end
        key = case read.name
              when :first, :last
                return false unless args.empty?

                read.name == :first ? keys.first : keys.last
              when :[], :fetch, :at, :dig
                index = args.first
                return false unless args.one? && index.is_a?(Prism::IntegerNode)

                keys[index.value] if index.value >= -keys.size && index.value < keys.size
              end
        hash = source.receiver
      else
        return false unless %i[[] fetch dig].include?(read.name)
        return false if read.name == :dig && !args.one?

        key = args.first
        hash = original_hash(source)
      end
      return false unless group_key?(key)

      if hash.is_a?(Prism::LocalVariableReadNode) && hash.name == local
        # Hash.new([]) returns its default array without storing a key.
        # Only exclude the direct lookup and merge, with no other uses.
        source = source_of(hash, nodes)
        if source.is_a?(Prism::CallNode) && source.name == :new && !source.block &&
           %w[Hash ::Hash].include?(source.receiver&.slice.to_s) && source.arguments&.arguments&.first.is_a?(Prism::ArrayNode) &&
           nodes.count { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == local } == 2
          return false
        end
        return true
      end

      # A chain of shallow copies preserves the array, even though
      # adding a key to the last hash would leave the first unchanged.
      copy = source_of(hash, nodes)
      loop do
        step = copy
        break unless step.is_a?(Prism::CallNode)

        return false unless %i[dup clone compact symbolize_keys stringify_keys to_h to_hash itself].include?(step.name)
        return false if step.name == :to_h && step.block && !keeps_value?(step.block)

        copy = step.receiver
      end
      copy.is_a?(Prism::LocalVariableReadNode) && copy.name == local
    end

    #: (Prism::Node) -> bool
    def self.keeps_value?(block)
      return false unless block.is_a?(Prism::BlockNode)

      params = block.parameters
      return false unless params.is_a?(Prism::BlockParametersNode)

      value = params.parameters&.requireds&.at(1)
      body = block.body
      return false unless value.is_a?(Prism::RequiredParameterNode) && body.is_a?(Prism::StatementsNode) && body.body.one?

      pair = body.body.first
      return false unless pair.is_a?(Prism::ArrayNode) && pair.elements.size == 2

      result = pair.elements.last
      result.is_a?(Prism::LocalVariableReadNode) && result.name == value.name
    end

    # Mutating an alias changes the original hash as well. A dup has
    # its own keys, so only connect direct local assignments.
    #: (Symbol, Array[Prism::Node]) -> Set[Symbol]
    def self.local_aliases(name, nodes)
      aliases = Set[name]
      loop do
        size = aliases.size
        nodes.each do |node|
          next unless node.is_a?(Prism::LocalVariableWriteNode)

          source = original_hash(node.value)
          next unless source.is_a?(Prism::LocalVariableReadNode)
          next unless aliases.include?(node.name) || aliases.include?(source.name)

          aliases << node.name << source.name
        end
        return aliases if size == aliases.size
      end
    end

    # A string key can reach a relation as a symbol after symbolize_keys.
    #: (Prism::Node?) -> bool
    def self.group_key?(key)
      if key.is_a?(Prism::CallNode) && key.name == :to_sym
        sum = key.receiver
        if sum.is_a?(Prism::ParenthesesNode) && sum.body.is_a?(Prism::StatementsNode)
          sum = sum.body.body.last
        end
        if sum.is_a?(Prism::CallNode) && sum.name == :+
          left = sum.receiver
          right = sum.arguments&.arguments&.first
          return left.is_a?(Prism::StringNode) && right.is_a?(Prism::StringNode) && left.unescaped + right.unescaped == "group"
        end
        key = sum
      end
      (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && key.unescaped == "group"
    end

    # The value of a duplicate key comes from the block, not the hash.
    #: (Prism::CallNode) -> bool
    def self.combines_group?(call)
      return false unless call.block && %i[merge merge! update].include?(call.name)

      (call.arguments&.arguments || []).any? do |arg|
        next true unless arg.is_a?(Prism::HashNode) || arg.is_a?(Prism::KeywordHashNode)

        arg.elements.any? do |pair|
          !pair.is_a?(Prism::AssocNode) || (group_key?(pair.key))
        end
      end
    end

    # A merge into a proxy's cached scope affects the receiving association,
    # which need not belong to the model on the argument side of merge!.
    # Follow literal arrays and local aliases within this def only.
    #: (Prism::Node?, Array[Prism::Node], Set[String], Set[String], ?bool, ?Set[Symbol]) -> bool
    def self.picked?(node, nodes, names, methods, list = false, seen = Set.new)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
        return false if seen.include?(node.name)
        aliases = local_aliases(node.name, nodes)
        return true if !list && aliases.any? { group_appended?(_1, nodes) }

        nodes.any? do |write|
          case write
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::InstanceVariableOrWriteNode
            write.name == node.name && picked?(write.value, nodes, names, methods, list, seen | [node.name])
          when Prism::CallNode
            receiver = original_hash(write.receiver)
            next false unless !list && receiver.is_a?(Prism::LocalVariableReadNode) && aliases.include?(receiver.name)

            args = write.arguments&.arguments || []
            next true if combines_group?(write) && write.name != :merge
            if %i[[]= store].include?(write.name)
              key, value = args
              group_key?(key) && !(value.is_a?(Prism::ArrayNode) && value.elements.empty?)
            else
              (%i[update replace].include?(write.name) || !merged_into(write).nil?) && args.any? { picked?(_1, nodes, names, methods, false, seen | [node.name]) }
            end
          else false
          end
        end
      when Prism::IfNode
        (!node.predicate.is_a?(Prism::FalseNode) && picked?(node.statements, nodes, names, methods, list, seen)) ||
          (!node.predicate.is_a?(Prism::TrueNode) && picked?(node.subsequent, nodes, names, methods, list, seen))
      when Prism::ElseNode then picked?(node.statements, nodes, names, methods, list, seen)
      when Prism::ParenthesesNode then picked?(node.body, nodes, names, methods, list, seen)
      when Prism::StatementsNode then picked?(node.body.last, nodes, names, methods, list, seen)
      when Prism::ArgumentsNode then node.arguments.one? && picked?(node.arguments.first, nodes, names, methods, list, seen)
      # Active Record builds a relation from the options to merge!.
      # A group key calls group! even though no group call is spelled.
      when Prism::HashNode, Prism::KeywordHashNode
        !list && node.elements.any? do |pair|
          if pair.is_a?(Prism::AssocSplatNode)
            picked?(pair.value, nodes, names, methods, false, seen)
          else
            next false unless pair.is_a?(Prism::AssocNode) && group_key?(pair.key)

            value = pair.value
            !(value.is_a?(Prism::ArrayNode) && value.elements.empty?)
          end
        end
      when Prism::ArrayNode
        list && node.elements.any? { grouped?(_1, names, methods, GROUPS) }
      when Prism::CallNode
        return true if !list && methods.include?("options:#{node.name}")

        if !list && node.name == :[] && %w[Hash ::Hash].include?(node.receiver&.slice.to_s)
          args = node.arguments&.arguments || []
          if args.size == 1
            pairs = args.first
            if pairs.is_a?(Prism::ArrayNode)
              return pairs.elements.any? do |pair|
                next false unless pair.is_a?(Prism::ArrayNode)

                key, value = pair.elements
                group_key?(key) && !(value.is_a?(Prism::ArrayNode) && value.elements.empty?)
              end
            end
            return picked?(pairs, nodes, names, methods, false, seen)
          end

          args.each_slice(2).any? do |pair|
            key, value = pair
            group_key?(key) && !(value.is_a?(Prism::ArrayNode) && value.elements.empty?)
          end
        elsif !list && %i[merge merge! update replace].include?(node.name)
          args = node.arguments&.arguments || []
          return true if combines_group?(node)

          # In a literal hash merge without a block the last value wins.
          last = args.last
          if !node.block && node.receiver.is_a?(Prism::HashNode) && (last.is_a?(Prism::HashNode) || last.is_a?(Prism::KeywordHashNode))
            pair = last.elements.last
            if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped == "group"
              value = pair.value
              return false if value.is_a?(Prism::ArrayNode) && value.elements.empty?
            end
          end
          picked?(node.receiver, nodes, names, methods, false, seen) ||
            args.any? { picked?(_1, nodes, names, methods, false, seen) }
        elsif !list && HASH_METHODS.include?(node.name)
          pairs = source_of(node.receiver, nodes)
          if node.name == :to_h && !node.block && pairs.is_a?(Prism::ArrayNode)
            pairs.elements.reverse_each do |pair|
              next unless pair.is_a?(Prism::ArrayNode) && group_key?(pair.elements.first)

              value = pair.elements.last
              return !(value.is_a?(Prism::ArrayNode) && value.elements.empty?)
            end
            return false
          end
          return false if %i[to_h to_hash].include?(node.name) && !hash_options?(node.receiver, nodes)

          picked?(node.receiver, nodes, names, methods, false, seen)
        elsif !list && PICKS.include?(node.name)
          picked?(node.receiver, nodes, names, methods, true, seen)
        else
          KEEPS.include?(node.name.to_s) && picked?(node.receiver, nodes, names, methods, list, seen)
        end
      else false
      end
    end

    #: (Prism::Node?, Array[Prism::Node], ?hashes: bool) -> Prism::Node?
    def self.source_of(scope, nodes, hashes: false)
      if scope.is_a?(Prism::LocalVariableReadNode)
        local = scope.name
        writes = nodes.filter_map { _1.value if _1.is_a?(Prism::LocalVariableWriteNode) && _1.name == local }
        # Only the kind of receiver matters for hash updates. Different
        # literal options on separate branches still give a hash.
        return nil unless writes.one? || (hashes && writes.all? { _1.is_a?(Prism::HashNode) })
        return nil if nodes.any? do |node|
          case node
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
               Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
            node.name == local
          else false
          end
        end

        # A keyword rest parameter starts as a hash. A reassignment
        # can instead make the receiver a relation.
        if hashes && writes.empty?
          return nodes.find { _1.is_a?(Prism::KeywordRestParameterNode) && _1.name == local }
        end
        return writes.first
      end
      scope
    end

    #: (Prism::Node?, Array[Prism::Node], Array[Facts::Model]) -> Array[String]
    def self.targets(scope, nodes, models)
      # A single assignment from Model.all names the receiving model.
      # Leave ambiguous sources and namespaced alternatives unrestricted.
      scope = source_of(scope, nodes)
      return [] unless scope.is_a?(Prism::CallNode)

      source = scope.receiver
      if scope.name == :all && source.is_a?(Prism::ConstantReadNode)
        name = source.name.to_s
        return models.map(&:name).select { _1.split("::").last == name }
      end
      return [] unless scope.name == :scope

      proxy = scope.receiver
      if proxy.is_a?(Prism::LocalVariableReadNode)
        name = proxy.name
        writes = nodes.filter_map { _1.value if _1.is_a?(Prism::LocalVariableWriteNode) && _1.name == name }
        return [] unless writes.one?

        proxy = writes.fetch(0)
      end
      return [] unless proxy.is_a?(Prism::CallNode)

      reader = proxy.name.to_s
      models.flat_map(&:associations).filter_map { _1.model if _1.collection && _1.name == reader }.uniq
    end

    #: (Prism::Node?, Array[Prism::Node]) -> bool
    def self.hash_options?(node, nodes)
      source = source_of(node, nodes, hashes: true)
      seen = Set.new #: Set[Prism::Node]
      loop do
        current = source
        if current.is_a?(Prism::LocalVariableReadNode)
          return false unless seen.add?(current)

          source = source_of(current, nodes, hashes: true)
          next
        end
        break unless current.is_a?(Prism::CallNode) && (HASH_METHODS.include?(current.name) || %i[merge merge! update replace].include?(current.name))

        return false if current.block || !seen.add?(current)

        source = source_of(current.receiver, nodes, hashes: true)
        return true if current.name == :to_h && source.is_a?(Prism::ArrayNode)
      end
      if source.is_a?(Prism::IfNode)
        alternative = source.subsequent
        return source.statements&.body&.last.is_a?(Prism::HashNode) && alternative.is_a?(Prism::ElseNode) &&
               alternative.statements&.body&.last.is_a?(Prism::HashNode)
      end
      return true if source.is_a?(Prism::HashNode) || source.is_a?(Prism::KeywordHashNode) || source.is_a?(Prism::KeywordRestParameterNode)

      source.is_a?(Prism::CallNode) && %i[new []].include?(source.name) &&
        %w[Hash ::Hash].include?(source.receiver&.slice.to_s)
    end

    #: ((Prism::HashNode | Prism::KeywordHashNode)) -> bool
    def self.symbol_pairs?(hash)
      hash.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && _1.value.is_a?(Prism::SymbolNode) }
    end

    # In a straight run of local assignments, two variables can name
    # one hash until either is rebound. A new empty literal is a distinct
    # object. Forget the identities across arbitrary statements.
    #: (Array[Prism::Node], Symbol) -> bool
    def self.empty_local?(statements, name)
      held = {} #: Hash[Symbol, Prism::HashNode]
      empty = Set.new #: Set[Prism::HashNode]
      statements.each do |entry|
        statement = entry
        if (entry.is_a?(Prism::IfNode) && entry.predicate.is_a?(Prism::TrueNode)) ||
           (entry.is_a?(Prism::UnlessNode) && entry.predicate.is_a?(Prism::FalseNode))
          body = entry.statements
          statement = body.body.fetch(0) if body && body.body.one?
        end
        if statement.is_a?(Prism::LocalVariableWriteNode)
          value = statement.value
          if value.is_a?(Prism::HashNode) && symbol_pairs?(value)
            held[statement.name] = value
            empty << value if value.elements.empty?
            next
          elsif value.is_a?(Prism::LocalVariableReadNode) && (source = held[value.name])
            held[statement.name] = source
            next
          end
        elsif statement.is_a?(Prism::CallNode) && !statement.block
          receiver = statement.receiver
          if receiver.is_a?(Prism::LocalVariableReadNode) && (hash = held[receiver.name])
            args = statement.arguments&.arguments || []
            options = args.first
            if statement.name == :clear && args.empty?
              empty << hash
              next
            elsif %i[store []=].include?(statement.name) && args.size == 2 && args.all? { _1.is_a?(Prism::SymbolNode) }
              empty.delete(hash)
              next
            elsif statement.name == :update && args.one? && options.is_a?(Prism::KeywordHashNode) && symbol_pairs?(options)
              empty.delete(hash)
              next
            end
          end
        end
        held.clear
      end
      original = held[name]
      !original.nil? && empty.include?(original)
    end

    # A reset immediately before a direct merge supersedes an earlier
    # group. Do not look across branches or a computed receiver.
    #: (Prism::CallNode, Prism::Node, Array[Prism::Node]) -> bool
    def self.reset_before_merge?(call, options, nodes)
      return false unless options.is_a?(Prism::LocalVariableReadNode) && call.name == :merge!
      return false unless call.receiver.is_a?(Prism::LocalVariableReadNode) && call.arguments&.arguments&.one?
      nodes.any? do |node|
        next false unless node.is_a?(Prism::StatementsNode)

        index = node.body.index(call)
        next false unless index && index.positive?

        next true if empty_local?(node.body.take(index), options.name)
        next false unless hash_options?(options, nodes)

        reset = node.body.fetch(index - 1)
        if index > 1 && reset.is_a?(Prism::LocalVariableWriteNode)
          read = reset.value
          if read.is_a?(Prism::CallNode) && read.name == :size && !read.arguments && !read.block &&
             read.receiver.is_a?(Prism::LocalVariableReadNode) && read.receiver.name == options.name
            reset = node.body.fetch(index - 2)
          end
        end
        next false unless reset.is_a?(Prism::CallNode) && !reset.block

        receiver = reset.receiver
        next false unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == options.name

        args = reset.arguments&.arguments || []
        next true if reset.name == :clear && args.empty?
        last = args.last
        if %i[replace update merge!].include?(reset.name) && (last.is_a?(Prism::HashNode) || last.is_a?(Prism::KeywordHashNode))
          next true if reset.name == :replace && last.elements.empty?

          pair = last.elements.last
          next false unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped == "group"

          next pair.value.is_a?(Prism::ArrayNode) && pair.value.elements.empty?
        end

        key, value = args
        next false unless key.is_a?(Prism::SymbolNode) && key.unescaped == "group"
        next true if reset.name == :delete && args.one?

        %i[store []=].include?(reset.name) && args.size == 2 && value.is_a?(Prism::ArrayNode) && value.elements.empty?
      end
    end

    # A helper that only updates and returns its argument can still pass
    # options into a later merge. Suppress the update itself only when
    # every visible call passes a literal hash, with no indirect references.
    #: (Prism::Node, Prism::CallNode, Hash[String, Prism::Node]) -> bool
    def self.hash_argument?(part, call, trees)
      return false unless part.is_a?(Prism::DefNode) && !part.receiver
      receiver = call.receiver
      return false unless receiver.is_a?(Prism::LocalVariableReadNode)

      params = part.parameters
      return false unless params && params.compact_child_nodes.one?

      argument = params.requireds.first
      return false unless argument.is_a?(Prism::RequiredParameterNode) && argument.name == receiver.name

      body = part.body
      return false unless body.is_a?(Prism::StatementsNode) && body.body.first.equal?(call)

      last = body.body.last
      return false unless body.body.one? || (body.body.size == 2 && last.is_a?(Prism::LocalVariableReadNode) && last.name == receiver.name)
      return false if call.block || !call.arguments || !call.arguments.arguments.one?
      options = call.arguments.arguments.first
      return false unless options.is_a?(Prism::KeywordHashNode) || options.is_a?(Prism::HashNode)
      return false if all(options).any? { _1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::LocalVariableTargetNode) }

      seen = false
      trees.each_value do |tree|
        all(tree).each do |use|
          return false if (use.is_a?(Prism::SymbolNode) || use.is_a?(Prism::StringNode)) && use.unescaped == part.name.to_s
          next unless use.is_a?(Prism::CallNode) && use.name == part.name

          args = use.arguments&.arguments
          return false unless args && args.one? && args.first.is_a?(Prism::HashNode)

          seen = true
        end
      end
      seen
    end

    # The first path that calls a class method on a grouped relation, or
    # merges one into a relation in place.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String], ?Array[Facts::Model], ?Hash[String, String]) -> String?
    def self.found(texts, models = [], affected = {})
      return nil unless texts.each_value.any? { |text| text.include?("group") || text.include?("to_sym") }

      trees = texts.transform_values { Trees.parse(_1).value }
      class_methods = trees.values.flat_map { |tree| all(tree).flat_map { on_the_class(_1) } }.to_set

      nested = Set.new #: Set[Prism::Node]
      hash_definitions = trees.values.flat_map do |tree|
        all(tree).select do |entry|
          if (entry.is_a?(Prism::ModuleNode) || entry.is_a?(Prism::ClassNode)) && entry.body.is_a?(Prism::StatementsNode)
            entry.body.body.each do |child|
              nested << child if child.is_a?(Prism::ClassNode) && child.name == :Hash && child.constant_path.is_a?(Prism::ConstantReadNode)
            end
          end
          assigned_name(entry) == "Hash" ||
            ((entry.is_a?(Prism::ClassNode) || entry.is_a?(Prism::ModuleNode) || entry.is_a?(Prism::ConstantPathTargetNode)) && entry.name == :Hash)
        end
      end
      assigned = nil #: Set[String]?
      each_call(trees, GROUPS) do |path, node, names, methods, nodes, part|
        next unless node.receiver

        merged = merged_into(node)
        next if merged && reset_before_merge?(node, merged, nodes)

        if merged && picked?(merged, nodes, names, methods)
          # Only narrow a new literal options case. Array picks and aliases
          # may have hidden a second grouped receiver in the same app.
          receiver = node.receiver
          proxy = receiver.is_a?(Prism::CallNode) && receiver.name == :scope

          # A hash updated in place is not a relation. Its options
          # still matter if a relation subsequently merges that hash.
          next if hash_argument?(part, node, trees)
          if hash_options?(receiver, nodes)
            # An application constant named Hash can construct a relation.
            constructor = source_of(receiver, nodes)
            next if constructor.is_a?(Prism::HashNode)
            next if constructor.is_a?(Prism::CallNode) && constructor.receiver&.slice == "::Hash"

            if !hash_definitions.empty? && nodes.any? { _1.is_a?(Prism::ConstantReadNode) && _1.name == :Hash }
              # A top-level constructor cannot resolve to a Hash class
              # nested in an unrelated namespace.
              tree = trees.fetch(path)
              top = tree.is_a?(Prism::ProgramNode) && tree.statements.body.any? do |statement|
                statement.is_a?(Prism::LocalVariableWriteNode) && statement.value.equal?(constructor)
              end
              return path unless top && hash_definitions.all? { nested.include?(_1) }
            end

            next
          end
          # An options helper does not make unrelated models grouped.
          # A method also known to return a relation remains ambiguous.
          helper = merged.is_a?(Prism::CallNode) && !merged.receiver &&
                   methods.include?("options:#{merged.name}") && !methods.include?(merged.name.to_s)
          return path unless proxy || helper || hash_options?(merged, nodes)

          # Merging into a fresh copy cannot group the original. If the
          # copy only leaves as the result, check for callers before
          # attributing a grouped calculation to the rest of the app.
          source = source_of(receiver, nodes)
          if source.is_a?(Prism::CallNode) && source.name == :dup && !source.block &&
             source.receiver.is_a?(Prism::LocalVariableReadNode) &&
             receiver.is_a?(Prism::LocalVariableReadNode) && part.is_a?(Prism::DefNode) &&
             part.body.is_a?(Prism::StatementsNode) && part.body.body.last.equal?(node) &&
             nodes.one? { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == receiver.name }
            name = part.name
            next unless trees.values.any? do |tree|
              all(tree).any? do |use|
                (use.is_a?(Prism::CallNode) && use.name == name) ||
                  ((use.is_a?(Prism::SymbolNode) || use.is_a?(Prism::StringNode)) && use.unescaped == name.to_s)
              end
            end
          end

          owners = targets(node.receiver, nodes, models)
          return path if owners.empty?

          unless proxy
            # An unqualified constant can name a different model inside a
            # namespace, including one reopened in another file.
            return path if class_methods.include?("all")

            constants = assigned || trees.values.flat_map { |tree| all(tree).filter_map { assigned_name(_1) } }.to_set
            assigned = constants
            return path if owners.any? { constants.include?(_1.split("::").last.to_s) }
          end
          owners.each { affected[KEY + ":" + _1] ||= path }
        end
        return path if (class_methods.include?(node.name.to_s) && grouped?(node.receiver, names, methods, GROUPS)) ||
                       (node.name == :merge! && grouped?(node.arguments&.arguments&.first, names, methods, GROUPS))
      end
      nil
    end

    # The merge! calls that take a relation of other columns, each with its
    # path.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Array[[String, Prism::CallNode]]
    def self.merged(trees)
      found = [] #: Array[[String, Prism::CallNode]]
      each_call(trees, SELECTS) do |path, node, names, methods|
        merged = merged_into(node)
        found << [path, node] if merged && grouped?(merged, names, methods, SELECTS)
      end
      found
    end

    #: (Prism::Node) -> String?
    def self.assigned_name(node)
      case node
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
        node.name.to_s
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        node.target.name.to_s
      when Prism::CallNode
        key = node.arguments&.arguments&.first
        key.unescaped if node.name == :const_set && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))
      end
    end

    # What a call merges into its receiver.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def self.merged_into(node)
      first, second = node.arguments&.arguments
      return first if node.name == :merge!

      second if %i[send public_send __send__].include?(node.name) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped == "merge!"
    end

    # Each call of the texts, with the names around it and the methods that
    # hold a relation that one of the starts gives.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs starts: Array[String]
    # @rbs &: (String, Prism::CallNode, Set[String], Set[String], Array[Prism::Node]) -> void
    #: (Hash[String, Prism::Node], Array[String]) { (String, Prism::CallNode, Set[String], Set[String], Array[Prism::Node], Prism::Node) -> void } -> void
    def self.each_call(trees, starts)
      # Each def is read with its own locals, and the rest of a file, its
      # blocks included, as one more.
      parts = trees.flat_map { |path, tree| [tree, *all(tree).select { _1.is_a?(Prism::DefNode) }].map { |part| [path, part, inside(part)] } } #: Array[[String, Prism::Node, Array[Prism::Node]]]
      grouped = Hash.new { |held, place| held[place] = Set.new } #: Hash[String, Set[String]]
      loop do
        before = grouped.each_value.sum(&:size)
        parts.each { |path, part, nodes| hold(grouped, path, part, nodes, starts) }
        break if grouped.each_value.sum(&:size) == before
      end
      parts.each do |path, part, nodes|
        names = names_in(grouped, path, part)
        nodes.each { yield path, _1, names, grouped["methods"], nodes, part if _1.is_a?(Prism::CallNode) }
      end
    end

    # The nodes of a def or a file, without those of the defs in it.
    # @rbs part: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.inside(part)
      found = part.compact_child_nodes
      found.each { found.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::DefNode) }
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.all(node)
      found = [node] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
      found
    end

    # The names a statement gives a class: a def of its object, those of a
    # `class << self`, of a concern's class_methods, and of a module named
    # ClassMethods, and a named scope.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.on_the_class(node)
      case node
      when Prism::DefNode then node.receiver ? [node.name.to_s] : []
      when Prism::SingletonClassNode then defs(node)
      when Prism::ModuleNode then node.name == :ClassMethods ? defs(node) : []
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        if node.name == :class_methods then defs(node)
        elsif node.name == :scope && first.is_a?(Prism::SymbolNode) then [first.unescaped]
        else []
        end
      else []
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.defs(node) = all(node).filter_map { _1.name.to_s if _1.is_a?(Prism::DefNode) }

    # @rbs grouped: Hash[String, Set[String]]
    # @rbs path: String
    # @rbs part: Prism::Node
    #: (Hash[String, Set[String]], String, Prism::Node) -> Set[String]
    def self.names_in(grouped, path, part) = grouped[path] | grouped["#{path}:#{part.location.start_offset}"]

    # Adds the names of a def or a file that hold a grouped value: a local
    # of the part, an instance variable of the file, and, for every file,
    # a method or a named scope whose body gives one.
    # @rbs grouped: Hash[String, Set[String]]
    # @rbs path: String
    # @rbs part: Prism::Node
    # @rbs nodes: Array[Prism::Node]
    # @rbs starts: Array[String]
    #: (Hash[String, Set[String]], String, Prism::Node, Array[Prism::Node], Array[String]) -> void
    def self.hold(grouped, path, part, nodes, starts)
      names = names_in(grouped, path, part)
      methods = grouped["methods"]
      nodes.each do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode
          grouped["#{path}:#{part.location.start_offset}"] << node.name.to_s if grouped?(node.value, names, methods, starts)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
          grouped[path] << node.name.to_s if grouped?(node.value, names, methods, starts)
        when Prism::CallNode
          first, last = node.arguments&.arguments
          methods << first.unescaped if node.name == :scope && first.is_a?(Prism::SymbolNode) && last.is_a?(Prism::LambdaNode) && last.body && grouped?(last.body, names, methods, starts)
        end
      end
      return unless part.is_a?(Prism::DefNode) && (body = part.body)

      ends = [body, *nodes.filter_map { _1.arguments if _1.is_a?(Prism::ReturnNode) }] #: Array[Prism::Node]
      methods << part.name.to_s if ends.any? { grouped?(_1, names, methods, starts) }
      # Returning the updated hash does not group the model until a
      # relation receives it. Keep that fact separate from relation names.
      if starts == GROUPS && ends.any? { picked?(_1, nodes, names, methods) }
        methods << "options:#{part.name}"
      end
    end

    # Whether the value may be a grouped relation. A branch may give any of
    # its ends, and a body its last statement.
    # @rbs node: Prism::Node?
    # @rbs names: Set[String]
    # @rbs methods: Set[String]
    # @rbs starts: Array[String]
    #: (Prism::Node?, Set[String], Set[String], Array[String]) -> bool
    def self.grouped?(node, names, methods, starts)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then names.include?(node.name.to_s)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode then grouped?(node.value, names, methods, starts)
      when Prism::StatementsNode then grouped?(node.body.last, names, methods, starts)
      when Prism::ParenthesesNode then grouped?(node.body, names, methods, starts)
      when Prism::CallNode
        name = node.name.to_s
        return true if (starts.include?(name) && (node.arguments || !node.block)) || methods.include?(name)

        KEEPS.include?(name) && (grouped?(node.receiver, names, methods, starts) || (name == "merge" && grouped?(node.arguments&.arguments&.first, names, methods, starts)))
      when Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::CaseNode, Prism::WhenNode, Prism::BeginNode, Prism::RescueNode, Prism::OrNode, Prism::AndNode, Prism::ArgumentsNode
        # What a branch asks is not what it gives.
        asked = case node
                when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode then [node.predicate]
                when Prism::WhenNode then node.conditions
                when Prism::BeginNode then [node.ensure_clause]
                when Prism::RescueNode then node.exceptions
                else [] #: Array[Prism::Node?]
                end
        (node.compact_child_nodes - asked).any? { grouped?(_1, names, methods, starts) }
      else false
      end
    end
  end
end
