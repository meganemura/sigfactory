# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "../trees"

module Sigfactory
  # An enum checks a string on assignment but can keep that very string.
  # Its reader and the pairs kept for dirty tracking can expose it again.
  # Follow direct reads and local aliases in either direction within a method.
  # A computed name or a value passed through another method can escape this walk.
  module MutableEnums
    KEY = "mutable enum " #: String
    WRITES = %i[replace clear concat << prepend insert setbyte []= append_as_bytes].freeze #: Array[Symbol]

    #: (Hash[String, String], Array[Facts::Model]) -> Hash[String, String]
    def self.found(texts, models)
      names = models.flat_map { |model| model.enums.map(&:attribute) }.uniq
      found = {} #: Hash[String, String]
      return found if names.empty?

      texts.each do |path, text|
        next unless names.any? { text.include?(_1) }

        tree = Trees.of(text).value
        all = Trees.nodes(tree)
        defaults(all, path, texts, models, found) if text.include?("default")
        parts = [tree, *all.select { _1.is_a?(Prism::DefNode) }]
        # A helper can have its own status method that returns a fresh
        # string. In its sibling methods, status.clear changes that copy.
        copies = {} #: Hash[Prism::Node, Array[Symbol]]
        helpers = {} #: Hash[Symbol, Array[Symbol]]
        all.each do |owner|
          next unless owner.is_a?(Prism::ClassNode) && !owner.superclass

          body = owner.body
          next unless body.is_a?(Prism::StatementsNode)
          next if body.body.any? { _1.is_a?(Prism::CallNode) && _1.name == :prepend }

          defs = body.body.filter_map { _1 if _1.is_a?(Prism::DefNode) && !_1.receiver }
          readers = body.body.filter_map do |entry|
            entry if entry.is_a?(Prism::CallNode) && entry.name == :attr_reader && !entry.receiver && !entry.block
          end
          fields = {} #: Hash[Symbol, Symbol]
          readers.each do |reader|
            reader.arguments&.arguments&.each do |arg|
              next unless arg.is_a?(Prism::SymbolNode) && defs.none? { _1.name == arg.unescaped.to_sym }

              fields[arg.unescaped.to_sym] = :"@#{arg.unescaped}"
            end
          end
          fresh = defs.group_by(&:name).filter_map do |name, methods|
            statements = methods.first&.body
            next unless methods.one? && statements.is_a?(Prism::StatementsNode) && statements.body.one?

            result = statements.body.first
            next name if own_string?(result)
            fields[name] = result.name if result.is_a?(Prism::InstanceVariableReadNode) && readers.empty?
            nil
          end
          fields.each do |name, field|
            next unless body.body.size == defs.size + readers.size
            next if texts.any? { |file, contents| file != path && contents.include?(owner.name.to_s) }
            next if texts.values.any? { _1.include?("instance_variable_set") || _1.include?("instance_eval") }

            # A plain helper may store its own string in the constructor.
            # Any other write, including a destructuring target, can
            # instead install a label borrowed from a record.
            next unless all.one? { _1.is_a?(Prism::ClassNode) && _1.name == owner.name }
            writes = Trees.nodes(owner).select do |node|
              (node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableTargetNode) ||
               node.is_a?(Prism::InstanceVariableOrWriteNode) || node.is_a?(Prism::InstanceVariableAndWriteNode) ||
               node.is_a?(Prism::InstanceVariableOperatorWriteNode)) && node.name == field
            end
            write = writes.first
            next unless writes.one? && write.is_a?(Prism::InstanceVariableWriteNode) && own_string?(write.value)

            fresh << name if defs.any? { _1.name == :initialize && _1.body.is_a?(Prism::StatementsNode) && _1.body.body.first.equal?(write) }
          end
          next unless fresh.any? { names.include?(_1.to_s) }

          # A subclass can return a record's label from the same method,
          # even when the mutation is inherited from this class.
          key = owner.name.to_s
          next if texts.any? do |file, contents|
            next false unless contents.include?(key)

            nodes = file == path ? all : Trees.nodes(Trees.of(contents).value)
            nodes.any? do |node|
              next false unless node.is_a?(Prism::ClassNode) && !node.equal?(owner)

              next true if node.superclass&.slice&.split("::")&.last == key
              next false unless node.name == owner.name

              reopening = node.body
              next true unless reopening.is_a?(Prism::StatementsNode)

              reopening.body.any? do |entry|
                (entry.is_a?(Prism::DefNode) && fresh.include?(entry.name)) ||
                  (entry.is_a?(Prism::CallNode) && %i[prepend define_method alias_method].include?(entry.name))
              end
            end
          end
          defs.each { copies[_1] = fresh }
          # A direct construction of a plain helper in this file cannot
          # return a record when the class only defines instance methods.
          next unless tree.statements.body.include?(owner) && owner.constant_path.is_a?(Prism::ConstantReadNode)
          next unless defs.size == body.body.size && defs.none? { _1.name == :initialize }
          next if texts.any? { |file, contents| file != path && contents.include?(key) }
          constructors = all.filter_map do |call|
            call.receiver if call.is_a?(Prism::CallNode) && call.name == :new
          end.to_set
          next if all.any? do |other|
            (other.is_a?(Prism::ConstantReadNode) && other.name == owner.name &&
              !other.equal?(owner.constant_path) && !constructors.include?(other)) ||
              (other.is_a?(Prism::ConstantPathNode) && other.name == owner.name) ||
              (other.is_a?(Prism::ClassNode) && other.name == owner.name && !other.equal?(owner)) ||
              (other.is_a?(Prism::ConstantWriteNode) && other.name == owner.name) ||
              (other.is_a?(Prism::ConstantPathWriteNode) && other.target.name == owner.name) ||
              (other.is_a?(Prism::DefNode) && other.name == :new && other.receiver)
          end

          helpers[owner.name] = fresh
        end
        parts.each do |part|
          nodes = part.compact_child_nodes
          nodes.each { nodes.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::DefNode) }
          # Returning a local after the mutation cannot have changed the
          # hash before the lookup. Keep earlier escapes in the use count.
          body = part.is_a?(Prism::DefNode) ? part.body : tree.statements
          if body.is_a?(Prism::StatementsNode)
            last = body.body.last
            if last.is_a?(Prism::CallNode) && !last.arguments && !last.block && %i[freeze dup clone to_h to_hash itself].include?(last.name)
              last = last.receiver
            end
            nodes.delete(last) if last.is_a?(Prism::LocalVariableReadNode)
          end
          if (fresh = copies[part]) && nodes.none? { _1.is_a?(Prism::BlockNode) }
            nodes.reject! do |node|
              next false unless node.is_a?(Prism::CallNode)

              read = node.receiver
              read.is_a?(Prism::CallNode) && fresh.include?(read.name) && (!read.receiver || read.receiver.is_a?(Prism::SelfNode))
            end
          end
          structs = text.include?("Struct.new") && texts.values.none? do |contents|
            next false unless contents.include?("Struct")

            Trees.nodes(Trees.of(contents).value).any? do |entry|
              case entry
              when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantWriteNode, Prism::ConstantTargetNode,
                   Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
                entry.name == :Struct
              when Prism::ConstantPathWriteNode
                entry.target.name == :Struct
              when Prism::CallNode
                key = entry.arguments&.arguments&.first
                entry.name == :const_set && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && key.unescaped == "Struct"
              else false
              end
            end
          end
          if structs || !helpers.empty?
            # Resolve a local only for a direct assignment and its sole
            # use. Another write or an escape could install a different
            # reader before the mutation.
            bindings = {} #: Hash[Prism::Node, Prism::Node]
            if part.is_a?(Prism::DefNode) && body.is_a?(Prism::StatementsNode) && nodes.none? { _1.is_a?(Prism::BlockNode) }
              body.body.each do |write|
                next unless write.is_a?(Prism::LocalVariableWriteNode)

                uses = nodes.select do |entry|
                  case entry
                  when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
                       Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
                       Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::BlockLocalVariableNode
                    entry.name == write.name
                  else false
                  end
                end
                next unless uses.size == 2

                use = uses.find { _1.is_a?(Prism::LocalVariableReadNode) }
                bindings[use] = write.value if use && use.location.start_offset > write.location.end_offset
              end
            end
            nodes.reject! do |node|
              next false unless node.is_a?(Prism::CallNode)

              read = node.receiver
              next false unless read.is_a?(Prism::CallNode) && !read.block && !read.arguments

              target = read.receiver
              next false unless target

              built = bindings.fetch(target, target)
              next false unless built.is_a?(Prism::CallNode) && built.name == :new && !built.block
              next true if structs && struct_string?(built, read.name)
              next false if built.arguments

              owner = built.receiver
              owner.is_a?(Prism::ConstantReadNode) && helpers.fetch(owner.name, []).include?(read.name)
            end
          end
          statements = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
          collect(nodes, names, path, found, statements)
        end
      end
      found
    end

    #: (Symbol) -> bool
    def self.mutation?(name)
      WRITES.include?(name) || (name != :! && name.end_with?("!"))
    end

    # An anonymous Struct without a block reads the positional argument
    # for the matching member. A value supplied by a record can still alias it.
    #: (Prism::CallNode, Symbol) -> bool
    def self.struct_string?(built, name)
      factory = built.receiver
      return false unless factory.is_a?(Prism::CallNode) && factory.name == :new && !factory.block
      return false unless %w[Struct ::Struct].include?(factory.receiver&.slice.to_s)

      members = factory.arguments&.arguments || []
      return false unless members.all? { _1.is_a?(Prism::SymbolNode) }

      index = members.index { _1.is_a?(Prism::SymbolNode) && _1.unescaped == name.to_s }
      args = built.arguments&.arguments || []
      return false unless index && args.none? { _1.is_a?(Prism::SplatNode) }

      own_string?(args[index])
    end

    #: (Prism::Node?) -> bool
    def self.own_string?(result)
      result.is_a?(Prism::StringNode) ||
        (result.is_a?(Prism::CallNode) && %i[+@ dup clone].include?(result.name) &&
         result.receiver.is_a?(Prism::StringNode) && !result.arguments && !result.block)
    end

    # Blocks can mutate locals from the surrounding class body. A method
    # starts a new local scope but can still refer to the same constant.
    #: (Prism::Node, Symbol?, ?Symbol?, ?Set[Symbol], ?independent: Set[String]) -> bool
    def self.default_changed?(part, constant, local = nil, constants = Set.new, independent: Set.new)
      nodes = part.compact_child_nodes
      nodes.each do |node|
        next if node.is_a?(Prism::DefNode)
        next if local && (node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode))

        nodes.concat(node.compact_child_nodes)
      end
      aliases = Set.new #: Set[Symbol]
      aliases << local if local
      constants << constant if constant
      yielded = Set.new #: Set[Prism::Node]
      shared = ->(source) do
        ((source.is_a?(Prism::ConstantReadNode) || source.is_a?(Prism::ConstantPathNode)) && source.name && constants.include?(source.name) && !independent.include?(source.slice)) ||
          (source.is_a?(Prism::LocalVariableReadNode) && aliases.include?(source.name)) || (!source.nil? && yielded.include?(source))
      end #: ^(Prism::Node?) -> bool
      assignments = nodes.filter_map { _1 if _1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::ConstantWriteNode) }
      loop do
        before = aliases.size + constants.size + yielded.size
        nodes.each do |call|
          next unless call.is_a?(Prism::CallNode) && call.block.is_a?(Prism::BlockNode)

          receiver = unwrapped_result(call.receiver)
          if %i[each map each_with_index].include?(call.name)
            next unless receiver.is_a?(Prism::ArrayNode) && receiver.elements.any? { shared.call(_1) }
          else
            next unless %i[tap then yield_self].include?(call.name) && shared.call(receiver)
          end
          block = call.block
          params = block.parameters
          if params.is_a?(Prism::ItParametersNode)
            # An inner block binds its own implicit argument.
            pending = block.compact_child_nodes
            pending.each do |entry|
              next if entry.is_a?(Prism::BlockNode) || entry.is_a?(Prism::LambdaNode) || entry.is_a?(Prism::DefNode)

              yielded << entry if entry.is_a?(Prism::ItLocalVariableReadNode)
              pending.concat(entry.compact_child_nodes)
            end
            next
          end
          first = params.parameters&.requireds&.first if params.is_a?(Prism::BlockParametersNode)
          parameter = first.name if first.is_a?(Prism::RequiredParameterNode)
          parameter = :_1 if params.is_a?(Prism::NumberedParametersNode)
          next unless parameter

          # The same parameter name in a sibling block is independent.
          # A captured variable has one extra level of depth for each
          # nested block. A parameter declared again there starts at zero.
          pending_reads = [[block, 0]] #: Array[[Prism::Node, Integer]]
          pending_reads.each do |entry, depth|
            next if entry.is_a?(Prism::DefNode) || entry.is_a?(Prism::ClassNode) || entry.is_a?(Prism::ModuleNode)

            if entry.is_a?(Prism::LocalVariableReadNode) && entry.name == parameter && entry.depth == depth
              yielded << entry
            end
            entry.compact_child_nodes.each do |child|
              nested = child.is_a?(Prism::BlockNode) || child.is_a?(Prism::LambdaNode)
              pending_reads << [child, nested ? depth + 1 : depth]
            end
          end
        end
        assignments.each do |write|
          source = unwrapped_result(write.value)
          names = write.is_a?(Prism::ConstantWriteNode) ? constants : aliases
          names << write.name if shared.call(source)
          next unless names.include?(write.name)

          aliases << source.name if source.is_a?(Prism::LocalVariableReadNode)
          constants << source.name if source.is_a?(Prism::ConstantReadNode)
        end
        break if before == aliases.size + constants.size + yielded.size
      end
      nodes.any? do |call|
        next false unless call.is_a?(Prism::CallNode) && mutation?(call.name)

        receiver = unwrapped_result(call.receiver)
        next false unless shared.call(receiver)
        next true unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name != local

        !separate_string?(call, receiver.name, nodes)
      end
    end

    # A name can refer to a new object at the point of mutation. Require
    # an immediate assignment or a block argument with known fresh values.
    #: (Prism::CallNode, Symbol, Array[Prism::Node]) -> bool
    def self.separate_string?(call, name, nodes)
      nodes.any? do |node|
        if node.is_a?(Prism::StatementsNode)
          index = node.body.index(call)
          next false unless index && index.positive?

          previous = node.body[index - 1]
          next previous.is_a?(Prism::LocalVariableWriteNode) && previous.name == name && own_string?(previous.value)
        end
        next false unless node.is_a?(Prism::CallNode) && node.name == :each

        values = node.receiver
        block = node.block
        next false unless values.is_a?(Prism::ArrayNode) && values.elements.all? { own_string?(_1) }
        next false unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode) && block.body.body.first.equal?(call)

        params = block.parameters
        next false unless params.is_a?(Prism::BlockParametersNode)

        first = params.parameters&.requireds&.first
        first.is_a?(Prism::RequiredParameterNode) && first.name == name
      end
    end

    # Rails retains a mutable default for future instances. The constant
    # can be changed by a different method or file before the next new.
    #: (Array[Prism::Node], String, Hash[String, String], Array[Facts::Model], Hash[String, String]) -> void
    def self.defaults(nodes, file, texts, models, found)
      nodes.each do |owner|
        next unless owner.is_a?(Prism::ClassNode)

        body = owner.body
        next unless body.is_a?(Prism::StatementsNode)

        body.body.each do |call|
          next unless call.is_a?(Prism::CallNode) && %i[attribute enum].include?(call.name)

          args = call.arguments&.arguments || []
          key = args.first
          options = args.last
          next unless key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
          next unless options.is_a?(Prism::KeywordHashNode)

          pair = options.elements.find { _1.is_a?(Prism::AssocNode) && key?(_1.key, "default") }
          next unless pair.is_a?(Prism::AssocNode)

          targets = models.select do |model|
            model.name.split("::").last == owner.name.to_s && model.enums.any? { _1.attribute == key.unescaped }
          end.map(&:name).to_set
          next if targets.empty?

          value = unwrapped_result(pair.value)
          local = value.name if value.is_a?(Prism::LocalVariableReadNode)
          constant = value.name if value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantWriteNode) || value.is_a?(Prism::ConstantPathNode)
          next unless local || constant

          constants = Set.new #: Set[Symbol]
          # An explicitly qualified constant can have the same name as
          # the default without sharing its string. Require both literals.
          independent = Set.new #: Set[String]
          if value.is_a?(Prism::ConstantReadNode) && body.body.any? { _1.is_a?(Prism::ConstantWriteNode) && _1.name == constant && own_string?(_1.value) }
            top = Trees.of(texts.fetch(file)).value.statements.body
            top.each do |other|
              next unless other.is_a?(Prism::ModuleNode) && other.constant_path.is_a?(Prism::ConstantReadNode)
              next unless other.body.is_a?(Prism::StatementsNode) && other.body.body.one?

              declaration = other.body.body.first
              next unless declaration.is_a?(Prism::ConstantWriteNode) && declaration.name == constant && own_string?(declaration.value)

              next if nodes.any? { _1.is_a?(Prism::ConstantPathWriteNode) && _1.target.name == constant }
              next if texts.values.any? { _1.include?("const_set") || _1.include?("remove_const") }
              next unless nodes.one? { _1.is_a?(Prism::ModuleNode) && _1.name == other.name }

              independent << "#{other.name}::#{constant}"
            end
          end
          changed = if default_changed?(owner, constant, local, constants, independent: independent)
            file
          else
            texts.each_key.find do |path|
              text = texts.fetch(path)
              next false unless constants.any? { text.include?(_1.to_s) } && (text.include?("[") || text.include?("!") || WRITES.any? { text.include?(_1.to_s) })

              tree = Trees.of(text).value
              constants.any? do |name|
                # A different class can declare an unrelated default
                # under the same short constant name.
                other = tree.statements.body.first
                if !value.is_a?(Prism::ConstantPathNode) && tree.statements.body.one? && other.is_a?(Prism::ClassNode) && other.name != owner.name &&
                   other.body.is_a?(Prism::StatementsNode) && !text.include?("::#{name}")
                  next false if other.body.body.any? { _1.is_a?(Prism::ConstantWriteNode) && _1.name == name }
                end

                default_changed?(tree, name, independent: independent) || Trees.nodes(tree).any? { _1.is_a?(Prism::DefNode) && default_changed?(_1, name, independent: independent) }
              end
            end
          end
          next unless changed

          loop do
            before = targets.size
            models.each { targets << _1.name if targets.include?(_1.superclass) }
            break if before == targets.size
          end
          targets.each { found[KEY + _1 + "#" + key.unescaped] ||= changed }
        end
      end
    end

    #: (Array[Prism::Node], Array[String], String, Hash[String, String], Array[Prism::Node]) -> void
    def self.collect(nodes, names, path, found, statements)
      calls = nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }
      writes = calls.select do |call|
        next false unless mutation?(call.name)

        receiver = call.receiver
        !receiver.is_a?(Prism::LocalVariableReadNode) || !separate_string?(call, receiver.name, nodes)
      end
      return if writes.empty?

      assignments = nodes.filter_map { _1 if _1.is_a?(Prism::LocalVariableWriteNode) }
      # Passing a looked-up string to a writer can give a record the
      # same object. Count those uses along with aliases of the hash.
      passed = Set.new #: Set[Prism::Node]
      calls.each { |call| call.arguments&.arguments&.each { passed << _1 } }
      nodes.each { passed << _1.value if _1.is_a?(Prism::AssocNode) }
      used = nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableReadNode) }.to_set
      assignments.each do |write|
        # A temporary returned after the mutation has no earlier use
        # that can pass the looked-up string to an enum writer.
        passed << write.value if used.include?(write.name) || !statements.include?(write) || statements.last.equal?(write)
      end
      pending = passed.to_a
      while (value = pending.pop)
        alternatives(value).each { pending << _1 if passed.add?(_1) }
      end
      lookups = calls.filter_map { _1.receiver if %i[[] fetch dig].include?(_1.name) && !passed.include?(_1) }.to_set
      escapes = nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableReadNode) && !lookups.include?(_1) }.to_set
      locals = assignments.group_by(&:name)

      names.each do |name|
        hashes = locals.filter_map do |local, entries|
          local if entries.one? && !escapes.include?(local) && literal_string?(entries.fetch(0).value, name)
        end.to_set
        reads = [name, "#{name}_change", "#{name}_change_to_be_saved", "#{name}_previous_change", "saved_change_to_#{name}"]
        held = Set.new #: Set[[Symbol, Integer]]
        calls.each do |call|
          value = call.arguments&.arguments&.first
          if call.name == :[]= && key?(value, name)
            value = call.arguments&.arguments&.last
          elsif call.name.to_s != "#{name}="
            next
          end
          held << [value.name, 0] if value.is_a?(Prism::LocalVariableReadNode)
        end
        calls.each do |call|
          next unless %i[new build create create! update update! assign_attributes attributes=].include?(call.name)

          options = call.arguments&.arguments&.last
          next unless options.is_a?(Prism::KeywordHashNode) || options.is_a?(Prism::HashNode)

          options.elements.each do |node|
            next unless node.is_a?(Prism::AssocNode) && key?(node.key, name)

            value = node.value
            held << [value.name, 0] if value.is_a?(Prism::LocalVariableReadNode)
          end
        end
        loop do
          before = held.size
          assignments.each do |write|
            value = write.value
            # A local may be a label, a change pair or a list of tuples.
            3.times do |depth|
              held << [write.name, depth] if exposes?(value, reads, held, hashes, depth)
              if held.include?([write.name, depth]) && value.is_a?(Prism::LocalVariableReadNode)
                held << [value.name, depth]
              end
            end
          end
          break if held.size == before
        end
        found[KEY + name] ||= path if writes.any? { exposes?(_1.receiver, reads, held, hashes, 0) }
      end
    end

    #: (Prism::Node?, String) -> bool
    def self.key?(node, name)
      (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == name
    end

    #: (Prism::Node?, String) -> bool
    def self.literal_string?(node, column)
      node.is_a?(Prism::HashNode) && node.elements.all? do |pair|
        next false unless pair.is_a?(Prism::AssocNode)
        next true if (pair.key.is_a?(Prism::SymbolNode) || pair.key.is_a?(Prism::StringNode)) && !key?(pair.key, column)

        value = pair.value
        value.is_a?(Prism::StringNode) ||
          (value.is_a?(Prism::CallNode) && value.name == :+@ && value.receiver.is_a?(Prism::StringNode))
      end
    end

    #: (Prism::Node?) -> Prism::Node?
    def self.unwrapped_result(node)
      return node unless node.is_a?(Prism::ParenthesesNode)

      body = node.body
      unwrapped_result(body.body.first) if body.is_a?(Prism::StatementsNode) && body.body.one?
    end

    # A break can return a different object even from tap. A next only
    # changes the result of a method that returns the block value.
    #: (Prism::Node?, bool) -> Array[Prism::Node]
    def self.block_exits(body, tap)
      values = [] #: Array[Prism::Node]
      return values unless body

      pending = [body] #: Array[Prism::Node]
      while (node = pending.pop)
        next if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::DefNode)
        next if node.is_a?(Prism::WhileNode) || node.is_a?(Prism::UntilNode) || node.is_a?(Prism::ForNode)

        if node.is_a?(Prism::BreakNode) || (!tap && node.is_a?(Prism::NextNode))
          args = node.arguments&.arguments
          values << args.fetch(0) if args && args.one?
        end
        pending.concat(node.compact_child_nodes)
      end
      values
    end

    # Only follow expressions whose result can be the same object.
    #: (Prism::Node) -> Array[Prism::Node]
    def self.alternatives(node)
      case node
      when Prism::CallNode
        if %i[then yield_self tap].include?(node.name)
          block = node.block
          tap = node.name == :tap
          if !tap && block.is_a?(Prism::BlockArgumentNode)
            name = block.expression
            return [] if name.is_a?(Prism::SymbolNode) && %w[dup clone].include?(name.unescaped)
          end
          body = block.body if block.is_a?(Prism::BlockNode)
          # A preceding next or break can skip even a final copy.
          result = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
          if result.is_a?(Prism::BreakNode) || (!tap && result.is_a?(Prism::NextNode))
            args = result.arguments&.arguments
            result = args&.first if args&.one?
          elsif tap
            return block_exits(body, tap) + [node.receiver].compact
          end
          result = unwrapped_result(result)
          return [] if result.is_a?(Prism::StringNode)
          return [] if result.is_a?(Prism::CallNode) && %i[dup clone].include?(result.name) &&
                       result.receiver.is_a?(Prism::LocalVariableReadNode) && !result.arguments && !result.block

          return block_exits(body, tap) + [node.receiver, body].compact
        end
        %i[to_s to_str +@ itself].include?(node.name) ? [node.receiver].compact : []
      when Prism::WhileNode, Prism::UntilNode then block_exits(node.statements, true)
      when Prism::ForNode then block_exits(node.statements, true) + [node.collection]
      when Prism::CaseNode, Prism::CaseMatchNode then [*node.conditions, node.else_clause].compact
      when Prism::WhenNode, Prism::InNode then [node.statements].compact
      when Prism::BeginNode then [node.statements, node.else_clause, node.rescue_clause].compact
      when Prism::RescueModifierNode then [node.expression, node.rescue_expression]
      when Prism::RescueNode then [node.statements, node.subsequent].compact
      when Prism::ParenthesesNode then [node.body].compact
      when Prism::StatementsNode then [node.body.last].compact
      when Prism::AndNode, Prism::OrNode then [node.left, node.right]
      when Prism::IfNode then [node.statements, node.subsequent].compact
      when Prism::UnlessNode then [node.statements, node.else_clause].compact
      when Prism::ElseNode then [node.statements].compact
      else []
      end
    end

    # Depth counts the element reads between the value and the mutation.
    # Taking a character of a string copies it. Reading a string from a
    # change pair, or from a loaded query's result, can expose the original.
    #: (Prism::Node?, Array[String], Set[[Symbol, Integer]], Set[Symbol], Integer) -> bool
    def self.exposes?(node, reads, held, hashes, depth)
      return false if depth > 2

      case node
      when Prism::BeginNode, Prism::RescueNode, Prism::RescueModifierNode, Prism::ParenthesesNode,
           Prism::WhileNode, Prism::UntilNode, Prism::ForNode,
           Prism::CaseNode, Prism::CaseMatchNode, Prism::WhenNode, Prism::InNode,
           Prism::StatementsNode, Prism::AndNode, Prism::OrNode,
           Prism::IfNode, Prism::UnlessNode, Prism::ElseNode
        alternatives(node).any? { exposes?(_1, reads, held, hashes, depth) }
      when Prism::LocalVariableReadNode then held.include?([node.name, depth])
      when Prism::CallNode
        column = reads.fetch(0)
        return depth.zero? if node.name.to_s == column
        return depth == 1 if reads.include?(node.name.to_s)

        args = node.arguments&.arguments || []
        conversion = node.name == :String && (!node.receiver || %w[Kernel ::Kernel].include?(node.receiver.slice))
        conversion ||= node.name == :try_convert && %w[String ::String].include?(node.receiver&.slice.to_s)
        if conversion && args.one?
          return depth.zero? && exposes?(args.first, reads, held, hashes, 0)
        end
        return depth == 1 if node.name == :values_at && args.any? { key?(_1, column) }

        if %i[pick pluck].include?(node.name) && args.any? { key?(_1, column) }
          return depth == (node.name == :pluck ? 1 : 0) + (args.size > 1 ? 1 : 0)
        end
        source = node.receiver
        # A shallow copy preserves array elements, but copying the
        # label itself makes a separate string.
        if %i[dup clone].include?(node.name)
          return depth.positive? && exposes?(source, reads, held, hashes, depth)
        end
        if %i[[] fetch read_attribute _read_attribute dig].include?(node.name) && key?(args.first, column)
          return false if node.name == :dig && args.size != 1
          if source.is_a?(Prism::CallNode) && source.name == :deep_dup
            original = source.receiver
            return false if original.is_a?(Prism::CallNode) && original.name == :attributes
          end
          return false if literal_string?(source, column) || (source.is_a?(Prism::LocalVariableReadNode) && hashes.include?(source.name))

          return depth.zero?
        end
        # Array slices and filters keep elements. A scalar index removes
        # one level, while dig can remove both the list and its tuple.
        case node.name
        when :to_s, :to_str, :+@
          depth.zero? && exposes?(source, reads, held, hashes, 0)
        when :then, :yield_self, :tap
          alternatives(node).any? { exposes?(_1, reads, held, hashes, depth) }
        when :itself, :compact
          exposes?(source, reads, held, hashes, depth)
        when :flatten
          return false unless depth == 1

          exposes?(source, reads, held, hashes, 1) ||
            (args.first&.slice != "0" && exposes?(source, reads, held, hashes, 2))
        when :dig
          exposes?(source, reads, held, hashes, depth + args.size)
        when :first, :last, :[], :fetch, :at
          slice = (%i[first last].include?(node.name) && !args.empty?) ||
                  (node.name == :[] && (args.size == 2 || args.first.is_a?(Prism::RangeNode)))
          return false if slice && depth.zero?

          exposes?(source, reads, held, hashes, slice ? depth : depth + 1)
        else false
        end
      else false
      end
    end
  end
end
