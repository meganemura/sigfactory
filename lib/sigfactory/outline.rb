# frozen_string_literal: true
# rbs_inline: enabled

require_relative "literal"
require "prism"
require_relative "facts"
require_relative "loaders"
require_relative "specs"
require_relative "doubts/reassigned"
require_relative "trees"

module Sigfactory
  # The classes and modules a Ruby text defines, read from the text alone,
  # for code the app's autoloaders do not load, such as its tests: Reflect
  # never sees that code, so its shape comes from what the text states. A
  # namespace here is what the text says of it: its methods as
  # Method#parameters would give them once the text is loaded, with their
  # visibility; its constants; and the superclass and mixins as written,
  # with the nesting they were written in. Which class or module a written
  # name means depends on names this text cannot see, so the caller
  # resolves them. It knows Prism and nothing of Steep, Rails, or files,
  # but for Active Support's delegate, which every Rails app has, and the
  # macros of Ruby's own Forwardable.
  # Where the text does not settle something, such as a method a block
  # defines or a class whose name depends on what another file defines, it
  # records nothing for it.
  module Outline
    # Numeric lookups use the shared, mutable array returned by all.
    # A copy or a query does not expose the array itself. Withhold the dependent
    # readers if the list escapes, even through a local assignment.
    ZONE_QUERIES = %i[map collect filter_map select filter reject sort sort_by dup clone size length count empty? first last find detect any? all? none? include? index].freeze #: Array[Symbol]

    # A yielded value or a method argument may itself be destructured.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def self.zone_bindings(node)
      Trees.nodes(node).filter_map do |param|
        case param
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::LocalVariableTargetNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::RestParameterNode, Prism::KeywordRestParameterNode
          param.name
        end
      end
    end

    # A class alias or an argument can reach a reader in another file.
    # Revisit candidate files when another such name becomes known.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.zone_list_write(texts)
      shared = Set[:TimeZone] #: Set[Symbol]
      forwarded = Set.new #: Set[[Symbol, Integer | String | Symbol]]
      loop do
        before = shared.size + forwarded.size
        texts.each do |path, text|
          return path unless zone_list_safe?(text, shared, forwarded)
        end
        return nil if before == shared.size + forwarded.size
      end
    end

    # @rbs text: String
    # @rbs shared: Set[Symbol]
    # @rbs forwarded: Set[[Symbol, Integer | String | Symbol]]
    #: (String, ?Set[Symbol], ?Set[[Symbol, Integer | String | Symbol]]) -> bool
    def self.zone_list_safe?(text, shared = Set[:TimeZone], forwarded = Set.new)
      callbacks = forwarded.include?([:call, :indirect]) && text.match?(/method|->|\{|\bdo\b/)
      return true unless callbacks || shared.any? { text.include?(_1.to_s) } || forwarded.any? { |name, _| text.include?(name.to_s) }

      parsed = Trees.parse(text)
      return false unless parsed.success?

      nodes = Trees.nodes(parsed.value)
      # A local can pass the class itself to another receiver. Follow
      # chains in either source order (a block may run after a write).
      # Keep unrelated methods' locals separate.
      scopes = {} #: Hash[Prism::Node, Prism::Node]
      nodes.each do |part|
        scope = case part
                when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then part
                else scopes.fetch(part, parsed.value)
                end
        part.compact_child_nodes.each { |child| scopes[child] = scope }
      end
      aliases = Set.new #: Set[[Prism::Node, Symbol]]
      implicit = Set.new #: Set[Prism::Node]
      yielded = Set.new #: Set[Prism::Node]
      mentions_zone = ->(root) do
        Trees.nodes(root).any? do |part|
          next true if yielded.include?(part)

          scope = scopes.fetch(part, parsed.value)
          case part
          when Prism::CallNode then forwarded.include?([part.name, :result])
          when Prism::YieldNode then scope.is_a?(Prism::DefNode) && forwarded.include?([scope.name, :yielded])
          when Prism::ForwardingArgumentsNode, Prism::SplatNode, Prism::AssocSplatNode
            anonymous = case part
                        when Prism::SplatNode then part.expression.nil?
                        when Prism::AssocSplatNode then part.value.nil?
                        else true
                        end
            anonymous && scope.is_a?(Prism::DefNode) && forwarded.any? { |name, slot| name == scope.name && slot != :result }
          when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode
            shared.include?(part.name)
          when Prism::LocalVariableReadNode then aliases.include?([scopes.fetch(part), part.name])
          else false
          end
        end
      end #: ^(Prism::Node) -> bool
      # Both alias syntaxes send the same slots to the original and
      # return the same value to callers of the new name.
      link = ->(other, original) do
        if original && other
          if %w[method public_method instance_method public_instance_method].include?(original)
            forwarded << [other.to_sym, :lookup]
          elsif %w[define_method define_singleton_method].include?(original)
            forwarded << [other.to_sym, :defines]
          end
          forwarded.to_a.each do |name, slot|
            forwarded << [original.to_sym, slot] if name.to_s == other
            forwarded << [other.to_sym, slot] if name.to_s == original && %i[result yields lookup defines].include?(slot)
          end
        end
        nil
      end #: ^(String?, String?) -> nil
      # A callable may travel through arbitrary containers and arguments.
      # Once the class reaches an indirect call, consider every method
      # object and closure, including those built in another file.
      loop do
        indirect = forwarded.include?([:call, :indirect])
        before = aliases.size + shared.size + forwarded.size + yielded.size
        nodes.each do |part|
          case part
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
               Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode
            scope = scopes.fetch(part)
            value = part.value
            aliases << [scope, part.name] if mentions_zone.call(value)
          when Prism::MultiWriteNode, Prism::MatchRequiredNode, Prism::MatchPredicateNode, Prism::ForNode, Prism::CaseMatchNode
            # Assignment, pattern matching and iteration all bind targets.
            # Only the input is evidence, never the code inside the body.
            value = case part
                    when Prism::ForNode then part.collection
                    when Prism::CaseMatchNode then part.predicate
                    else part.value
                    end
            next unless value && mentions_zone.call(value)

            targets = case part
                      when Prism::ForNode then [part.index]
                      when Prism::CaseMatchNode then part.conditions.map(&:pattern)
                      else [part]
                      end
            targets.flat_map { Trees.nodes(_1) }.each do |target|
              aliases << [scopes.fetch(target), target.name] if target.is_a?(Prism::LocalVariableTargetNode)
              case target
              when Prism::ConstantTargetNode, Prism::InstanceVariableTargetNode, Prism::ClassVariableTargetNode, Prism::GlobalVariableTargetNode
                shared << target.name
              end
            end
          when Prism::LambdaNode
            next unless indirect && part.parameters

            names = part.parameters.is_a?(Prism::NumberedParametersNode) ? part.locals : zone_bindings(part.parameters)
            Trees.nodes(part).each do |read|
              yielded << read if read.is_a?(Prism::ItLocalVariableReadNode) && part.parameters.is_a?(Prism::ItParametersNode)
              yielded << read if read.is_a?(Prism::LocalVariableReadNode) && names.include?(read.name)
            end
          when Prism::AliasMethodNode
            link.call(literal_name(part.new_name), literal_name(part.old_name))
          when Prism::CallNode
            args = part.arguments
            receiver = part.receiver
            block = part.block
            if part.name == :alias_method && args
              link.call(literal_name(args.arguments.first), literal_name(args.arguments[1]))
            end
            # A block installed as a method receives that method's
            # arguments, even without an explicit call on a Proc.
            sent = %i[send public_send __send__].include?(part.name)
            operation = sent ? literal_name(args&.arguments&.first)&.to_sym : part.name
            target = literal_name(args&.arguments&.at(sent ? 1 : 0))
            if operation && (%i[define_method define_singleton_method].include?(operation) || forwarded.include?([operation, :defines]))
              if forwarded.any? { |method, slot| (!target || method.to_s == target) && !%i[result yielded yields lookup defines indirect].include?(slot) }
                forwarded << [:call, :indirect]
              end
            end
            if indirect && operation && (%i[method public_method instance_method public_instance_method].include?(operation) || forwarded.include?([operation, :lookup]))
              forwarded << [target.to_sym, :positional] << [target.to_sym, :keywords] if target
            end
            carries = args && mentions_zone.call(args)
            if carries
              if sent
                name = literal_name(part.arguments&.arguments&.first)
                forwarded << [name.to_sym, :positional] << [name.to_sym, :keywords] if name
                forwarded << [:call, :indirect] if %w[call [] === yield bind_call].include?(name.to_s)
              elsif %i[call [] === yield bind_call].include?(part.name)
                forwarded << [:call, :indirect]
              end
            end
            reaches_block = carries || forwarded.include?([part.name, :yields]) || (receiver && mentions_zone.call(receiver))
            forwarded << [:call, :indirect] if block.is_a?(Prism::BlockArgumentNode) && reaches_block
            # After a splat the argument index is no longer a parameter
            # index. A keyword hash also fills a positional slot when
            # the method takes no keyword parameters.
            spread = false
            part.arguments&.arguments&.each_with_index do |arg, index|
              if arg.is_a?(Prism::ForwardingArgumentsNode) && mentions_zone.call(arg)
                forwarded << [part.name, :positional] << [part.name, :keywords]
                next
              end
              spread = true if arg.is_a?(Prism::SplatNode)
              next unless mentions_zone.call(arg)

              if arg.is_a?(Prism::KeywordHashNode)
                forwarded << [part.name, :hash]
                arg.elements.each do |pair|
                  next unless mentions_zone.call(pair)

                  key = pair.is_a?(Prism::AssocNode) ? literal_name(pair.key) : nil
                  forwarded << [part.name, key || :keywords]
                end
              else
                forwarded << [part.name, spread ? :positional : index]
              end
            end
            next unless block.is_a?(Prism::BlockNode)

            forwarded << [part.name, :yielded] if block.body && mentions_zone.call(block.body)
            # The receiver or an argument can reach the block through
            # any iterator, including one implemented by the application.
            # Any block can escape as a Proc through a wrapper or alias.
            next unless reaches_block || indirect

            if %i[instance_exec instance_eval class_exec class_eval].include?(part.name)
              implicit.merge(Trees.nodes(block))
            end
            if block.parameters
              parameters = block.parameters
              names = parameters.is_a?(Prism::NumberedParametersNode) ? block.locals : zone_bindings(parameters)
              Trees.nodes(block).each do |read|
                yielded << read if read.is_a?(Prism::ItLocalVariableReadNode) && parameters.is_a?(Prism::ItParametersNode)
                yielded << read if read.is_a?(Prism::LocalVariableReadNode) && names.include?(read.name)
              end
            end
          when Prism::YieldNode
            scope = scopes.fetch(part)
            if scope.is_a?(Prism::DefNode) && part.arguments && mentions_zone.call(part.arguments)
              forwarded << [scope.name, :yields]
            end
          when Prism::DefNode
            body = part.body
            if body.is_a?(Prism::StatementsNode) && (last = body.body.last) && mentions_zone.call(last)
              forwarded << [part.name, :result]
            end
            params = part.parameters
            next unless params

            forwarded.each do |method, slot|
              next unless method == part.name
              next if %i[result yielded yields lookup defines indirect].include?(slot)

              if slot == :hash || slot == :positional
                next if slot == :hash && (!params.keywords.empty? || params.keyword_rest)

                targets = [*params.requireds, *params.optionals, params.rest, *params.posts].compact
              elsif slot == :keywords
                targets = [*params.keywords, params.keyword_rest].compact
              elsif slot.is_a?(Integer)
                # The trailing arguments bind from the end. Without a
                # known total count they may also take an optional slot.
                if slot < params.requireds.size
                  targets = [params.requireds.fetch(slot)]
                else
                  targets = [params.optionals[slot - params.requireds.size], params.rest, *params.posts].compact
                end
              else
                keyword = params.keywords.find { _1.name.to_s == slot }
                targets = [keyword || params.keyword_rest].compact
              end
              targets.each do |target|
                zone_bindings(target).each { |name| aliases << [part, name] }
              end
            end
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
            name = part.target.name
            shared << name if name && mentions_zone.call(part.value)
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
               Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode,
               Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode
            shared << part.name if mentions_zone.call(part.value)
          end
        end
        break if before == aliases.size + shared.size + forwarded.size + yielded.size
      end
      queries = nodes.filter_map do |node|
        next unless node.is_a?(Prism::CallNode) && ZONE_QUERIES.include?(node.name)
        next if %i[map collect filter_map select filter reject sort_by].include?(node.name) && !node.block

        node.receiver
      end.to_set
      # A copy of the bound Method still returns the shared array.
      # Only a query on its invocation result protects the list.
      invoked = queries.filter_map do |query|
        next unless query.is_a?(Prism::CallNode) && %i[call [] ===].include?(query.name)

        query.receiver
      end.to_set
      nodes.all? do |node|
        next true unless node.is_a?(Prism::CallNode)

        sent = %i[send public_send __send__ method public_method].include?(node.name) && literal_name(node.arguments&.arguments&.first) == "all"
        next true unless node.name == :all || sent
        safe = %i[method public_method].include?(node.name) ? invoked : queries
        next true if safe.include?(node)

        # A parenthesized or conditional receiver can still name the
        # shared list. Look inside the receiver, not at its outer node.
        owner = node.receiver
        next !implicit.include?(node) if !owner || owner.is_a?(Prism::SelfNode)

        !mentions_zone.call(owner)
      end
    end

    # Unlike a constant, the unnamed module has no lexical nesting.
    ROUTES = "Rails.application.routes.url_helpers" #: String

    # A constant path as the text writes it, such as "Foo::Bar" or
    # "::Foo", with the names of the classes and modules lexically around
    # it, innermost first, as Module.nesting gives them there.
    Reference = Data.define(
      :path, #: String
      :nesting #: Array[String]
    )

    # How the outline of a concern's included block ends. No constant has
    # such a name, so it stands for the block alone, and Concerns.applied
    # takes it out.
    INCLUDED_BLOCK = "::<included>" #: String

    # One class or module as one text or several state it. record is set
    # for a class that Struct.new or Data.define with literal members
    # makes, and then superclass names Struct or Data.
    Namespace = Data.define(
      :name, #: String
      :kind, #: String
      :superclass, #: Reference?
      :includes, #: Array[Reference]
      :extends, #: Array[Reference]
      :constants, #: Array[String]
      :private_constants, #: Array[String]
      :defined_methods, #: Array[Facts::Method]
      :record, #: Facts::Record?
      :ran, #: Array[String]
      :tests #: (Reference | false)?
    )

    class Namespace
      # ran holds each statement of the body that calls a method on self
      # with literal arguments alone, as `fixtures :all`, and each
      # `require "name"` at the top of a text that opens the class or
      # module, each as Ran writes it: a library can answer names on a
      # class once such a statement has run. tests is what the body names
      # with Action View's `tests`: the constant as written, false for an
      # argument that is no constant, nil where the body calls no `tests`.
      # @rbs name: String
      # @rbs kind: String
      # @rbs superclass: Reference?
      # @rbs includes: Array[Reference]
      # @rbs extends: Array[Reference]
      # @rbs constants: Array[String]
      # @rbs private_constants: Array[String]
      # @rbs defined_methods: Array[Facts::Method]
      # @rbs record: Facts::Record?
      # @rbs ran: Array[String]
      # @rbs tests: (Reference | false)?
      #: (name: String, kind: String, superclass: Reference?, includes: Array[Reference], extends: Array[Reference], constants: Array[String], private_constants: Array[String], defined_methods: Array[Facts::Method], record: Facts::Record?, ?ran: Array[String], ?tests: (Reference | false)?) -> void
      def initialize(name:, kind:, superclass:, includes:, extends:, constants:, private_constants:, defined_methods:, record:, ran: [], tests: nil) = super
    end

    # A call with literal arguments alone, as Namespace#ran holds it: the
    # name and each argument as written, `fixtures :all`. nil for a call
    # with a receiver, a block, or an argument that is no symbol, string,
    # or number.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def self.ran(node)
      return nil unless node.receiver.nil? && node.block.nil?

      arguments = node.arguments&.arguments || []
      literal = arguments.all? { _1.is_a?(Prism::SymbolNode) || (_1.is_a?(Prism::StringNode) && !_1.heredoc?) || _1.is_a?(Prism::IntegerNode) }
      return nil unless literal

      [node.name.to_s, arguments.map(&:slice).join(", ")].reject(&:empty?).join(" ")
    end

    # Ruby makes these instance methods private wherever they are defined.
    ALWAYS_PRIVATE = %w[initialize initialize_copy initialize_clone initialize_dup respond_to_missing?].freeze #: Array[String]

    # The parameters Ruby gives a method that takes `...`.
    FORWARDING = [Facts::Parameter.new(kind: "rest", name: "*"), Facts::Parameter.new(kind: "keyrest", name: "**"),
                  Facts::Parameter.new(kind: "block", name: "&")].freeze #: Array[Facts::Parameter]

    # Every constant the text names, as written, with the names of the
    # classes and modules lexically around it, innermost first, as
    # Module.nesting gives them there when each name means what it says. A
    # path such as Net::HTTP is one reference, and the name a class or
    # module statement defines is none. A text that does not parse names
    # nothing here.
    # @rbs text: String
    #: (String) -> Array[Reference]
    def self.references(text)
      result = Trees.of(text)
      return [] unless result.success?

      referrer = Referrer.new
      result.value.accept(referrer)
      referrer.found.uniq
    end

    # The names the text calls on `tag`, as in `tag.lexxy_prompt`. Action
    # View's tag builder answers any name with an element of that name, so
    # a custom element is a method no signature can list in advance.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.tags(text)
      return [] unless text.include?("tag.")

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[String]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        if node.is_a?(Prism::CallNode) && (builder = node.receiver).is_a?(Prism::CallNode) &&
           builder.name == :tag && builder.receiver.nil? && builder.arguments.nil? && builder.block.nil? && node.name.match?(/\A[a-z_][a-z0-9_]*\z/)
          found << node.name.to_s
        end
        queue.concat(node.compact_child_nodes)
      end
      found.uniq.sort
    end

    # The lines of the defs the text writes inside a block, which Ruby may
    # run more than once, or never, and so whose method no one body
    # settles. A text that does not parse has none here. once names the
    # calls whose block the caller knows runs once, as "Module#name": a
    # call of name with no receiver and no arguments, written in the body
    # of a module that extends Module, such as ActiveSupport::Concern's
    # `class_methods do`. The defs written straight in such a block are
    # not in a block here; a block inside it still is.
    # @rbs text: String
    # @rbs once: Array[String]
    #: (String, ?once: Array[String]) -> Array[Integer]
    def self.block_defs(text, once: [])
      return [] unless text.include?("def ")

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[Integer]
      # A block is a grandchild of its module, through the body and the
      # call, so the walk keeps the blocks that run once as it meets them.
      runs_once = Set.new.compare_by_identity #: Set[Prism::Node]
      queue = [[result.value, false]] #: Array[[Prism::Node, bool]]
      while (pair = queue.pop)
        node, in_block = pair
        found << node.location.start_line if in_block && node.is_a?(Prism::DefNode)
        runs_once.merge(once_blocks(node, once))
        node.compact_child_nodes.each do |child|
          inside = in_block || (child.is_a?(Prism::BlockNode) && !runs_once.include?(child))
          queue << [child, inside]
        end
      end
      found.sort
    end

    # The defs the text writes inside a block that stand in the body of a
    # class or module the block opens by name, or in the block of a
    # `X = Struct.new(...) do` or `X = Data.define(...) do`: the line of
    # each, with the names the class may have, the likeliest first. Such a
    # body sees no local of the block, so each run of the block defines the
    # same method on the same class. Whether the class can be there without
    # the block is the caller's question, as Outline.opened answers it.
    # @rbs text: String
    #: (String) -> Array[[Integer, Array[String]]]
    def self.opened_in_blocks(text)
      return [] unless text.include?("def ")

      result = Trees.of(text)
      return [] unless result.success?

      none = [] #: Array[String]
      found = [] #: Array[[Integer, Array[String]]]
      queue = [[result.value, false, none, none]] #: Array[[Prism::Node, bool, Array[String], Array[String]]]
      while (entry = queue.pop)
        node, in_block, nesting, names = entry
        case node
        when Prism::DefNode
          own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          found << [node.location.start_line, names] if in_block && own && !names.empty?
          names = none
        when Prism::ClassNode, Prism::ModuleNode
          written = written(node.constant_path)
          names = written ? names_of(written, nesting) : none
          nesting = [names.first || "", *nesting]
        when Prism::SingletonClassNode
          names = none unless node.expression.is_a?(Prism::SelfNode)
        when Prism::BlockNode
          in_block = true
          names = none
        when Prism::ConstantWriteNode
          value = node.value
          block = (value.block if value.is_a?(Prism::CallNode) && record_maker(value))
          if block.is_a?(Prism::BlockNode) && !in_block && block.body
            queue << [block.body, true, nesting, names_of(node.name.to_s, nesting)]
            next
          end
        end
        node.compact_child_nodes.each { queue << [_1, in_block, nesting, names] }
      end
      found.sort_by(&:first)
    end

    # The lines of the defs in the body of a class that call `super`.
    # @rbs text: String
    #: (String) -> Array[Integer]
    def self.class_supers(text) = supers_in(text, Prism::ClassNode)

    # The lines of the defs and aliases that stand below a `return` at the
    # top of the text, which may keep Ruby from reading them.
    # @rbs text: String
    #: (String) -> Array[Integer]
    def self.after_return(text)
      return [] unless text.match?(/^\s*return\b/)

      result = Trees.of(text)
      return [] unless result.success?

      lines = [] #: Array[Integer]
      ended = false
      result.value.statements.body.each do |statement|
        queue = [statement] #: Array[Prism::Node]
        while (node = queue.pop)
          makes = node.is_a?(Prism::DefNode) || node.is_a?(Prism::AliasMethodNode) || (node.is_a?(Prism::CallNode) && node.name == :alias_method)
          lines << node.location.start_line if ended && makes
          ends = true if node.is_a?(Prism::ReturnNode)
          queue.concat(node.compact_child_nodes) unless !ended && (node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode))
        end
        ended ||= ends || false
      end
      lines.sort
    end

    # The lines of the defs and aliases that stand below a statement of the same body
    # that already makes an object of the class, as `EMPTY = new` does, or
    # that calls the method on self. Until Ruby reads the def, the method of
    # the name above it answers.
    # @rbs text: String
    #: (String) -> Array[Integer]
    def self.called_early(text)
      result = Trees.of(text)
      return [] unless result.success?

      lines = [] #: Array[Integer]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless (node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)) && (body = node.body).is_a?(Prism::StatementsNode)

        name = node.constant_path.slice.split("::").last
        called = Set.new #: Set[Symbol]
        body.body.each do |statement|
          inner = [statement] #: Array[Prism::Node]
          while (each = inner.pop)
            case each
            when Prism::DefNode
              lines << each.location.start_line if called.include?(each.name) || called.intersect?(MAKING)
              next
            when Prism::AliasMethodNode
              lines << each.location.start_line if called.intersect?(MAKING) || called.include?(each.new_name.then { |copy| copy.unescaped.to_sym if copy.is_a?(Prism::SymbolNode) })
            when Prism::CallNode
              on = each.receiver
              copy = each.arguments&.arguments&.first if each.name == :alias_method
              lines << each.location.start_line if each.name == :alias_method && (called.intersect?(MAKING) || called.include?(copy.is_a?(Prism::SymbolNode) ? copy.unescaped.to_sym : nil))
              called << each.name if on.nil? || on.is_a?(Prism::SelfNode) || on.slice.split("::").last == name
            end
            inner.concat(each.compact_child_nodes)
          end
        end
      end
      lines.sort
    end

    # The calls on a class that give an object of it.
    MAKING = %i[new allocate instance].to_set.freeze #: Set[Symbol]

    # The lines of the defs in the body of a module that call `super`. The
    # checker looks for the next method above Object, as it knows no class
    # that includes the module, while Ruby runs the one of that class.
    # @rbs text: String
    #: (String) -> Array[Integer]
    def self.module_supers(text) = supers_in(text, Prism::ModuleNode)

    # @rbs text: String
    # @rbs kind: Class
    #: (String, Class) -> Array[Integer]
    def self.supers_in(text, kind)
      return [] unless text.match?(/\bsuper\b/)

      result = Trees.of(text)
      return [] unless result.success?

      found = Set.new #: Set[Integer]
      queue = [[result.value, false, nil]] #: Array[[Prism::Node, bool, Integer?]]
      while (entry = queue.pop)
        node, in_module, line = entry
        case node
        when Prism::ModuleNode, Prism::ClassNode then in_module = node.is_a?(kind)
        when Prism::DefNode then line = in_module ? node.location.start_line : nil
        when Prism::SuperNode, Prism::ForwardingSuperNode then found << line if line
        end
        node.compact_child_nodes.each { queue << [_1, in_module, line] }
      end
      found.sort
    end

    # The names a constant may have as written in the classes and modules
    # of nesting, innermost first.
    # @rbs written: String
    # @rbs nesting: Array[String]
    #: (String, Array[String]) -> Array[String]
    def self.names_of(written, nesting)
      return [written.delete_prefix("::")] if written.start_with?("::")

      [*nesting.map { "#{_1}::#{written}" }, written]
    end
    private_class_method :names_of

    # The last name of each constant the text gives a class, a module, or a
    # value, once for each place, by a statement or by `const_set` with a
    # literal. nil stands for a const_set whose name the text does not say.
    # A text that does not parse gives none here.
    # @rbs text: String
    #: (String) -> Array[String?]
    def self.opened(text)
      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[String?]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode, Prism::ModuleNode then found << node.constant_path.slice.split("::").last
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode then found << node.name.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then found << node.target.name.to_s
        when Prism::ConstantPathTargetNode then found << node.name.to_s
        when Prism::CallNode
          next unless node.name == :const_set

          name = node.arguments&.arguments&.first
          found << (name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? name.unescaped : nil)
        when Prism::SymbolNode then found << nil if node.unescaped == "const_set"
        end
      end
      found
    end

    # The blocks of the calls once names, written in the body of the
    # module node.
    # @rbs node: Prism::Node
    # @rbs once: Array[String]
    #: (Prism::Node, Array[String]) -> Array[Prism::Node]
    def self.once_blocks(node, once)
      return [] if once.empty? || !node.is_a?(Prism::ModuleNode)

      body = node.body
      statements = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
      extended = statements.flat_map do |statement|
        next [] unless statement.is_a?(Prism::CallNode) && statement.receiver.nil? && statement.name == :extend

        (statement.arguments&.arguments || []).filter_map { written(_1)&.delete_prefix("::") }
      end
      names = once.filter_map do |call|
        owner, name = call.split("#", 2)
        name if extended.include?(owner)
      end
      statements.filter_map do |statement|
        next unless statement.is_a?(Prism::CallNode) && statement.receiver.nil? && statement.arguments.nil?
        next unless names.include?(statement.name.to_s)

        block = statement.block
        block if block.is_a?(Prism::BlockNode)
      end
    end

    # Only a statement at the top level runs as the spec loads. Keep
    # the line of a computed name so the report can explain the omission.
    # @rbs text: String
    #: (String) -> Array[[String, String?, Integer]]
    def self.custom_matchers(text)
      return [] unless text.include?("Matchers")

      parsed = Trees.of(text)
      return [] unless parsed.success?

      parsed.value.statements.body.filter_map do |node|
        next unless node.is_a?(Prism::CallNode) && %i[define define_negated_matcher].include?(node.name)
        next unless ["RSpec::Matchers", "::RSpec::Matchers"].include?(node.receiver&.slice)

        arguments = node.arguments&.arguments || []
        direct = node.name == :define
        next unless direct ? arguments.one? && node.block.is_a?(Prism::BlockNode) : arguments.size == 2

        first = arguments.first
        name = first.unescaped if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
        [direct ? "custom_matchers" : "negated_matchers", name, node.location.start_line]
      end
    end

    # The names the text calls with no receiver that start with be_ or
    # have_, as `expect(user).to be_admin`. RSpec's matchers answer such a
    # name in method_missing with a matcher that calls the predicate
    # admin? or has_<name>? on the value, so no signature can list them in
    # advance.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.matchers(text)
      return [] unless text.match?(/\b(?:be|have)_/)

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[String]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        found << node.name.to_s if node.is_a?(Prism::CallNode) && node.receiver.nil? && node.name.match?(/\A(?:be|have)_[a-z0-9_]+\z/)
        queue.concat(node.compact_child_nodes)
      end
      found.uniq.sort
    end

    # The questions a text asks what `env` gives, as `Rails.env.staging?` or
    # `env.staging?`: Active Support answers one about an environment of the
    # app's own in method_missing, so no signature can list them in advance.
    # One asked under another name is left to AnsweringClasses, since any
    # value may be there and most of the names would be another class's.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.environment_questions(text)
      return [] unless text.match?(/\bRails\s*(?:\.|::)\s*env\b/)

      found = [] #: Array[String]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.pop)
        found << node.name.to_s if node.is_a?(Prism::CallNode) && node.name.match?(/\A[a-z_]\w*\?\z/) && environment?(node.receiver)
        queue.concat(node.compact_child_nodes)
      end
      found.uniq.sort
    end

    # The questions a text asks of any value but self, as
    # `authenticated_by.session?`: a text that inquiry made answers each name
    # that ends so, whoever asks.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.questions(text)
      return [] unless text.include?("?")

      found = [] #: Array[String]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.pop)
        found << node.name.to_s if node.is_a?(Prism::CallNode) && node.receiver && node.name.match?(/\A[a-z_]\w*\?\z/)
        queue.concat(node.compact_child_nodes)
      end
      found.uniq.sort
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.environment?(node)
      case node
      when Prism::CallNode, Prism::LocalVariableReadNode then node.name == :env
      else false
      end
    end
    private_class_method :environment?

    # Which of the methods named the text calls, on any receiver: by name,
    # or through `send`, `public_send`, `__send__`, or `method` with the
    # name as a literal. A call with a computed name is not seen. An
    # assignment in any form calls a writer (`self.request, rest = pair`),
    # and so may whatever takes its name: an alias, or the name of a
    # writer as a symbol or a string anywhere. A method of the name that
    # calls super hands the library's own what it likes. Object#with calls
    # the writer of each keyword it is given (withs). A type of a
    # library's reader of a variable holds while only the library's own
    # code calls the public methods that write it, so a call of the app's
    # takes it away.
    # @rbs text: String
    # @rbs names: Array[String]
    # @rbs bare_outside: bool
    # classes holds, for a name that only objects of the library answer,
    # the last names of the constants whose class answers it with a method
    # of its own: a call on one of those runs that method.
    # @rbs classes: Hash[String, Set[String]]
    # needing holds the names whose method cannot run without an argument:
    # Ruby raises on a call written with none, so it runs nothing.
    # @rbs needing: Set[String]
    #: (String, Array[String], ?bare_outside: bool, ?classes: Hash[String, Set[String]], ?needing: Set[String], ?mailbox: Set[Integer]) -> Array[String]
    def self.calls(text, names, bare_outside: true, classes: {}, needing: Set.new, mailbox: Set.new)
      # A name can be written with escapes (:"reque\x73t=") or in parts
      # ("req" "uest="), which only the parser reads.
      wanted = text.include?("\\") || text.match?(SPLIT_LITERAL) || text.match?(WITH) || text.match?(CALLED) ? names : names.select { text.include?(_1.delete_suffix("=")) }
      return [] if wanted.empty?

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[String]
      queue = [[result.value, false, false]] #: Array[[Prism::Node, bool, bool]]
      while (entry = queue.pop)
        node, inside, blocked = entry
        if node.is_a?(Prism::CallNode)
          # bare_outside false leaves out a call with no receiver written
          # outside every class and module body, whose self is not an
          # object of a library's class where a test runs it.
          runs = node.arguments || !needing.include?(node.name.to_s)
          found << node.name.to_s if runs && !mailbox.include?(node.location.start_offset) && (bare_outside || inside || node.receiver) && !on_class?(node.receiver, classes[node.name.to_s])
          first = node.arguments&.arguments&.first
          if %i[send public_send __send__ method].include?(node.name) && (name = spelled(first))
            found << name
          end
        end
        found.concat(taken_names(node))
        found.concat(withs(node, names))
        within = inside || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode) ||
                 (node.is_a?(Prism::DefNode) && !blocked) || (node.is_a?(Prism::CallNode) && other_self?(node))
        children = node.compact_child_nodes
        # The key of `rescue_from Odd, with: :odd` names no method.
        children = children.drop(1) if node.is_a?(Prism::AssocNode) && node.key.is_a?(Prism::SymbolNode) && node.operator_loc.nil?
        # A word of a list of strings (`STOPWORDS = %w[was with]`) runs only
        # through a call by a computed name, which withs counts itself.
        children = children.reject { spelled(_1) == "with" && !_1.is_a?(Prism::SymbolNode) } if node.is_a?(Prism::ArrayNode)
        children.each { queue << [_1, within, blocked || node.is_a?(Prism::BlockNode)] }
      end
      wanted & found
    end

    # Whether the text defines a method of the name whose body calls super
    # in any form. A bare super hands on the parameters, and one of them may
    # have a default, so a call with no argument may reach the method above
    # with one. A text that does not parse says nothing, and gives true.
    # @rbs text: String
    # @rbs name: String
    #: (String, String) -> bool
    def self.super_from?(text, name)
      return false unless text.include?("super") && (text.include?(name) || hides_name?(text))

      result = Trees.of(text)
      return true unless result.success?

      queue = [[result.value, false]] #: Array[[Prism::Node, bool]]
      while (entry = queue.pop)
        node, inside = entry
        return true if inside && (node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode))

        # define_method(:process) { |name = :sent| super(name) } defines one too.
        named = (node.is_a?(Prism::DefNode) && node.name.to_s == name) ||
                (node.is_a?(Prism::CallNode) && !node.block.nil? && (node.arguments&.arguments || []).any? { spelled(_1) == name || (NAME_DEFINERS.include?(node.name) && spelled(_1).nil?) })
        node.compact_child_nodes.each { queue << [_1, inside || named] }
      end
      false
    end

    # The calls that define a method by the name they take.
    NAME_DEFINERS = %i[define_method define_singleton_method].freeze #: Array[Symbol]

    # The writers a node may run without calling one by name.
    #
    # Active Support's Object#with calls the writer of each keyword it is
    # given: `Time.with(zone_default: nil) { … }` calls `Time.zone_default=`,
    # and calls it again after the block. `with_options` hands its keywords
    # on to the calls in its block. A splat, which may forward keywords
    # through ruby2_keywords, and a key that is no literal may give any. A
    # plain argument gives none, since Object#with takes keywords alone.
    #
    # The name `with` as a symbol or a string gives any writer, wherever it
    # stands: what takes the name and which keywords follow is not asked,
    # since a list of the callers that take one (`send`, `try`, `to_proc`)
    # is never whole. A call by a computed name counts as a call of `with`,
    # and of each writer where the name ends in `=`. A string that is Ruby
    # counts as the code it holds, and code that is no literal as any.
    # @rbs node: Prism::Node
    # @rbs names: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]
    def self.withs(node, names)
      any = names.select { _1.end_with?("=") }
      return [] if any.empty?

      case node
      when Prism::SymbolNode then node.unescaped == "with" ? any : []
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        spelled(node) == "with" ? any : named_writers(node, any) + coded(node, names)
      when Prism::BlockArgumentNode
        # `&name.to_sym` runs a method by a name a string gave.
        expression = node.expression
        expression.is_a?(Prism::CallNode) && %i[to_sym intern].include?(expression.name) ? any : []
      when Prism::DefNode then node.name == :with && calls_super?(node.body, node.parameters) ? any : []
      when Prism::CallNode
        given = node.arguments&.arguments || []
        return keyed(given, any) if %i[with with_options].include?(node.name)
        return any if NAME_TAKERS.include?(node.name) && given.any? { !spelled(_1) && !_1.is_a?(Prism::KeywordHashNode) && !constant?(_1) }
        return any if node.name == :to_proc && node.receiver && !spelled(node.receiver)
        # `key + "="` makes the name of a writer.
        return any if %i[+ << concat].include?(node.name) && given.any? { spelled(_1) == "=" }
        return any if CODE_TAKERS.include?(node.name) && (first = given.first) && code_unread?(first)
        return [] unless NAMED_CALLS.include?(node.name) && (first = given.first) && !spelled(first)

        # A name that says nothing of itself, called with a plain argument,
        # goes unseen.
        return [] unless "with".match?(named_like(first))

        %i[send public_send __send__ try try!].include?(node.name) ? keyed(given, any) : any
      else []
      end
    end

    # The calls that take the name of a method to run or to hand on.
    NAMED_CALLS = %i[send public_send __send__ try try! method public_method instance_method public_instance_method].freeze #: Array[Symbol]

    # The calls that make a method, or an enumerator, that runs another by
    # its name.
    NAME_TAKERS = %i[alias_method delegate def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate single_delegate def_single_delegator def_single_delegators to_enum enum_for].freeze #: Array[Symbol]

    # The calls that run a string as Ruby.
    CODE_TAKERS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # Whether the code a call runs is no literal, so that coded cannot read it.
    #: (Prism::Node) -> bool
    def self.code_unread?(node) = !node.is_a?(Prism::StringNode) && !node.is_a?(Prism::InterpolatedStringNode) && !node.is_a?(Prism::BlockArgumentNode)

    #: (Prism::Node) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # The writers among any that the keywords of a call name or may name.
    # @rbs given: Array[Prism::Node]
    # @rbs any: Array[String]
    #: (Array[Prism::Node], Array[String]) -> Array[String]
    def self.keyed(given, any)
      given.flat_map do |argument|
        case argument
        when Prism::SplatNode, Prism::ForwardingArgumentsNode then any
        when Prism::KeywordHashNode
          argument.elements.flat_map do |element|
            name = spelled(element.key) if element.is_a?(Prism::AssocNode)
            name ? ["#{name}="] : any
          end
        else [] #: Array[String]
        end
      end
    end

    # The writers that an interpolated name may be: `"#{key}="` names one
    # wherever it stands, as `with` does.
    # @rbs node: Prism::Node
    # @rbs any: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]
    def self.named_writers(node, any)
      return [] if spelled(node)

      like = named_like(node)
      like.source.end_with?("=\\z") ? any.select { _1.match?(like) } : []
    end

    # The names a computed name may be: any, but for the parts an
    # interpolated one spells.
    #: (Prism::Node) -> Regexp
    def self.named_like(node)
      parts = node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode) ? node.parts.map { spelled(_1)&.then { |text| Literal.pattern(text) } || ".*" } : [".*"]
      /\A#{parts.join}\z/m
    end

    # The writers that a string reaches where it is run as Ruby. A value it
    # interpolates reads as a name.
    #: (Prism::StringNode | Prism::InterpolatedStringNode | Prism::InterpolatedSymbolNode, Array[String]) -> Array[String]
    def self.coded(node, names)
      code = node.is_a?(Prism::StringNode) ? node.unescaped : node.parts.map { spelled(_1) || "given" }.join
      return [] unless code.valid_encoding? && code.match?(CODE)

      calls(code, names)
    end

    # Where a text may hand Object#with names it does not spell.
    WITH = /\bwith(?:_options)?\b(?!:)/ #: Regexp
    # A call that may take the name of a method that it does not spell.
    CALLED = /\b(?:#{Regexp.union(NAMED_CALLS.map(&:to_s)).source})(?!\w)\s*(?:\(\s*)?[^\s:'(]|\b(?:#{NAME_TAKERS.join("|")}|#{CODE_TAKERS.join("|")}|to_proc|to_sym|intern)\b|(?:\+|<<|concat\(?)\s*["']=["']|\}=["']/ #: Regexp
    # What a string needs to hold to run a writer: an assignment, a call
    # with arguments, or a name to call.
    CODE = /=|\bwith\b\s*[\s(*]|(?:send|try!?|method)\b/ #: Regexp

    # The names that the text of a template may call, for a template with
    # no Ruby to parse, as its handler did not compile it for the facts: a
    # writer where the text may assign through its name, and any other name
    # where the text calls or names it.
    # @rbs text: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> Array[String]
    def self.template_calls(text, names)
      names.select do |name|
        base = Regexp.escape(name.delete_suffix("="))
        assigned = name.end_with?("=") ? /["']?\s*(?:(?:[-+*\/%|&^]|\|\||&&|\*\*|<<|>>)?=(?![=~>])|,)/ : /(?!\w)/
        text.match?(/[.:"']#{base}#{assigned}/)
      end
    end

    # Whether the receiver is a constant of one of the names.
    # @rbs receiver: Prism::Node?
    # @rbs classes: Set[String]?
    #: (Prism::Node?, Set[String]?) -> bool
    def self.on_class?(receiver, classes)
      return false unless classes

      case receiver
      when Prism::ConstantReadNode, Prism::ConstantPathNode then classes.include?(receiver.name.to_s)
      else false
      end
    end

    # The names a node reaches a method by without calling it by name, as
    # Outline.calls counts them. A name with no = or ! is a common word, so
    # it counts only where an alias or a method object takes it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.taken_names(node)
      case node
      when Prism::CallTargetNode then [node.name.to_s]
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then [node.write_name.to_s]
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        name = spelled(node)
        name&.end_with?("=", "!") ? [name] : []
      when Prism::AliasMethodNode
        old = node.old_name
        old.is_a?(Prism::SymbolNode) ? [old.unescaped] : []
      when Prism::CallNode
        return [] unless METHOD_NAMERS.include?(node.name)

        (node.arguments&.arguments || []).filter_map { spelled(_1) }
      when Prism::DefNode then calls_super?(node.body, node.parameters) ? [node.name.to_s] : []
      else []
      end
    end

    # Two string literals side by side, or a literal in an interpolation,
    # which give one name in parts.
    SPLIT_LITERAL = /\w["'][ \t]*["']\w|#\{\s*["':]/ #: Regexp

    # The text of a symbol or a string that its literal parts give whole, or
    # nil: `"req" "uest="` and `"req#{"uest="}"` give one name.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.spelled(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        parts = node.parts.map { spelled(_1) }
        parts.join if parts.none?(&:nil?)
      when Prism::EmbeddedStatementsNode
        body = node.statements&.body || []
        body.one? ? spelled(body.first) : nil
      end
    end

    # Whether a text may give a name that a search of it does not find, by
    # an escape (`"to_\x69"`) or in parts. A reader that looks for a word
    # before it parses a text parses this one too.
    # @rbs text: String
    #: (String) -> bool
    def self.hides_name?(text) = text.include?("\\") || text.match?(SPLIT_LITERAL)

    # The text of a string that may be code, with a call of no known method
    # for each part that the code computes. nil for any other node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.code(node)
      return node.unescaped.scrub if node.is_a?(Prism::StringNode) || node.is_a?(Prism::XStringNode)
      return unless node.is_a?(Prism::InterpolatedStringNode)

      node.parts.map { |part| spelled(part)&.scrub || code(part) || "__computed" }.join
    end

    # The calls that take a method by its name, besides those that call it.
    METHOD_NAMERS = %i[alias_method instance_method public_instance_method public_method].freeze #: Array[Symbol]

    # Whether a body calls super with arguments of its own, or gives a local
    # another value and calls a bare super, which passes on the parameters
    # as they are then. The array or the hash that gathers the arguments is
    # read again too, so a body that names it may have changed what is in it.
    # @rbs node: Prism::Node?
    # @rbs parameters: Prism::ParametersNode?
    #: (Prism::Node?, ?Prism::ParametersNode?) -> bool
    def self.calls_super?(node, parameters = nil)
      gathered = [parameters&.rest, parameters&.keyword_rest].filter_map { _1.name if _1.is_a?(Prism::RestParameterNode) || _1.is_a?(Prism::KeywordRestParameterNode) }
      queue = [node].compact
      bare = written = false
      while (current = queue.pop)
        return true if current.is_a?(Prism::SuperNode)

        bare ||= current.is_a?(Prism::ForwardingSuperNode)
        written ||= current.is_a?(Prism::LocalVariableWriteNode) || current.is_a?(Prism::LocalVariableTargetNode) ||
                    current.is_a?(Prism::LocalVariableOrWriteNode) || current.is_a?(Prism::LocalVariableAndWriteNode) ||
                    current.is_a?(Prism::LocalVariableOperatorWriteNode) ||
                    (current.is_a?(Prism::LocalVariableReadNode) && gathered.include?(current.name))
        return true if bare && written

        queue.concat(current.compact_child_nodes) unless current.is_a?(Prism::DefNode)
      end
      false
    end

    # Whether the call runs its block with a self the test does not give,
    # so a call with no receiver in it may reach a record: one that runs
    # it on another object (instance_eval and its kin), one that makes a
    # class or module of it, and a FactoryBot definition, whose attribute
    # blocks and callbacks hand a name they do not answer on to the
    # record they build. A def outside every block is a method of Object,
    # which a record answers too.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.other_self?(node)
      return false unless node.block
      return true if OTHER_SELF.include?(node.name)

      receiver = node.receiver&.slice&.delete_prefix("::")
      (%w[Class Module Struct].include?(receiver) && node.name == :new) || (receiver == "Data" && node.name == :define) ||
        (receiver == "FactoryBot" && %i[define modify].include?(node.name))
    end

    # The calls whose block runs on the object they are called on, or on
    # their argument, as self.
    OTHER_SELF = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec define_method define_singleton_method].freeze #: Array[Symbol]

    # What each module the text opens can call on its self: every name its
    # body calls, writes through a call, defines, or spells as a symbol,
    # on any receiver, keyed by the module's name as written in its
    # nesting. A module whose body passes a name it does not spell to
    # `send`, `public_send`, `__send__`, `method`, `public_method`,
    # `respond_to?`, `try`, or `try!` gets nil: it may call any name. A
    # model's record methods that no module of the model's own calls need
    # not sit on the interface the module takes as self, so the model can
    # declare them on itself, where a call reaches their def.
    # @rbs text: String
    #: (String) -> Hash[String, Array[String]?]
    def self.module_calls(text)
      return {} unless text.include?("module ")

      result = Trees.of(text)
      return {} unless result.success?

      found = {} #: Hash[String, Array[String]?]
      queue = [[result.value, []]] #: Array[[Prism::Node, Array[String]]]
      while (pair = queue.pop)
        node, nesting = pair
        if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
          inner = [*nesting, node.constant_path.slice.delete_prefix("::")]
          if node.is_a?(Prism::ModuleNode)
            name = inner.join("::")
            before = found.fetch(name, [])
            names = called(node)
            found[name] = before && names && (before + names).uniq
          end
          node.compact_child_nodes.each { queue << [_1, inner] }
        else
          node.compact_child_nodes.each { queue << [_1, nesting] }
        end
      end
      found
    end

    # The calls whose first argument names the method they reach.
    COMPUTED = %i[send public_send __send__ method public_method respond_to? try try!].freeze #: Array[Symbol]

    # The names a node's subtree calls, writes through a call, defines, or
    # spells as a symbol, or nil when it sends a name it does not spell.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]?
    def self.called(node)
      found = [] #: Array[String]
      queue = [node] #: Array[Prism::Node]
      while (current = queue.pop)
        case current
        when Prism::CallNode
          found << current.name.to_s
          if COMPUTED.include?(current.name)
            first = current.arguments&.arguments&.first
            case first
            when Prism::SymbolNode, Prism::StringNode then found << first.unescaped
            when nil then nil
            else return nil
            end
          end
        when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode
          found << current.read_name.to_s << current.write_name.to_s
        when Prism::DefNode then found << current.name.to_s
        when Prism::SymbolNode then found << current.unescaped
        end
        queue.concat(current.compact_child_nodes)
      end
      found.uniq
    end

    # The classes a text makes an object of with allocate, which runs no
    # initialize and so sets no variable: each as the last part of the
    # constant it is called on, or nil where the text shows no constant, as
    # for the name as a symbol. An object made so gives nil for a variable
    # that every initialize of the library sets.
    #: (String) -> Array[String?]
    def self.allocated(text)
      return [] unless text.include?("allocate")

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[String?]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        case node
        when Prism::CallNode
          if node.name == :allocate
            on = node.receiver
            found << (on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode) ? on.name.to_s : nil)
          end
        when Prism::SymbolNode, Prism::StringNode then found << nil if node.unescaped == "allocate"
        end
        queue.concat(node.compact_child_nodes)
      end
      found.uniq
    end

    # Where the text writes the instance variables named, as `writes`
    # sees them, each with the plain class whose own object the write is
    # on, or nil. A write is on a plain class's object when it sits in
    # the body of a class statement, or in a def there, and on self: not
    # in a module, not at the top, not in `class << self`, and not in a
    # block of an `_eval` or `_exec` call, which can change self. A
    # write of `instance_variable_set` with a receiver is on that
    # receiver, so it has none. A class is plain in the text when its
    # statements name no superclass but Object, and its body calls no
    # include, extend, or prepend; `plain` says which classes some text
    # makes not plain. A library's object that a reader of the variable
    # belongs to can only be an instance of a class that is not plain, so
    # a write on a plain class's object leaves the variable to the
    # library.
    # @rbs text: String
    # @rbs names: Array[String]
    # possible asks for an app's text what may write a library's variable,
    # so a symbol or a string of the variable's name counts wherever it
    # stands, but for a read, and a write under a name that the text
    # computes counts for the variables that the text spells
    # (spelled_names). A write that shows no name of the library's is
    # what its types take for granted that no code does. A library source
    # audit still needs positive evidence that a slot is written.
    # @rbs possible: bool
    # A template runs on an object of its view class, which view names, so
    # a write on self there is on that object, whatever its name.
    # @rbs view: String?
    #: (String, Array[String], ?possible: bool, ?view: String?) -> Array[[String, String?]]
    def self.writes_on(text, names, possible: false, view: nil)
      # An attribute writer names the variable with no @, attr_internal
      # with no @_, and a name written with escapes only the parser reads.
      internal = text.include?("attr_internal")
      computed = text.include?("\\") || (possible && (text.include?("\#{") || text.match?(SPLIT_LITERAL)))
      wanted = computed ? names : names.select { text.include?(_1.delete_prefix("@")) || text.include?(_1.delete_prefix("@_")) && (possible || internal) }
      return [] if wanted.empty?

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[[String, String?]]
      here = nil #: Array[String]?
      taken = Set.new.compare_by_identity #: Set[Prism::Node]
      core = CORE_ITERATORS.flat_map { |owner, iterators| iterators.map { "#{owner}##{_1}" } }
      queue = [[result.value, view]] #: Array[[Prism::Node, String?]]
      nesting = {} #: Hash[Prism::Node, Array[String]]
      nesting[result.value] = []
      while (pair = queue.pop)
        node, owner = pair
        around = nesting.fetch(node)
        case node
        when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
          name = possible ? spelled(node) : nil
          # A method object, an alias, or a send of the writer: which
          # arguments reach it is not asked.
          found.concat((here ||= spelled_names(result.value, wanted)).map { [_1, nil] }) if name == "instance_variable_set"
          found << [name, nil] if name && wanted.include?(name) && !taken.include?(node)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
          found << [node.name.to_s, owner] if wanted.include?(node.name.to_s)
        when Prism::CallNode
          first = node.arguments&.arguments&.first
          taken << first if first && IVAR_READS.include?(node.name.to_s)
          if node.name == :instance_variable_set
            name = spelled(first)
            slots = wanted & [name.to_s]
            slots = here ||= spelled_names(result.value, wanted) if name.nil? && possible
            found.concat(slots.map { [_1, node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? owner : nil] })
          end
          # A send of the name, or a method object's call, on any object.
          found.concat((literals(node.arguments&.arguments || []) & wanted).map { [_1, nil] }) unless IVAR_READS.include?(node.name.to_s)
          (attribute_writes(node, result.value) & wanted).each do |name|
            found << [name, node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? owner : nil]
          end
        end
        found.concat(coded_writes(node, names, result.value).map { [_1, nil] }) if possible && (node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode))
        inner, inner_nesting = within(node, owner, around)
        # The method that takes a block may run it on another object, as
        # define_method does.
        inner = nil if possible && node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode) && !followed_block?(node, core)
        node.compact_child_nodes.each do |child|
          nesting[child] = inner_nesting
          queue << [child, inner]
        end
      end
      found
    end

    # @rbs!
    #   self.@spellings: Hash[String, [Set[String], Array[Regexp]]]

    # The texts whose spellings are kept at most.
    SPELLINGS = 4_000 #: Integer

    # Which names of a library's variables or methods a text spells, for a
    # write or a definition there under a name that it computes: by a symbol
    # or a string of the name, with its @ or without
    # (`%i[request].each { set("@#{_1}") }`), or by an interpolation whose
    # written part says more than the @ and fits (`"@_req#{rest}"`).
    # @rbs root: Prism::Node
    # @rbs names: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]
    def self.spelled_names(root, names) = spelled_among(spellings(root), names)

    # spelled_names of a text. What the text spells is kept, since a caller
    # that has one name at a time asks for hundreds of the same text, and
    # each walked the whole tree.
    # @rbs text: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> Array[String]
    def self.spelled_in(text, names)
      kept = @spellings ||= {} #: Hash[String, [Set[String], Array[Regexp]]]
      kept.shift if kept.size >= SPELLINGS && !kept.key?(text)
      spelled_among(kept[text] ||= spellings(Trees.of(text).value), names)
    end

    # The symbols and the strings of a text, and what fits each of its
    # interpolations.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> [Set[String], Array[Regexp]]
    def self.spellings(root)
      written = literals([root]).to_set
      patterns = [] #: Array[Regexp]
      nodes = [root] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

        patterns.concat(fitting(node.parts.map { spelled(_1) || GIVEN }.join))
      end
      [written, patterns]
    end
    private_class_method :spellings

    # @rbs spellings: [Set[String], Array[Regexp]]
    # @rbs names: Array[String]
    #: ([Set[String], Array[Regexp]], Array[String]) -> Array[String]
    def self.spelled_among(spellings, names)
      written, patterns = spellings
      names.select do |name|
        [name, name.delete_prefix("@"), name.delete_prefix("@_")].any? { written.include?(_1) } || patterns.any? { name.match?(_1) }
      end
    end

    # Which names stand in a symbol or a string of a text, whole or in a
    # longer one, as in a string of code.
    # @rbs root: Prism::Node
    # @rbs names: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]
    def self.words(root, names)
      written = literals([root]).map(&:b)
      names.select { |name| written.any? { _1.include?(name.b) } }
    end

    # What a name must match to be one that holds a given value (GIVEN), or
    # nothing where no more than the @ is written, or where a written part is
    # of bytes that are not UTF-8, which no name of a library's holds.
    # @rbs name: String
    #: (String) -> Array[Regexp]
    def self.fitting(name)
      return [] unless name.valid_encoding? && name.include?(GIVEN) && name.gsub(GIVEN, "").match?(/\w/)

      [/\A#{Regexp.escape(name).gsub(GIVEN, ".*")}\z/m]
    end

    # The variables a string writes where it is run as Ruby, as
    # `instance_eval("@request = nil")` does. A value it interpolates reads
    # as a name, so a variable named with one may be any that fits, or any
    # that the text around the string spells.
    # @rbs node: Prism::StringNode | Prism::InterpolatedStringNode
    # @rbs names: Array[String]
    # @rbs root: Prism::Node
    #: (Prism::StringNode | Prism::InterpolatedStringNode, Array[String], Prism::Node) -> Array[String]
    def self.coded_writes(node, names, root)
      code = node.is_a?(Prism::StringNode) ? node.unescaped : node.parts.map { spelled(_1) || GIVEN }.join
      return [] unless code.valid_encoding? && code.match?(CODED_WRITE)

      result = Trees.parse(code)
      return [] unless result.success?

      given = ivar_writes(result.value).filter_map(&:first).select { _1.include?(GIVEN) }
      fits = given.flat_map { fitting(_1) }
      any = spelled_names(root, names) unless given.empty?
      (writes_on(code, names, possible: true).map(&:first) + (any || []) + names.select { |name| fits.any? { name.match?(_1) } }).uniq
    end

    # What stands for a value that a string of code interpolates.
    GIVEN = "given__value" #: String
    # What a string needs to hold to write an instance variable.
    CODED_WRITE = /@\w|instance_variable_set|attr/ #: Regexp

    # The calls that make a writer of an instance variable, whose name they
    # take with no @. The writer runs on any object of the class, so its
    # write counts though no text names the variable.
    WRITER_MACROS = %w[attr_writer attr_accessor attr attr_internal attr_internal_writer attr_internal_accessor class_attribute].freeze #: Array[String]

    # The calls that take a variable's name and leave it as it is, and
    # instance_variable_set, whose object writes_on reads.
    IVAR_READS = %w[instance_variable_get instance_variable_defined? instance_variable_set].freeze #: Array[String]

    # The variables that a call makes a writer of, by one of
    # WRITER_MACROS or by its name in a send. Where an argument is no
    # literal, as in `attr_writer(*NAMES)`, it may be any name the text
    # holds as a symbol or a string.
    # @rbs node: Prism::CallNode
    # @rbs root: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> Array[String]
    def self.attribute_writes(node, root)
      given = node.arguments&.arguments || []
      called = node.name.to_s
      first = given.first
      if FORWARDERS.include?(called) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
        called = first.unescaped
        given = given.drop(1)
        given = [root] if given.empty?
      end
      return [] unless WRITER_MACROS.include?(called)

      if called == "class_attribute" && (options = given.last).is_a?(Prism::KeywordHashNode)
        return [] if no_instance_writer?(options)

        given = given[0...-1].to_a
      end
      given = [root] unless given.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      mark = called.start_with?("attr_internal") ? "@_" : "@"
      literals(given).map { "#{mark}#{_1}" }
    end

    # Whether the options of a class_attribute leave the instances with no
    # writer, as a literal false of instance_writer does, or one of
    # instance_accessor with no other option that the text does not settle.
    # @rbs options: Prism::KeywordHashNode
    #: (Prism::KeywordHashNode) -> bool
    def self.no_instance_writer?(options)
      given = {} #: Hash[String, Prism::Node]
      options.elements.each do |pair|
        return false unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

        given[key.unescaped] = pair.value
      end
      (given["instance_writer"] || given["instance_accessor"]).is_a?(Prism::FalseNode)
    end

    # The symbols and strings written under the nodes.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[String]
    def self.literals(nodes)
      queue = nodes.dup
      found = [] #: Array[String]
      while (node = queue.pop)
        found << node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
        queue.concat(node.compact_child_nodes)
      end
      found
    end

    # The names that reach a method by another method: a send, a Method, a
    # Proc of a name, or an eval of code. A call of one of them by a literal
    # name forwards whatever name it is handed, so it counts as a name the
    # text does not give.
    FORWARDERS = %w[send public_send __send__ method public_method instance_method public_instance_method singleton_method to_proc
                    instance_eval instance_exec class_eval class_exec module_eval module_exec eval].freeze #: Array[String]

    # The ones that take the name of a method and nothing else that runs.
    NAME_FORWARDERS = (FORWARDERS - %w[to_proc instance_eval instance_exec class_eval class_exec module_eval module_exec eval]).freeze #: Array[String]

    # The calls whose first argument variable_sets_in reads as the name of a
    # method or a variable.
    SELECTED_CALLS = %i[instance_variable_set send public_send __send__ enum_for to_enum method public_method instance_method public_instance_method singleton_method
                     respond_to? method_defined?].freeze #: Array[Symbol]

    # Whether a call that is handed these names (nil for one that the text does
    # not give), the first of them a forwarder's, may come to write a variable
    # with them. `permit(:method, :amount)` would come to `method(:amount)` at
    # most, where the text says all that a write by a name needs.
    # @rbs names: Array[String?]
    #: (Array[String?]) -> bool
    def self.forwards_a_write?(names)
      name = names.find { |each| each.nil? || !NAME_FORWARDERS.include?(each) }
      name.nil? || name == "instance_variable_set" || FORWARDERS.include?(name) || ATTRIBUTE_WRITERS.include?(Literal.symbol(name))
    end

    # The writes of an instance variable that the checker does not see, or
    # sees on the wrong object, each with the variable's name, or nil when
    # the text does not give it, and its line:
    # - instance_variable_set writes on whatever object it is called on, and
    #   a send of its name, a Method or Proc of it, or a send, Method, or
    #   Proc whose name the text does not give (a send with three arguments
    #   or a splat, as instance_variable_set needs) can be one;
    # - a block of instance_eval, instance_exec, and the class and module
    #   forms runs with another self, which the checker does not follow;
    # - a string that an eval runs, read as Ruby when it is a literal;
    # - `rescue => @error` and `for @item in items` write what the checker
    #   gives no type.
    # iterators names the core iterators, as "Class#name", whose block
    # runs with self as it is (Outline.followed_block?), which the caller
    # found no text gives another body. responders names the classes,
    # as "Owner" with no leading colons, whose defs' `respond_to` blocks
    # run with self as it is (Outline.responded_blocks), for the format
    # methods formats names.
    # @rbs text: String
    # @rbs iterators: Array[String]
    # @rbs responders: Set[String]
    # owned holds the names of the app's constants (Loaders.owned): a loader
    # told to build a class of another name builds none of the app's.
    # @rbs formats: Set[String]
    # @rbs owned: Set[String?]
    # kept holds where the blocks start that the caller found to run with
    # self as it is (BlockSelf). A class or module statement in a
    # block has its own self, and a call on self by a computed name, or in a
    # module's def, is left to own_variable_sets.
    # @rbs kept: Set[Integer]
    # @rbs mails: Set[Integer] -- the calls that GivenNames.mails_in gives
    #: (String, ?iterators: Array[String], ?responders: Set[String], ?formats: Set[String], ?owned: Set[String?], ?kept: Set[Integer], ?mails: Set[Integer]) -> Array[[String?, Integer]]
    def self.variable_sets(text, iterators: [], responders: Set.new, formats: Set.new, owned: Set[nil], kept: Set.new, mails: Set.new)
      result = Trees.of(text)
      return [] unless result.success?

      own = own_sets_below(result.value, []).to_set { _1[3] }
      variable_sets_in(result.value, own, iterators, responded_blocks(result.value, responders, formats), owned, kept:, mails:)
    end

    # The iterators that the class of a literal defines itself and that
    # call their block with `yield`, so it runs with the caller's self.
    # Only a method the class defines itself counts: a module the texts
    # include in the class sits below it and cannot answer the name first,
    # as it could one of Enumerable's. A block passed to one of them on a
    # literal writes on the caller's self, as code outside a block does.
    CORE_ITERATORS = {
      "Array" => %w[each each_index reverse_each map collect select filter reject any? all? none? count sum cycle take_while
                    delete_if keep_if map! select! reject!],
      "Hash" => %w[each each_pair each_key each_value select filter reject any? transform_values delete_if keep_if],
      "Range" => %w[each reverse_each step count],
      "Integer" => %w[times upto downto]
    }.freeze #: Hash[String, Array[String]]

    # The class of a literal receiver: an array, a hash, a range, or an
    # integer, also in parentheses.
    # @rbs receiver: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal_class(receiver)
      if receiver.is_a?(Prism::ParenthesesNode) && (body = receiver.body).is_a?(Prism::StatementsNode) && body.body.size == 1
        receiver = body.body.first
      end
      case receiver
      when Prism::ArrayNode then "Array"
      when Prism::HashNode then "Hash"
      when Prism::RangeNode then "Range"
      when Prism::IntegerNode then "Integer"
      end
    end

    # Whether a call passes its literal block to one of iterators on a
    # literal whose class defines it: the core method yields to the block,
    # so self stays the caller's.
    # @rbs call: Prism::CallNode
    # @rbs iterators: Array[String]
    #: (Prism::CallNode, Array[String]) -> bool
    def self.followed_block?(call, iterators)
      return false unless call.block.is_a?(Prism::BlockNode)

      owner = literal_class(call.receiver)
      !owner.nil? && iterators.include?("#{owner}##{call.name}")
    end

    # Limit the experimental collector contract to direct registrations
    # in the three formats covered by the response write inventory.
    RESPONSE_FORMATS = %w[html json rss].freeze #: Array[String]

    # A handler can reach the collector without a lexical read, for
    # example with send(:eval, "format") or instance_eval("format").
    RESPONSE_OBSERVERS = (OTHER_SELF + %i[binding eval send public_send __send__ method public_method]).freeze #: Array[Symbol]

    # The blocks that Action Controller's `respond_to` runs with `call`,
    # so with the self of the def that wrote them, in the defs of the
    # responders (classes, by full name with no leading colons): the block
    # of a `respond_to` with no receiver and no argument whose one
    # parameter, a required one, the block never writes, and the literal
    # block of each call on that parameter written straight in its body,
    # as `format.html { ... }`, where formats holds its name. The caller decides where the shipped
    # contract on `respond_to` stands and that no text defines
    # `respond_to`. A block in such a block, a block of a call on another
    # receiver (`format.html.phone { ... }`), and a block handed on by `&`
    # are not followed.
    # @rbs tree: Prism::Node
    # @rbs responders: Set[String]
    # @rbs formats: Set[String]
    #: (Prism::Node, Set[String], Set[String]) -> Set[Prism::Node]
    def self.responded_blocks(tree, responders, formats)
      found = Set.new #: Set[Prism::Node]
      return found if responders.empty?

      queue = [[tree, [], false]] #: Array[[Prism::Node, Array[String], bool]]
      queue.each do |node, nesting, inside|
        case node
        when Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode
          # Singleton defs and blocks can run with another self.
          next
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          name = path.is_a?(Prism::ConstantReadNode) || path.is_a?(Prism::ConstantPathNode) ? path.full_name.delete_prefix("::") : nil
          next if name.nil?

          inner = [*nesting, name]
          node.compact_child_nodes.each { queue << [_1, inner, false] }
          next
        when Prism::DefNode
          node.compact_child_nodes.each { queue << [_1, nesting, node.receiver.nil? && responders.include?(nesting.join("::"))] }
          next
        when Prism::CallNode
          blocks = inside ? respond_to_formats(node, formats) : nil
          found.merge(blocks) if blocks
        end
        node.compact_child_nodes.each { queue << [_1, nesting, inside] }
      end
      found
    end

    # The block of a `respond_to` call written as Action Controller reads
    # it, with the literal blocks of the calls on its parameter, or nil.
    # @rbs call: Prism::CallNode
    # @rbs formats: Set[String]
    #: (Prism::CallNode, Set[String]) -> Array[Prism::Node]?
    def self.respond_to_formats(call, formats)
      block = call.block
      return nil unless call.name == :respond_to && call.receiver.nil? && call.arguments.nil? && block.is_a?(Prism::BlockNode)

      parameters = block.parameters
      list = parameters.is_a?(Prism::BlockParametersNode) && parameters.locals.empty? ? parameters.parameters : nil
      return nil unless list && list.requireds.size == 1 && list.optionals.empty? && list.rest.nil? && list.posts.empty? &&
                        list.keywords.empty? && list.keyword_rest.nil? && list.block.nil?

      param = list.requireds.first
      return nil unless param.is_a?(Prism::RequiredParameterNode)

      name = param.name
      # A write of the parameter, at any depth, may hand it another object.
      nodes = [block.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        written = case node
                  when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
                       Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
                    node.name == name
                  else false
                  end
        return nil if written

        nodes.concat(node.compact_child_nodes)
      end
      blocks = [block] #: Array[Prism::Node]
      statements = block.body.is_a?(Prism::StatementsNode) ? block.body.body : [] #: Array[Prism::Node]
      # A later escape can expose an earlier registration as a Proc
      # and let another object execute it with a different self.
      receivers = Set.new #: Set[Prism::Node]
      statements.each do |statement|
        return nil unless statement.is_a?(Prism::CallNode) && statement.arguments.nil? && formats.include?(statement.name.to_s)

        receiver = statement.receiver
        return nil unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == name && receiver.depth.zero?

        receivers << receiver
        inner = statement.block
        next unless inner
        return nil unless inner.is_a?(Prism::BlockNode) && inner.parameters.nil?

        blocks << inner
      end
      return nil if blocks.one?

      nodes.each do |node|
        return nil if node.is_a?(Prism::LocalVariableReadNode) && node.name == name && !receivers.include?(node)
        return nil if node.is_a?(Prism::CallNode) && RESPONSE_OBSERVERS.include?(node.name)
      end
      blocks
    end

    # The calls of instance_variable_set on self (or no receiver), and the
    # variables a rescue or a for writes, written in an instance method of a
    # class or a module, outside any block: each with the class or module,
    # the variable (nil where the text does not give its name), the line, the
    # offset, and the method. Such a call writes on an object of the class,
    # of a subclass, or of what mixes the module in; a block may run with
    # another self.
    # Only a plain name in a statement at the top of the text, or in another
    # such statement, is sure to name what it opens: it opens the constant of
    # the statement around it, and never one from further out, where a path
    # may resolve elsewhere. The caller drops a class a constant write names.
    # @rbs text: String
    #: (String) -> Array[[String, String?, Integer, Integer, String]]
    def self.own_variable_sets(text)
      result = Trees.of(text)
      return [] unless result.success?

      own_sets_below(result.value, [])
    end

    # @rbs tree: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> Array[[String, String?, Integer, Integer, String]]
    def self.own_sets_below(tree, nesting)
      body = tree.is_a?(Prism::ProgramNode) ? tree.statements : (tree.body if tree.is_a?(Prism::ClassNode) || tree.is_a?(Prism::ModuleNode))
      return [] unless body

      body.compact_child_nodes.flat_map do |node| #$ [String, String?, Integer, Integer, String]
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          path.is_a?(Prism::ConstantReadNode) ? own_sets_below(node, [*nesting, path.name.to_s]) : []
        when Prism::DefNode
          next [] unless node.receiver.nil? && !nesting.empty?

          own_calls(node).map { |call, variable| ["::#{nesting.join("::")}", variable, call.location.start_line, call.location.start_offset, node.name.to_s] }
        else []
        end
      end
    end

    # The methods whose new name may write a constant the text does not
    # name, or run code that may.
    ALIASED_RUNNERS = %w[const_set send public_send __send__ eval class_eval module_eval instance_eval instance_exec class_exec module_exec
                         const_get load require require_relative autoload method instance_method public_method public_instance_method
                         singleton_method define_method alias_method].freeze #: Array[String]

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal_name(node)
      node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil
    end

    # Classes that turn a string into code that runs, as an eval does.
    STRING_RUNNERS = %w[InstructionSequence ERB Erubi RubyVM].freeze #: Array[String]

    # The last segment of each constant a text writes, by assignment or by
    # const_set, or nil where the text may write a constant it does not
    # name: a computed const_set, a string that runs as code, or a file
    # named at run time.
    # A class a constant write names may be another class's object.
    # @rbs text: String
    #: (String) -> Array[String?]
    def self.constant_writes(text)
      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[String?]
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode
          found << node.name.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
          found << node.target.name&.to_s
        when Prism::ConstantTargetNode then found << node.name.to_s
        when Prism::ConstantPathTargetNode then found << node.name&.to_s
        when Prism::AliasMethodNode
          # A new name for a runner calls it where the text does not name it.
          old = node.old_name
          name = old.is_a?(Prism::SymbolNode) ? old.unescaped : nil
          found << nil if name.nil? || ALIASED_RUNNERS.include?(name)
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          # A compiler that runs a string (an instruction sequence, an ERB
          # template) may write any constant, as an eval does.
          found << nil if STRING_RUNNERS.include?(node.name.to_s)
        when Prism::CallNode
          if %i[load require require_relative autoload].include?(node.name) && node.receiver.nil?
            # A file named at run time is code the text does not hold.
            arguments = node.arguments&.arguments || []
            found << nil unless arguments.all? { |argument| argument.is_a?(Prism::SymbolNode) || argument.is_a?(Prism::StringNode) }
          elsif node.name == :const_get
            # const_get reaches a string runner without naming it as a constant.
            first = node.arguments&.arguments&.first
            name = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
            found << nil if name.nil? || STRING_RUNNERS.any? { |runner| name.split("::").include?(runner) }
          elsif node.name == :alias_method || (%i[send public_send __send__].include?(node.name) && literal_name(node.arguments&.arguments&.first) == "alias_method")
            arguments = node.arguments&.arguments || []
            arguments = arguments.drop(1) unless node.name == :alias_method
            name = literal_name(arguments[1])
            found << nil if name.nil? || ALIASED_RUNNERS.include?(name)
          elsif %i[const_set send public_send __send__].include?(node.name)
            first = node.arguments&.arguments&.first
            name = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
            if node.name == :const_set
              found << name
            elsif name.nil? || ALIASED_RUNNERS.include?(name)
              found << nil
            end
          elsif %i[eval class_eval module_eval instance_eval].include?(node.name) && node.arguments
            # A string an eval runs may write any constant.
            found << nil
          elsif %i[method public_method instance_method public_instance_method singleton_method to_proc].include?(node.name)
            # A Method or Proc of const_set, or of a name the text does not
            # give, may write any constant.
            first = node.name == :to_proc ? node.receiver : node.arguments&.arguments&.first
            name = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
            found << nil if (first || node.name == :to_proc) && (name.nil? || ALIASED_RUNNERS.include?(name))
          end
        end
      end
      found
    end

    # The instance variables that a rescue or a for writes, as
    # `rescue => @error` and `for @item in items` do.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::InstanceVariableTargetNode]
    def self.ivar_targets(node)
      left = [node.is_a?(Prism::RescueNode) ? node.reference : (node.index if node.is_a?(Prism::ForNode))].compact #: Array[Prism::Node]
      found = [] #: Array[Prism::InstanceVariableTargetNode]
      while (target = left.pop)
        found << target if target.is_a?(Prism::InstanceVariableTargetNode)
        left.concat(target.compact_child_nodes)
      end
      found
    end

    # @rbs definition: Prism::DefNode
    #: (Prism::DefNode) -> Array[[Prism::Node, String?]]
    def self.own_calls(definition)
      found = [] #: Array[[Prism::Node, String?]]
      nodes = [definition.parameters, definition.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        next if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) ||
                node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)

        if node.is_a?(Prism::CallNode) && node.name == :instance_variable_set && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          first = node.arguments&.arguments&.first
          found << [node, literal_name(first)]
        end
        ivar_targets(node).each { found << [_1, _1.name.to_s] }
        nodes.concat(node.compact_child_nodes)
      end
      found
    end

    # own holds the offsets of the calls own_variable_sets gives, which
    # reach one family and are left to it.
    # @rbs tree: Prism::Node
    # @rbs own: Set[Integer]
    # @rbs iterators: Array[String]
    # @rbs responded: Set[Prism::Node]
    # @rbs owned: Set[String?]
    # @rbs kept: Set[Integer]
    # @rbs mails: Set[Integer] -- the calls that GivenNames.mails_in gives
    #: (Prism::Node, ?Set[Integer], ?Array[String], ?Set[Prism::Node], ?Set[String?], ?kept: Set[Integer], ?mails: Set[Integer]) -> Array[[String?, Integer]]
    def self.variable_sets_in(tree, own = Set.new, iterators = [], responded = Set.new, owned = Set[nil], kept: Set.new, mails: Set.new)
      followed = responded.dup #: Set[Prism::Node]
      literal = ->(node) { node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil } #: ^(Prism::Node?) -> String?
      found = [] #: Array[[String?, Integer]]
      named = Set.new #: Set[Prism::Node]
      loaders = Loaders.new(owned)
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        # A loader that revives an object from data sets its variables to
        # whatever the data holds, with no write the checker sees, on any
        # class it may build.
        found << [nil, node.location.start_line] if loaders.builds?(node) || (node.is_a?(Prism::DefNode) && Loaders::HOOKS.include?(node.name))
        # The name as a value reaches the method without a send:
        # `:instance_variable_set.to_proc.call(box, :@x, 1)`, `&:send`.
        value = literal.(node)
        found << [nil, node.location.start_line] if value == "instance_variable_set" && !named.include?(node)
        if node.is_a?(Prism::BlockArgumentNode) && FORWARDERS.include?(literal.(node.expression).to_s)
          found << [nil, node.location.start_line]
        end
        # Any block or lambda may run with another self: define_method,
        # instance_exec, or a callee that hands it to either.
        found.concat(ivar_writes(node, bodies: false)) if (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && !followed.include?(node)
        ivar_targets(node).each { found << [_1.name.to_s, _1.location.start_line] unless own.include?(_1.location.start_offset) }
        next unless node.is_a?(Prism::CallNode)

        # A core iterator yields to its block, which writes on this self.
        # The call is read before its block, which is one of its children.
        block = node.block
        followed << block if block && (followed_block?(node, iterators) || kept.include?(block.location.start_offset))

        args = node.arguments&.arguments || []
        line = node.location.start_line
        # Forwarding can supply the selector, variable name and value
        # together, or both arguments after a computed selector.
        splat = args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        first = args.first
        name = literal.(first)
        # Any other call may keep the name and send it later, as
        # `enum_for(:instance_variable_set, :@x, 1)` does.
        if SELECTED_CALLS.include?(node.name)
          named << first if first
        elsif name && FORWARDERS.include?(name) && args.size > 1 && forwards_a_write?(args.map { literal.(_1) })
          found << [nil, line]
        end
        case node.name
        when :instance_variable_set
          found << [name, line] unless own.include?(node.location.start_offset)
        when :binding
          # A binding hands self to code the text does not show, such as a
          # template that ERB runs.
          found << [nil, line] if args.empty?
        when :attr_writer, :attr_accessor, :attr, :attr_internal, :attr_internal_writer, :attr_internal_accessor, :class_attribute
          found.concat(attribute_names(node.name, args, line)) unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when :to_proc
          receiver = node.receiver
          found << [nil, line] unless receiver.is_a?(Prism::SymbolNode) && !FORWARDERS.include?(receiver.unescaped)
        when :send, :public_send, :__send__, :enum_for, :to_enum
          if name == "instance_variable_set"
            found << [literal.(args[1]), line]
          elsif name && ATTRIBUTE_WRITERS.include?(Literal.symbol(name))
            found.concat(attribute_names(name.to_sym, args.drop(1), line))
          elsif name ? FORWARDERS.include?(name) : ((args.size >= 3 || splat) && !mails.include?(node.location.start_offset))
            found << [nil, line]
          end
        when :method, :public_method, :instance_method, :public_instance_method, :singleton_method
          found << [nil, line] if first && (name.nil? || name == "instance_variable_set" || FORWARDERS.include?(name) || ATTRIBUTE_WRITERS.include?(Literal.symbol(name)))
        when :instance_eval, :instance_exec, :class_eval, :class_exec, :module_eval, :module_exec, :eval
          block = node.block
          if block && !block.is_a?(Prism::BlockNode)
            found << [nil, line]
          end
          if first && !%i[instance_exec class_exec module_exec].include?(node.name)
            code = first.is_a?(Prism::StringNode) ? Trees.parse(first.unescaped) : nil
            if code&.success?
              found.concat((ivar_writes(code.value) + variable_sets_in(code.value)).map { [_1[0], line] })
            else
              found << [nil, line]
            end
          end
        end
      end
      found
    end

    # Each instance variable a tree writes, with its line. Without bodies,
    # the class and module statements in it are left out: each opens a self
    # of its own, whatever runs the block around it, and the checker reads
    # its writes on that class. An attribute writer made there still counts,
    # since `attribute_writers` reads no class statement in a block.
    # @rbs tree: Prism::Node
    # @rbs bodies: bool
    #: (Prism::Node, ?bodies: bool) -> Array[[String?, Integer]]
    def self.ivar_writes(tree, bodies: true)
      found = [] #: Array[[String?, Integer]]
      nodes = [tree] #: Array[Prism::Node]
      inside = Set.new #: Set[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        inside.merge(node.compact_child_nodes) if !bodies && (inside.include?(node) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode))
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
          found << [node.name.to_s, node.location.start_line] unless inside.include?(node)
        when Prism::CallNode
          # An attribute writer made here is made on another self.
          if ATTRIBUTE_WRITERS.include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
            found.concat(attribute_names(node.name, node.arguments&.arguments || [], node.location.start_line))
          end
        end
      end
      found
    end

    ATTRIBUTE_WRITERS = WRITER_MACROS.map(&:to_sym).freeze #: Array[Symbol]

    # The variables of the writers an attribute macro makes: each literal
    # name's, or any variable (nil) for a name the text does not give.
    # @rbs macro: Symbol
    # @rbs args: Array[Prism::Node]
    # @rbs line: Integer
    #: (Symbol, Array[Prism::Node], Integer) -> Array[[String?, Integer]]
    def self.attribute_names(macro, args, line)
      if macro == :class_attribute && (options = args.last).is_a?(Prism::KeywordHashNode)
        return [] if no_instance_writer?(options)

        args = args[0...-1].to_a
      end
      mark = macro.start_with?("attr_internal") ? "@_" : "@"
      args.map do |arg|
        name = arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode) ? arg.unescaped : nil
        [name && "#{mark}#{name}", line]
      end
    end

    MIXERS = %i[include extend prepend].freeze #: Array[Symbol]
    TRANSPLANTS = %i[instance_method public_instance_method].freeze #: Array[Symbol]
    HOOKED = %i[append_features prepend_features extend_object].freeze #: Array[Symbol]
    # What makes a module of the methods of another one, which a class may then
    # mix in by the name of the copy.
    COPIES = %i[clone dup].freeze #: Array[Symbol]
    # Every name that a send may take to put a module's methods on an object.
    MIXING = (MIXERS + TRANSPLANTS + HOOKED + %i[unbind import_methods send public_send __send__ instance_eval class_eval module_eval eval instance_exec class_exec
                                                 module_exec method public_method singleton_method]).freeze #: Array[Symbol]

    # The modules whose methods may run on an object of a class no static
    # mixin names, each as written, or nil when the text does not give the
    # module, with its line: an include, extend, or prepend on another
    # receiver, in a def or a block, by send, or in a string an eval runs
    # (a statement of a class or module body is the static one Outline
    # reads), and a method taken out of a module (instance_method, then
    # bind, bind_call, or define_method with it; unbind of any method), and a
    # module that the text copies.
    # known holds the offsets of the mixers the caller has from the booted
    # app (boot_mixers), which are left out.
    # @rbs text: String
    # @rbs known: Set[Integer]
    #: (String, ?known: Set[Integer]) -> Array[[String?, Integer]]
    def self.dynamic_mixins(text, known: Set.new)
      result = Trees.of(text)
      return [] unless result.success?

      dynamic_mixins_in(result.value, false, known)
    end

    # The offsets of the calls of include, extend, and prepend whose hosts
    # the booted app can say once it ran them: one with no receiver, or on a
    # constant that `held` says names a class or a module, by its last name.
    # Left out is one that mixes in on an object, or in a class that a block
    # makes, which may have no name. The parameter of a block that runs over a
    # list of such constants, written out (`[One, Two].each do |host|`), stands
    # for each of them.
    # @rbs text: String
    # @rbs held: Set[String]
    #: (String, Set[String]) -> Set[Integer]
    def self.boot_mixers(text, held)
      found = Set.new #: Set[Integer]
      result = Trees.of(text)
      return found unless result.success?

      stands = ->(node) { (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && held.include?(node.name.to_s) } #: ^(Prism::Node?) -> bool
      nodes = [result.value] #: Array[Prism::Node]
      each = Set.new.compare_by_identity #: Set[Prism::Node]
      while (node = nodes.pop)
        next if node.is_a?(Prism::SingletonClassNode) && !node.expression.is_a?(Prism::SelfNode)

        if node.is_a?(Prism::CallNode)
          each.merge(listed(node, stands))
          receiver = node.receiver
          named = stands.call(receiver) || each.include?(receiver)
          found << node.location.start_offset if MIXERS.include?(node.name) && (receiver.nil? || receiver.is_a?(Prism::SelfNode) || named)
          nodes.concat([node.receiver, node.arguments].compact)
          # A body that makes a class, or runs on another object.
          nodes << node.block if node.block && node.name != :new && !(OTHER_SELF.include?(node.name) && !named)
        else
          nodes.concat(node.compact_child_nodes)
        end
      end
      found
    end

    # The reads of the parameter of a block that a call runs over a list of
    # what `stands` takes, written out, where nothing in the block writes the
    # name again.
    # @rbs call: Prism::CallNode
    # @rbs stands: ^(Prism::Node?) -> bool
    #: (Prism::CallNode, ^(Prism::Node?) -> bool) -> Array[Prism::Node]
    def self.listed(call, stands)
      list = call.receiver
      block = call.block
      return [] unless call.name == :each && call.arguments.nil? && list.is_a?(Prism::ArrayNode) && list.elements.any? && list.elements.all?(&stands) && block.is_a?(Prism::BlockNode)

      taken = block.parameters
      taken = taken.parameters if taken.is_a?(Prism::BlockParametersNode)
      return [] unless taken.is_a?(Prism::ParametersNode) && taken.compact_child_nodes.one? && (one = taken.requireds.first).is_a?(Prism::RequiredParameterNode)

      reads = [] #: Array[Prism::Node]
      nodes = block.compact_child_nodes - [block.parameters]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableReadNode then reads << node if node.name == one.name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
          return [] if node.name == one.name
        when Prism::CallNode
          return [] if %i[binding eval].include?(node.name)
        end
      end
      reads
    end

    # The last names of the constants that a text gives a value other than
    # a new module, as `Rows = Listing`, which may be a module under a
    # second name. nil stands for a const_set whose name the text does not
    # give.
    # @rbs text: String
    #: (String) -> Set[String?]
    def self.second_names(text)
      found = Set.new #: Set[String?]
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = nodes.pop)
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode
          found << node.name.to_s unless new_module?(node.value)
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
          found << node.target.name.to_s unless new_module?(node.value)
        when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          found << node.name.to_s
        when Prism::SymbolNode
          found << nil if node.unescaped == "const_set"
        when Prism::CallNode
          found << literal_name(node.arguments&.arguments&.first) if node.name == :const_set
        end
      end
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.new_module?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :new

      receiver = node.receiver
      (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && receiver.name == :Module
    end

    # The mixins of a text that name a module by one of `names`
    # (second_names), each as dynamic_mixins gives a module the text does
    # not show. Where names holds nil, a name that no text gives a module
    # statement (`stated`, by last names) counts too.
    # @rbs text: String
    # @rbs names: Set[String?]
    # @rbs stated: Set[String]
    # @rbs known: Set[Integer]
    #: (String, Set[String?], Set[String], ?known: Set[Integer]) -> Array[[String?, Integer]]
    def self.renamed_mixins(text, names, stated, known: Set.new)
      return [] if names.empty?

      found = [] #: Array[[String?, Integer]]
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = nodes.pop)
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && !known.include?(node.location.start_offset)
        next unless (MIXERS + TRANSPLANTS + HOOKED + %i[import_methods send public_send __send__]).include?(node.name)

        [node.receiver, *node.arguments&.arguments].each do |part|
          next unless part.is_a?(Prism::ConstantReadNode) || part.is_a?(Prism::ConstantPathNode)

          last = part.name.to_s
          found << [nil, node.location.start_line] if names.include?(last) || (names.include?(nil) && !stated.include?(last))
        end
      end
      found.uniq
    end

    # @rbs tree: Prism::Node
    # @rbs nested: bool
    # @rbs known: Set[Integer]
    #: (Prism::Node, bool, ?Set[Integer]) -> Array[[String?, Integer]]
    def self.dynamic_mixins_in(tree, nested, known = Set.new)
      found = [] #: Array[[String?, Integer]]
      modules = ->(args, line) { args.each { found << [_1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) ? written(_1) : nil, line] } } #: ^(Array[Prism::Node], Integer) -> void
      bodies = Set.new #: Set[Prism::Node]
      queue = [[tree, false]] #: Array[[Prism::Node, bool]]
      while (pair = queue.shift)
        node, statement = pair
        inside = nested || !statement
        if node.is_a?(Prism::CallNode)
          args = node.arguments&.arguments || []
          line = node.location.start_line
          first = args.first
          # The tags of `config.include Pages, type: :feature`, and the text
          # that `path.prepend("/")` puts in front, are no modules.
          given = args.reject { |each| ClosedWorld::NOT_MODULES.any? { each.is_a?(_1) } }
          name = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? Literal.symbol(first.unescaped) : nil
          receiver = node.receiver
          on_self = receiver.nil? || receiver.is_a?(Prism::SelfNode)
          if MIXERS.include?(node.name) && known.include?(node.location.start_offset)
            # The booted app says what it mixed in.
          elsif MIXERS.include?(node.name) && (inside || !on_self || node.name == :prepend)
            # A prepend is read as no static mixin.
            modules.(given, line)
          elsif MIXERS.include?(node.name) && given.any? { !_1.is_a?(Prism::ConstantReadNode) && !_1.is_a?(Prism::ConstantPathNode) }
            # A statement that mixes in what the text does not name, as
            # `include(*list)` or `include const_get(:N)`, may be any module.
            found << [nil, line]
          elsif TRANSPLANTS.include?(node.name)
            found << [receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode) ? written(receiver) : nil, line]
          elsif HOOKED.include?(node.name)
            # The hooks that include, prepend, and extend call mix in their
            # receiver; import_methods copies its arguments into a refinement.
            found << [receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode) ? written(receiver) : nil, line]
          elsif COPIES.include?(node.name) || (%i[send public_send __send__].include?(node.name) && COPIES.include?(name))
            found << [written(receiver), line] if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
          elsif node.name == :import_methods
            modules.(args, line)
          elsif node.name == :unbind
            found << [nil, line]
          elsif %i[send public_send __send__].include?(node.name)
            if HOOKED.include?(name)
              found << [receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode) ? written(receiver) : nil, line]
            elsif first && known.include?(first.location.start_offset)
              # Every caller writes the name, and none mixes in.
            elsif name.nil? || MIXERS.include?(name) || name == :import_methods
              modules.(args.drop(1), line)
            elsif TRANSPLANTS.include?(name) || name == :unbind
              found << [nil, line]
            end
          elsif %i[instance_eval class_eval module_eval eval].include?(node.name) && first
            code = first.is_a?(Prism::StringNode) ? Trees.parse(first.unescaped) : nil
            code&.success? ? found.concat(dynamic_mixins_in(code.value, true).map { [_1[0], line] }) : found << [nil, line]
          end
        end
        # Only a statement of a class or module body is static.
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          body = node.body
          bodies << body if body
        end
        node.compact_child_nodes.each { queue << [_1, bodies.include?(node)] }
      end
      found
    end

    # The lines where the text writes an instance variable with a value
    # that reads the same variable, such as `@rows = @rows.where(...)` or
    # `@count += 1`, each with the variable's name. The checker types
    # such a value from the variable's own declaration, so a round that
    # has not declared the variable yet sees it untyped. A read inside a
    # def, a class, or a module in the value runs on another self, so it
    # does not count.
    # @rbs text: String
    #: (String) -> Array[[Integer, String]]
    def self.self_writes(text)
      pairs = variable_reads(text).filter_map { |line, written, read| [line, written] if written == read } #: Array[[Integer, String]]
      pairs.uniq.sort
    end

    # Each write of an instance variable with the variables its value
    # reads on the same self, by line: the line, the variable written, and
    # one variable read. `@count += 1` reads the variable it writes. The
    # rounds of types from bodies read a cycle of variables from these.
    # @rbs text: String
    #: (String) -> Array[[Integer, String, String]]
    def self.variable_reads(text)
      return [] unless text.include?("@")

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[[Integer, String, String]]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        case node
        when Prism::InstanceVariableOperatorWriteNode
          line = node.location.start_line
          found << [line, node.name.to_s, node.name.to_s]
          read_variables(node.value).each { found << [line, node.name.to_s, _1] }
        when Prism::InstanceVariableWriteNode
          line = node.location.start_line
          read_variables(node.value).each { found << [line, node.name.to_s, _1] }
        end
        queue.concat(node.compact_child_nodes)
      end
      found.uniq.sort
    end

    # The instance variables a value reads on the same self.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.read_variables(value)
      names = [] #: Array[String]
      queue = [value] #: Array[Prism::Node]
      while (node = queue.pop)
        case node
        when Prism::InstanceVariableReadNode then names << node.name.to_s
        when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then next
        end
        queue.concat(node.compact_child_nodes)
      end
      names.uniq
    end

    # The self that a node's children run on, as writes_on reads it, and
    # the names of the classes and modules around them.
    # @rbs node: Prism::Node
    # @rbs owner: String?
    # @rbs around: Array[String]
    #: (Prism::Node, String?, Array[String]) -> [String?, Array[String]]
    def self.within(node, owner, around)
      case node
      when Prism::ClassNode
        name = [*around, node.constant_path.slice.delete_prefix("::")].join("::")
        [name, [*around, node.constant_path.slice.delete_prefix("::")]]
      when Prism::ModuleNode
        [nil, [*around, node.constant_path.slice.delete_prefix("::")]]
      when Prism::SingletonClassNode
        [nil, around]
      when Prism::CallNode
        # A block of Class.new or Struct.new runs on the class it makes.
        made = node.name == :new && %w[Class Module Struct Data].include?(node.receiver&.slice.to_s.delete_prefix("::"))
        node.name.end_with?("_eval", "_exec") || made ? [nil, around] : [owner, around]
      else
        [owner, around]
      end
    end

    # The last names of the classes that the text makes not plain: one
    # whose class statement names a superclass other than Object, one
    # whose body or defs call include, extend, or prepend, one that a class
    # statement or `Class.new` names as its superclass, and one that the
    # text calls include, extend, prepend, or an `_eval` or `_exec`
    # method on, or `send` and its kin, since those can mix a module in.
    # A last name stands for every class of that name, which may make a
    # plain class look mixed, never the other way. With bases: false, a
    # class that is only the superclass of another one is left out, and with
    # below: false, one that only names a superclass is.
    # @rbs text: String
    # @rbs bases: bool
    # @rbs below: bool
    #: (String, ?bases: bool, ?below: bool) -> Array[String]
    def self.mixed(text, bases: true, below: true)
      result = Trees.of(text)
      return [] unless result.success?

      last = ->(node) { node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? node.slice.split("::").last : nil }
      found = [] #: Array[String]
      queue = [[result.value, nil]] #: Array[[Prism::Node, String?]]
      while (pair = queue.pop)
        node, body_of = pair
        inner = body_of
        case node
        when Prism::ClassNode
          name = node.constant_path.slice.split("::").last.to_s
          if (parent = node.superclass) && !%w[Object ::Object BasicObject ::BasicObject].include?(parent.slice)
            found << name if below
            bases && (named = last.(parent)) && found << named
          end
          inner = name
        when Prism::ModuleNode
          inner = nil
        when Prism::CallNode
          mixing = %i[include extend prepend].include?(node.name)
          found << body_of if mixing && body_of && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          if (mixing || node.name.end_with?("_eval", "_exec") || %i[send public_send __send__].include?(node.name)) && (named = last.(node.receiver))
            found << named
          end
          if bases && node.name == :new && last.(node.receiver) == "Class" && (named = last.(node.arguments&.arguments&.first))
            found << named
          end
        end
        node.compact_child_nodes.each { queue << [_1, inner] }
      end
      found.uniq.sort
    end

    # Any class: what Outline.prepended gives where the text may prepend a
    # module to a class it does not name.
    ANY_CLASS = "*"

    # The last names of the classes and modules the text may prepend a
    # module to: one whose class body calls prepend with no receiver, on
    # self, or on its singleton class, including in `class << self`, a
    # module whose own body does, and one the text calls prepend, an
    # `_eval` or `_exec` method, or `send` and its kin on. A prepend with
    # another receiver, as `base.prepend(M)` in an `included` hook, or
    # with none in a def or a block of a module, as a concern's
    # `included do prepend M end`, reaches whichever class runs it, so
    # the text gives ANY_CLASS, and so does a send of `prepend` to
    # another receiver. An alias in such a class copies the method that
    # Ruby finds first, which may be the prepended module's, so its own
    # def does not settle what it returns. A last name stands for every
    # class of that name.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.prepended(text)
      return [] unless text.include?("prepend") || text.match?(/_eval|_exec|send/)

      result = Trees.of(text)
      return [] unless result.success?

      last = ->(node) { node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? node.slice.split("::").last : nil }
      sends = %i[send public_send __send__]
      found = [] #: Array[String]
      # Each node with the class or module body it is in, whether that is
      # a module, and whether a def or a block lies between them.
      queue = [[result.value, nil, false, false]] #: Array[[Prism::Node, String?, bool, bool]]
      while (entry = queue.pop)
        node, body_of, in_module, nested = entry
        inner_body = body_of #: String?
        inner_module = in_module #: bool
        inner_nested = nested #: bool
        case node
        when Prism::ClassNode, Prism::ModuleNode
          inner_body = node.constant_path.slice.split("::").last.to_s
          inner_module = node.is_a?(Prism::ModuleNode)
          inner_nested = false
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then inner_nested = true
        when Prism::CallNode
          receiver = node.receiver
          own = receiver.nil? || receiver.is_a?(Prism::SelfNode) ||
                (receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class && (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode)))
          named = last.(receiver)
          sent = sends.include?(node.name) && (first = node.arguments&.arguments&.first) &&
                 (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped == "prepend"
          if node.name == :prepend || sent
            found << (if named then named
                      elsif own && body_of && !(in_module && nested) then body_of
                      else ANY_CLASS
                      end)
          elsif named && (node.name.end_with?("_eval", "_exec") || sends.include?(node.name))
            found << named
          end
        end
        node.compact_child_nodes.each { queue << [_1, inner_body, inner_module, inner_nested] }
      end
      found.uniq.sort
    end

    # The modules a statement at the top of the text mixes into a class or
    # module named as a constant, as `Shop::Order.include Shop::Export`
    # does: each as the name the receiver is written with, `include` or
    # `extend`, and the module. A gem can mix a module in this way from
    # the file that defines the module, so the class's own file never
    # says it. Only the top of the text counts, where a written name is
    # looked up from the top and settles which class it is; a statement
    # in a body or a block may not run, or may name another class. A
    # `prepend` counts where the caller asks for it.
    # @rbs text: String
    # @rbs ways: Array[String]
    #: (String, ?Array[String]) -> Array[[String, String, Reference]]
    def self.mixed_at_top(text, ways = %w[include extend])
      return [] unless ways.any? { text.include?(_1) }

      result = Trees.of(text)
      return [] unless result.success?

      result.value.statements.body.flat_map do |node| #$ [String, String, Reference]
        next [] unless node.is_a?(Prism::CallNode) && (target = node.receiver && written(node.receiver))

        how, arguments = if ways.include?(node.name.to_s)
                           [node.name.to_s, node.arguments&.arguments || []]
                         elsif %i[send __send__].include?(node.name) && (first = node.arguments&.arguments&.first).is_a?(Prism::SymbolNode) &&
                               ways.include?(first.unescaped)
                           [first.unescaped, node.arguments&.arguments&.drop(1) || []]
                         end
        next [] unless how && arguments

        # Ruby mixes the last argument in first, so `include A, B` puts A
        # before B among the ancestors, as Reader#mix keeps them.
        arguments.reverse.filter_map do |argument|
          path = written(argument) or next
          found = [target.delete_prefix("::"), how.to_s, Reference.new(path: path, nesting: [])] #: [String, String, Reference]
          found
        end
      end
    end

    # Walks a whole tree for the constants it names, keeping the nesting.
    class Referrer < Prism::Visitor
      # @rbs @nesting: Array[String]

      attr_reader :found #: Array[Reference]

      def initialize #: void
        super
        @found = []
        @nesting = [] #: Array[String]
      end

      # @rbs node: Prism::ClassNode
      #: (Prism::ClassNode) -> void
      def visit_class_node(node)
        node.superclass&.accept(self)
        within(node.constant_path) { node.body&.accept(self) }
      end

      # @rbs node: Prism::ModuleNode
      #: (Prism::ModuleNode) -> void
      def visit_module_node(node)
        within(node.constant_path) { node.body&.accept(self) }
      end

      # @rbs node: Prism::ConstantReadNode
      #: (Prism::ConstantReadNode) -> void
      def visit_constant_read_node(node)
        @found << Reference.new(path: node.name.to_s, nesting: @nesting.dup)
      end

      # A call such as `ActiveRecord::Migration[8.0]` names the class it
      # gives, which the booted app answers, as a superclass needs.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> void
      def visit_call_node(node)
        path = Outline.indexed(node)
        @found << Reference.new(path: path, nesting: @nesting.dup) if path
        super
      end

      # A path whose parent is not a constant, such as foo::Bar, names
      # nothing settled; its parent is still walked.
      # @rbs node: Prism::ConstantPathNode
      #: (Prism::ConstantPathNode) -> void
      def visit_constant_path_node(node)
        path = Outline.written(node)
        return super unless path

        @found << Reference.new(path: path, nesting: @nesting.dup)
      end

      private

      # @rbs path: Prism::Node
      # @rbs &block: () -> void
      #: (Prism::Node) { () -> void } -> void
      def within(path, &block)
        name = Outline.written(path)
        return yield unless name

        outer = @nesting.first
        @nesting.unshift(name.start_with?("::") || outer.nil? ? name.delete_prefix("::") : "#{outer}::#{name}")
        begin
          yield
        ensure
          @nesting.shift
        end
      end
    end

    # A constant path as written, nil for anything but constants.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.written(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode
        # Prism can recover an unfinished path with a missing name.
        name = node.name or return nil
        parent = node.parent
        return "::#{name}" if parent.nil?

        written(parent)&.then { "#{_1}::#{name}" }
      end
    end

    # A superclass written as a constant called with `[]` on one number,
    # such as `ActiveRecord::Migration[8.0]`, as `Path[number]`; nil for
    # anything else. Only the booted app can say which class the call
    # gives, so Reflect makes the call (Reflect#resolve); a number is all
    # it takes, since any other argument may run code of its own.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.indexed(node)
      return nil unless node.is_a?(Prism::CallNode) && node.name == :[] && node.block.nil?

      arguments = node.arguments&.arguments || []
      number = arguments.first
      return nil unless arguments.size == 1 && (number.is_a?(Prism::FloatNode) || number.is_a?(Prism::IntegerNode))

      written(node.receiver)&.then { "#{_1}[#{number.slice}]" }
    end

    # "Struct" or "Data" as written when the node calls Struct.new or
    # Data.define, which makes a class whatever members it names; nil for
    # anything else.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.record_maker(node)
      return nil unless node.is_a?(Prism::CallNode)

      written = written(node.receiver) or return nil
      kind = { ["Struct", :new] => "Struct", ["Data", :define] => "Data" }[[written.delete_prefix("::"), node.name]]
      kind && written
    end

    # Ruby's own calls that take a def and leave its method as it is.
    PLAIN_TAKERS = %i[private public protected module_function private_class_method public_class_method].freeze #: Array[Symbol]

    # The defs of a text that are an argument of a call with no receiver, as in
    # `memoize def total = 1`, each by its first line with the call's name. The
    # call may put another method in the def's place.
    # @rbs text: String
    #: (String) -> Hash[Integer, String]
    def self.wrapped(text)
      found = {} #: Hash[Integer, String]
      waiting = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        taken_defs(node).each { found[_1.location.start_line] = node.name.to_s } if node.is_a?(Prism::CallNode)
      end
      found
    end

    # The defs that the call gets as arguments, also through a call that only
    # sets their visibility, as in `memoize private def total = 1`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::DefNode]
    def self.taken_defs(call)
      return [] if !call.receiver.nil? || PLAIN_TAKERS.include?(call.name)

      waiting = (call.arguments&.arguments || []).dup #: Array[Prism::Node]
      found = [] #: Array[Prism::DefNode]
      while (node = waiting.shift)
        case node
        when Prism::DefNode then found << node
        when Prism::CallNode then waiting.concat(node.arguments&.arguments || []) if node.receiver.nil?
        end
      end
      found
    end

    # The places of a text whose methods the text does not settle, each as
    # its line, the class or module it is written in (nil at the top), what
    # it is, and why the outline leaves it out: a define_method, a def in a
    # block that the outline does not read, a method_missing, which answers
    # names no def spells, and a Struct or Data class whose members are not
    # literal. A text that does not parse settles nothing, and says so once.
    # hooks and the blocks of Struct.new and Data.define are read as Outline.of
    # reads them.
    # @rbs text: String
    # @rbs hooks: Array[String]
    #: (String, ?hooks: Array[String]) -> Array[[Integer, String?, String, String]]
    def self.unsettled(text, hooks: [])
      result = Trees.of(text)
      return [[1, nil, "file", "it does not parse, so sigfactory reads no class or module of it"]] unless result.success?

      found = [] #: Array[[Integer, String?, String, String]]
      # Each node with the class or module around it and how the outline
      # reads where it stands: :read, in a body it reads; :block, in a
      # block it does not read; :hook, in a hook's block, whose classes
      # and modules it reads and whose defs it does not.
      queue = [[result.value, nil, :read]] #: Array[[Prism::Node, String?, Symbol]]
      while (entry = queue.shift)
        node, owner, state = entry
        line = node.location.start_line
        case node
        when Prism::ClassNode, Prism::ModuleNode
          name = written(node.constant_path)
          owner = name && (name.start_with?("::") || owner.nil? ? name.delete_prefix("::") : "#{owner}::#{name}")
          state = :read if state == :hook
        when Prism::DefNode
          if node.name == :method_missing
            found << [line, owner, "method_missing", "it answers names that no def spells, so sigfactory declares none of them"]
          elsif state != :read
            found << [line, owner, "method #{node.name}", "it is defined in a block, which runs when the block does, so sigfactory leaves it out"]
          end
        when Prism::CallNode
          if %i[define_method define_singleton_method].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
            named = node.arguments&.arguments&.first
            label = named.is_a?(Prism::SymbolNode) ? " #{named.unescaped}" : ""
            found << [line, owner, "method#{label} (#{node.name})", "#{node.name} makes it when the code runs, so sigfactory leaves it out"]
          end
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
          maker = record_maker(node.value)
          if maker && Reader.new(hooks).send(:record_of, node.value).nil?
            found << [line, owner, "#{maker.delete_prefix("::")} class #{node.name}", "its members are not written as literal symbols, so sigfactory writes the constant untyped"]
          end
        end
        node.compact_child_nodes.each do |child|
          inner = state
          if child.is_a?(Prism::BlockNode) && !record_maker(node)
            # A hook with no receiver at the top yields where it is written,
            # so the outline reads its block as the top, defs and all.
            inner = state == :read && hook?(node, hooks) ? (owner.nil? && node.is_a?(Prism::CallNode) && node.receiver.nil? ? :read : :hook) : :block
          end
          queue << [child, owner, inner]
        end
      end
      found.sort_by { [_1[0], _1[2]] }
    end

    # Whether the call is a hook the caller names, as "Receiver.method",
    # whose block the outline reads for its classes and modules.
    # @rbs node: Prism::Node
    # @rbs hooks: Array[String]
    #: (Prism::Node, Array[String]) -> bool
    def self.hook?(node, hooks)
      return false unless node.is_a?(Prism::CallNode)
      return node.block.is_a?(Prism::BlockNode) && hooks.include?(node.name.to_s) if node.receiver.nil?

      current = node #: Prism::CallNode
      chain = [] #: Array[String]
      loop do
        inner = current.receiver
        break unless inner.is_a?(Prism::CallNode) && inner.arguments.nil? && inner.block.nil?

        chain.unshift(inner.name.to_s)
        current = inner
      end
      root = written(current.receiver)&.delete_prefix("::") or return false
      hooks.include?([root, *chain, node.name.to_s].join("."))
    end

    # The classes and modules the text defines, by name. A text that does
    # not parse defines nothing here: what it would define is not settled.
    # hooks names the calls, as "Receiver.method", whose block the caller
    # knows runs: the classes, modules, and constants in such a block are
    # read as if written around it, because a block defines a constant
    # where it is written, whatever self it runs with.
    # Given the file's path, the example groups of an RSpec file are
    # classes too (Specs), each with the defs and the memoized helpers of
    # its block as its own methods.
    # With concerns, a concern's `class_methods` block is the module
    # ClassMethods that Active Support makes of it, and its `included` block
    # an outline of its own for Concerns to apply.
    # @rbs text: String
    # @rbs hooks: Array[String]
    # @rbs path: String?
    # @rbs matchers: bool
    # @rbs concerns: bool
    #: (String, ?hooks: Array[String], ?path: String?, ?matchers: bool, ?concerns: bool) -> Array[Namespace]
    def self.of(text, hooks: [], path: nil, matchers: false, concerns: false)
      result = Trees.of(text)
      return [] unless result.success?

      spaces = Reader.new(hooks, path, concerns: concerns).read(result.value, matchers: matchers)
      return spaces unless spaces.any? { |space| space.defined_methods.any?(&:attribute_writer) }

      # A define_method, or a def in a block the outline does not read, can
      # put another method in the writer's place when the code runs, and
      # only the booted app could say which one stands.
      unsure = unsettled(text, hooks: hooks).filter_map { |_, owner, what, _| owner if owner && what.start_with?("method") }
      spaces.map do |space|
        next space unless unsure.include?(space.name.delete_prefix("::"))

        space.with(defined_methods: space.defined_methods.map { _1.attribute_writer ? _1.with(attribute_writer: false) : _1 })
      end
    end

    # Writers have no Ruby assignment for the checker to report.
    # @rbs text: String
    # @rbs hooks: Array[String]
    #: (String, ?hooks: Array[String]) -> Array[[String, String]]
    def self.attribute_writers(text, hooks: [])
      return [] unless text.match?(/\b(?:attr_writer|attr_accessor|attr_internal\w*|class_attribute)\b/)

      reader = Reader.new(hooks)
      reader.read(Trees.of(text).value)
      reader.attribute_writers
    end

    # Ruby's own attribute readers of instances that a text leaves in
    # place: each owner, method, and the instance variable it returns. A
    # later def or alias of the name in the text takes the reader's place.
    # @rbs text: String
    # @rbs hooks: Array[String]
    #: (String, ?hooks: Array[String]) -> Array[[String, String, String]]
    def self.attribute_readers(text, hooks: [])
      return [] unless text.match?(/\battr(?:_reader|_accessor)?\b/)

      reader = Reader.new(hooks)
      reader.read(Trees.of(text).value)
      reader.attribute_readers
    end

    # Each method an alias or alias_method makes of a def the text writes
    # in the same class or module, where the def still holds its name:
    # the owner, the alias, whether both are singleton methods, and the
    # name of the def it copies. An alias is the def as it was, so where
    # the name was written again after it, the alias is left out.
    # @rbs text: String
    # @rbs hooks: Array[String]
    #: (String, ?hooks: Array[String]) -> Array[[String, String, bool, String]]
    def self.aliases(text, hooks: [])
      return [] unless text.include?("alias")

      reader = Reader.new(hooks)
      reader.read(Trees.of(text).value)
      reader.aliases
    end

    # The memoized helpers whose method returns what their block gives:
    # rspec-core's let, let!, subject, and subject! define a method that
    # stores what the block written with the call gives on its first call
    # and returns it. Each comes with the group's class, the method's name,
    # the line of the call, and why its block is not read as the method's
    # body, nil where it is. A block that leaves early (return, next,
    # break, redo, retry) gives another value, and one that calls super or
    # yields reaches what the text does not settle. Capybara's given is
    # left out: no contract says what it does.
    # @rbs text: String
    # @rbs path: String
    # @rbs hooks: Array[String]
    #: (String, path: String, ?hooks: Array[String]) -> Array[[String, String, Integer, String?]]
    def self.lets(text, path:, hooks: [])
      return [] unless text.include?("let") || text.include?("subject")

      result = Trees.of(text)
      return [] unless result.success?

      reader = Reader.new(hooks, path)
      reader.read(result.value)
      opened = opened_groups(result.value, path)
      dynamic = dynamic_lets(result.value, reader.let_calls)
      reader.lets.map do |owner, name, node|
        [owner.start_with?("::") ? owner : "::#{owner}", name, node.location.start_line, dynamic || opened[owner] || let_refused(node)]
      end
    end

    # The calls that may add or change a method of a group, or of an
    # example, from anywhere in a file: a module mixed in, a shared group's
    # block run, a method made, copied, or removed by name, a block run on
    # a class or object, or a singleton class opened.
    DYNAMIC = %w[
      extend prepend include_context include_examples it_behaves_like it_should_behave_like
      define_method define_singleton_method alias_method remove_method undef_method
      instance_eval instance_exec class_eval class_exec module_eval module_exec singleton_class
    ].freeze #: Array[String]

    # Why no let of a file is read: the file holds something, anywhere,
    # that may add a let or change a method where the text does not settle
    # which group it reaches. A let is read only in a file whose every
    # memoized helper is a statement of a group's body (`read`), and that
    # holds none of the DYNAMIC calls, no `include` of a constant but as
    # a statement of a group's body (with no receiver, inside an example,
    # `include` is RSpec's matcher), no send whose name is not a literal
    # outside DYNAMIC and the memoized helpers, and no method_missing.
    # @rbs tree: Prism::Node
    # @rbs read: Array[Prism::CallNode]
    #: (Prism::Node, Array[Prism::CallNode]) -> String?
    def self.dynamic_lets(tree, read)
      parts = [tree] #: Array[Prism::Node]
      until parts.empty?
        part = parts.pop || raise
        at = part.location.start_line
        case part
        when Prism::DefNode
          return "the file defines #{part.name} at line #{at}" if %i[method_missing respond_to_missing?].include?(part.name)
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode,
             Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
          # rspec-core keeps the memoized values in its own variables.
          return "the file reads or writes #{part.name} at line #{at}, which may hold a memoized value" if part.name.start_with?("@__")
        when Prism::CallNode
          name = part.name.to_s
          found = if DYNAMIC.include?(name)
                    "`#{name}`"
                  elsif name == "include"
                    arguments = part.arguments&.arguments || []
                    "`include`" unless part.receiver.nil? && arguments.none? { _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
                  elsif %w[send public_send __send__ method public_method].include?(name)
                    first = part.arguments&.arguments&.first
                    sent = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
                    "`#{name}`" if sent.nil? || DYNAMIC.include?(sent) || Specs::LETS.include?(sent) || sent == "include"
                  # `subject` with no block and no argument reads the subject.
                  elsif Specs::LETS.include?(name) && (part.block || part.arguments) &&
                        (!part.receiver.nil? || read.none? { _1.equal?(part) })
                    "a `#{name}` that is not a statement of a group's body"
                  end
          return "the file calls #{found} at line #{at}, which may add a let or change a method of a group" if found
          # The memo a let reads, or the example itself handed to other
          # code (a partial double, a stub, a helper that changes it), may
          # answer the name with another value.
          return "the file calls `#{name}` at line #{at}, which reaches the memoized values" if Outline.reaches_memo?(part)
          return "the file calls `#{name}` at line #{at}, which gives the example or its class as a value" if name.match?(EXAMPLE_READER)
          return "the file hands the class of the example to `#{name}` at line #{at}" if Outline.hands_class?(part)
          if (part.arguments&.arguments || []).any? { Outline.holds_self?(_1) } || (part.receiver && name != "class" && Outline.holds_self?(part.receiver) && !part.receiver.is_a?(Prism::SelfNode))
            return "the file hands the example to `#{name}` at line #{at}, which may change what it answers"
          end
        when Prism::SymbolNode, Prism::StringNode
          reader = part.unescaped.b[EXAMPLE_READER]
          return "the file names #{reader} at line #{at}, which gives the example or its class as a value" if reader
        end
        parts.concat(part.compact_child_nodes)
      end
      nil
    end

    # The methods, and the variables, where RSpec's Example keeps the object
    # its block runs on (`example_group_instance`) and the class of it
    # (`example_group`), and where its World keeps every such class.
    EXAMPLE_READER = /\w*example_group\w*/ #: Regexp

    # Whether a call is given the class of self, as
    # `allow_any_instance_of(self.class)` is, which may then define any
    # method of it.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.hands_class?(call)
      parts = (call.arguments&.arguments || []).dup #: Array[Prism::Node]
      until parts.empty?
        part = parts.pop || raise
        return true if part.is_a?(Prism::CallNode) && !part.receiver.nil? && on_self?(part)

        # `self.class.name` reads the class and hands out a name.
        inner = part.is_a?(Prism::CallNode) ? part.receiver : nil
        parts.concat(part.compact_child_nodes.reject { _1.equal?(inner) })
      end
      false
    end

    # The blocks that run on something other than an example: a module, a
    # class, a shared group, a matcher or a factory, or whatever self is
    # around the call.
    BODIES = %w[configure included extended prepended class_methods new define refine shared_examples shared_examples_for shared_context].to_set.freeze #: Set[String]

    # What a file holds that changes the example it runs in, outside the
    # groups it writes: a hook of the configuration, a method of a helper
    # module, and a shared context run in the examples of other files. A
    # module extended there, or a method made there, answers ahead of a
    # let. In a class or module body, and in the blocks of BODIES, self is
    # no example. A group's own body is dynamic_lets' to read, and changes
    # the examples of its own file alone.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> [Integer, String]?
    def self.changes_example(tree)
      pending = [[tree, false]] #: Array[[Prism::Node, bool]]
      until pending.empty?
        node, inside = pending.pop || raise
        at = node.location.start_line
        case node
        when Prism::ClassNode, Prism::ModuleNode then inside = false
        when Prism::LambdaNode then inside = true
        when Prism::DefNode
          return [at, "defines #{node.name} in a block or a def"] if inside

          inside = node.receiver.nil?
        when Prism::AliasMethodNode, Prism::UndefNode
          return [at, "changes a method in a block or a def"] if inside
        when Prism::SymbolNode, Prism::StringNode
          reader = node.unescaped.b[EXAMPLE_READER]
          return [at, "names #{reader}"] if reader
        when Prism::CallNode
          next if Specs.group?(node)

          name = node.name.to_s
          return [at, "calls #{name}"] if name.match?(EXAMPLE_READER) || name == "instance_exec" || hands_class?(node)
          matcher = name == "include"
          return [at, "calls #{name} on the example"] if inside && OPENERS.include?(name) && on_self?(node.receiver) && !matcher && !sent_plainly?(node)

          if (block = node.block).is_a?(Prism::BlockNode)
            pending << [block, inside || !BODIES.include?(name)]
            node.compact_child_nodes.each { pending << [_1, inside] unless _1.equal?(block) }
            next
          end
        end
        node.compact_child_nodes.each { pending << [_1, inside] }
      end
      nil
    end

    # The calls that may give a group, or a group inside it, a method the
    # text does not settle: a shared group's block run in it, a module
    # mixed in, a method made, copied, or removed by name, a block run on
    # the class, or a name sent that may be any of these.
    OPENERS = %w[
      include_context include_examples it_behaves_like it_should_behave_like
      include extend prepend define_method define_singleton_method alias_method remove_method undef_method
      instance_eval instance_exec class_eval class_exec module_eval module_exec singleton_class
      send public_send __send__
    ].freeze #: Array[String]

    # Why the memoized helpers of each group (by its class's name) may not
    # be what their blocks give: the group, or a group inside it, holds
    # something that may define a name again where the text does not
    # settle it. A let's block calls the other methods of the example, and
    # in a group inside it those resolve through that group first, so what
    # opens a group opens every group around it too. The modules a group's
    # metadata mixes in answer behind the group's own lets, so they open
    # only the groups around it.
    # @rbs tree: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> Hash[String, String]
    def self.opened_groups(tree, path)
      opened = {} #: Hash[String, String]
      top = tree.is_a?(Prism::ProgramNode) ? tree.statements.body : [] #: Array[Prism::Node]
      queue = top.map { [_1, []] } #: Array[[Prism::Node, Array[String]]]
      until queue.empty?
        node, chain = queue.shift || raise
        line = Specs.opening(node)
        if line && node.is_a?(Prism::CallNode) && (block = node.block).is_a?(Prism::BlockNode)
          arguments = node.arguments&.arguments || []
          described = arguments.first
          plain = described.nil? || described.is_a?(Prism::StringNode) || described.is_a?(Prism::SymbolNode) ||
                  described.is_a?(Prism::ConstantReadNode) || described.is_a?(Prism::ConstantPathNode)
          unless chain.empty? || (plain && arguments.size <= 1)
            reason = "a group inside it takes metadata at line #{line}, which may mix modules into that group"
            chain.each { opened[_1] ||= reason }
          end
          inner = chain + [Specs.name(path, line)]
          body = block.body
          body.body.each { queue << [_1, inner] } if body.is_a?(Prism::StatementsNode)
        elsif !chain.empty?
          reach, at, what = opener(node)
          next unless reach

          reason = "#{what} at line #{at} may define a name of the example again"
          (reach == :around ? chain[0...-1] || [] : chain).each { opened[_1] ||= reason }
        end
      end
      opened
    end

    # The hooks of a group's class, which run their block on each example
    # with no argument or with `:each` or `:example`.
    GROUP_HOOKS = %w[before after around prepend_before append_before prepend_after append_after background].freeze #: Array[String]

    # The calls of a group's class that make an example of their block.
    EXAMPLE_CALLS = (Specs::INSTANCE_BLOCKS.keys - GROUP_HOOKS - Specs::LETS).freeze #: Array[String]

    # Whether a statement of a group's body is one whose effect on the
    # group's methods the text settles: a class, module, constant, or
    # local, a def, alias, or undef (which the outline reads), an example,
    # a hook that runs on each example, a memoized helper, or `each` over
    # examples alone. Any other statement, such as `include` or `extend`,
    # whose module's hook may call let, is not read.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.read_in_group?(node)
      case node
      when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode,
           Prism::LocalVariableWriteNode, Prism::MultiWriteNode, Prism::DefNode, Prism::AliasMethodNode, Prism::UndefNode
        true
      when Prism::CallNode
        name = node.name.to_s
        if node.receiver.nil? && (Specs::INSTANCE_BLOCKS.key?(name) || GROUP_HOOKS.include?(name))
          return true unless GROUP_HOOKS.include?(name)

          arguments = node.arguments&.arguments || []
          first = arguments.first
          arguments.empty? || (arguments.one? && first.is_a?(Prism::SymbolNode) && %w[each example].include?(first.unescaped))
        elsif Specs::GROUPS.include?(name) && node.receiver.nil? && node.block.nil?
          # A group with no block is a pending one: RSpec makes no class.
          (node.arguments&.arguments || []).all? { _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::SymbolNode) }
        elsif name == "each" && (block = node.block).is_a?(Prism::BlockNode)
          body = block.body
          body.is_a?(Prism::StatementsNode) &&
            body.body.all? { _1.is_a?(Prism::CallNode) && _1.receiver.nil? && EXAMPLE_CALLS.include?(_1.name.to_s) }
        else
          false
        end
      else
        false
      end
    end

    # What a statement of a group's body holds that may define a name the
    # text does not settle: whether it reaches the group itself or only
    # the groups around it, its line, and what it is. Only the statements
    # the text settles are read (read_in_group?), and then what their
    # blocks and bodies hold.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> [Symbol, Integer, String]?
    def self.opener(node)
      unless read_in_group?(node)
        what = node.is_a?(Prism::CallNode) ? "`#{node.name}`" : "a statement"
        return [:self, node.location.start_line, "#{what}, which sigfactory does not read in a group,"]
      end
      parts = case node
              when Prism::DefNode then node.body ? [node.body] : []
              when Prism::AliasMethodNode, Prism::UndefNode then []
              else [node]
              end #: Array[Prism::Node]
      until parts.empty?
        part = parts.pop || raise
        at = part.location.start_line
        case part
        when Prism::DefNode then return [:self, at, "a def inside a block or a def"]
        when Prism::AliasMethodNode, Prism::UndefNode, Prism::SingletonClassNode
          return [:self, at, "an alias, undef, or singleton class inside a block or a def"]
        when Prism::CallNode
          name = part.name.to_s
          return [:self, at, "a group the text does not read"] if Specs::GROUPS.include?(name) && Specs.group?(part)
          # In an example or a hook, `include` with no receiver is RSpec's
          # matcher, not Module#include.
          matcher = name == "include" && (part.receiver.nil? || part.receiver.is_a?(Prism::SelfNode))
          return [:self, at, "`#{name}`"] if OPENERS.include?(name) && on_self?(part.receiver) && !matcher && !sent_plainly?(part)
        end
        parts.concat(part.compact_child_nodes)
      end
      nil
    end

    # Whether a call's receiver is the example or its group: none, self,
    # or the class of self.
    # @rbs receiver: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.on_self?(receiver)
      return true if receiver.nil? || receiver.is_a?(Prism::SelfNode)

      receiver.is_a?(Prism::CallNode) && %i[class singleton_class].include?(receiver.name) &&
        (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode))
    end

    # Whether a send names, as a literal, a method that is no opener.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.sent_plainly?(call)
      return false unless %w[send public_send __send__].include?(call.name.to_s)

      first = call.arguments&.arguments&.first
      name = case first
             when Prism::SymbolNode then first.unescaped
             when Prism::StringNode then first.unescaped
             end
      !name.nil? && !OPENERS.include?(name)
    end

    # Whether a call may reach the memo of an example: rspec-core's own
    # readers of it, or an instance variable read or written by a name
    # that is not a literal, on self, or starting with `@__`, where
    # rspec-core keeps its own.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.reaches_memo?(call)
      name = call.name.to_s
      return true if name.start_with?("__memoized")
      return false unless name.start_with?("instance_variable")

      first = call.arguments&.arguments&.first
      named = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
      receiver = call.receiver
      named.nil? || named.start_with?("@__") || receiver.nil? || holds_self?(receiver)
    end

    # Calls that give their receiver back, or hand it to a block, or a
    # value that answers it (Method#receiver, Binding#receiver).
    SELF_GIVERS = %i[itself then yield_self tap method public_method singleton_method public_send send __send__ binding instance_eval instance_exec].freeze #: Array[Symbol]

    # The first line where a text takes self as a value: self anywhere
    # but as the receiver of a call written on it, or a call on self of
    # SELF_GIVERS, whose result or block parameter is self. Nil where it
    # holds none. ObjectSpace reaches any object, the example among them.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.example_escapes(tree)
      pending = [[tree, nil]] #: Array[[Prism::Node, Prism::Node?]]
      until pending.empty?
        node, parent = pending.pop || raise
        line = node.location.start_line
        case node
        when Prism::SelfNode
          return line unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !SELF_GIVERS.include?(parent.name)
        when Prism::CallNode
          if node.receiver.nil? && SELF_GIVERS.include?(node.name)
            sends = %i[send public_send __send__].include?(node.name)
            first = node.arguments&.arguments&.first
            sent = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
            # A send of a literal name gives what that method gives.
            return line unless sends && sent && !SELF_GIVERS.map(&:to_s).include?(sent)
          end
        when Prism::ConstantReadNode
          return line if node.name == :ObjectSpace
        end
        node.compact_child_nodes.each { pending << [_1, node] }
      end
      nil
    end

    # Whether an expression holds self, other than as the receiver of a
    # call written on it (`self.x`), which reads the example and hands it
    # nowhere.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.holds_self?(node)
      return true if node.is_a?(Prism::SelfNode)

      parts = node.compact_child_nodes
      parts = parts.reject { _1.equal?(node.receiver) && _1.is_a?(Prism::SelfNode) } if node.is_a?(Prism::CallNode)
      parts.any? { holds_self?(_1) }
    end

    # Where a file of the tests may add a let to groups of other files: a
    # memoized helper that is not a statement of a group's body (in a
    # module's included block, a method, or a loop), one called on a
    # receiver, or a send whose name is not a literal or is a memoized
    # helper's. Nil where it holds none.
    # @rbs text: String
    # @rbs path: String
    #: (String, path: String) -> String?
    def self.adds_lets(text, path:)

      result = Trees.of(text)
      return nil unless result.success?

      # Once the example is held in a value, any code may stub it or
      # change its memo through that value, as `me = self; allow(me)` and
      # `allow(itself)` do, so the place is not one the checks below see.
      if (line = Outline.example_escapes(result.value))
        return "#{path} holds the example as a value at line #{line}, which any code may then change"
      end
      if (change = Outline.changes_example(result.value))
        return "#{path} #{change.last} at line #{change.first}, which may change what an example answers"
      end
      reader = Reader.new([], path)
      reader.read(result.value)
      read = reader.let_calls
      parts = [result.value] #: Array[Prism::Node]
      until parts.empty?
        part = parts.pop || raise
        if part.is_a?(Prism::CallNode)
          name = part.name.to_s
          if Specs::LETS.include?(name) && (part.block || part.arguments) && (!part.receiver.nil? || read.none? { _1.equal?(part) })
            return "#{path} calls #{name} at line #{part.location.start_line} outside a group's body"
          end
          if %w[send public_send __send__ method public_method].include?(name)
            first = part.arguments&.arguments&.first
            sent = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
            return "#{path} sends a name that may be let at line #{part.location.start_line}" if sent.nil? || Specs::LETS.include?(sent)
          end
          # A hook of the configuration runs in every example, so what
          # reaches the memo or hands out the example there reaches every
          # let.
          if Outline.reaches_memo?(part)
            return "#{path} calls #{name} at line #{part.location.start_line}, which reaches the memoized values"
          end
          if (part.arguments&.arguments || []).any? { Outline.holds_self?(_1) }
            return "#{path} hands self to #{name} at line #{part.location.start_line}, which may change what an example answers"
          end
        end
        if (part.is_a?(Prism::InstanceVariableReadNode) || part.is_a?(Prism::InstanceVariableWriteNode) ||
            part.is_a?(Prism::InstanceVariableOperatorWriteNode) || part.is_a?(Prism::InstanceVariableOrWriteNode) ||
            part.is_a?(Prism::InstanceVariableAndWriteNode) || part.is_a?(Prism::InstanceVariableTargetNode)) && part.name.start_with?("@__")
          return "#{path} reads or writes #{part.name} at line #{part.location.start_line}, which may hold a memoized value"
        end
        parts.concat(part.compact_child_nodes)
      end
      nil
    end

    # Whether a text may prepend a module to every group, as
    # `config.prepend` in `RSpec.configure` does, ahead of each group's
    # own lets.
    # @rbs text: String
    #: (String) -> bool
    def self.prepends_to_groups?(text)
      return false unless text.include?("prepend")

      result = Trees.of(text)
      parts = [result.value] #: Array[Prism::Node]
      until parts.empty?
        part = parts.pop || raise
        if part.is_a?(Prism::CallNode) && part.name == :prepend
          receiver = part.receiver
          return true if receiver.is_a?(Prism::LocalVariableReadNode) || (receiver.is_a?(Prism::CallNode) && receiver.name == :configuration)
        end
        parts.concat(part.compact_child_nodes)
      end
      false
    end

    # The memoized helpers of rspec-core whose block becomes the method.
    MEMOIZED = %w[let let! subject subject!].freeze #: Array[String]

    # Why a memoized helper's block is not read as its method's body.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def self.let_refused(node)
      return "#{node.name} is no memoized helper of rspec-core" unless MEMOIZED.include?(node.name.to_s)

      block = node.block
      return "the block is passed, not written with the call" unless block.is_a?(Prism::BlockNode)

      body = block.body or return nil
      # Each part with how many blocks inside the let's block it is: a
      # local deeper than that is the group body's, which the block reads
      # when an example runs, after the body may have written it again,
      # while the checker gives it the type it has where the block is
      # written.
      stack = [[body, 0]] #: Array[[Prism::Node, Integer]]
      while (pair = stack.pop)
        part, depth = pair
        at = part.location.start_line
        case part
        when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode
          return "the block leaves early at line #{at}"
        when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode
          return "the block calls super or yields at line #{at}"
        when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode,
             Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode
          return "the block reads or writes `#{part.name}` of the group's body at line #{at}" if part.depth > depth
        end
        inner = part.is_a?(Prism::BlockNode) || part.is_a?(Prism::LambdaNode) ? depth + 1 : depth
        part.compact_child_nodes.each { stack << [_1, inner] }
      end
      names = Reassigned.unfollowed_in(body)
      "the block writes #{names.map { "`#{_1}`" }.join(", ")} again where the checker does not follow" unless names.empty?
    end

    # Each instance method that Active Support's delegate makes and no
    # later def replaces: the owner, the method, the name it calls, the
    # target as written (`to:`), and whether it returns nil for a nil
    # target (`allow_nil: true`), nil where the text does not settle that.
    # @rbs text: String
    # @rbs hooks: Array[String]
    #: (String, ?hooks: Array[String]) -> Array[[String, String, String, String, bool?]]
    def self.delegations(text, hooks: [])
      return [] unless text.include?("delegate")

      reader = Reader.new(hooks)
      reader.read(Trees.of(text).value)
      reader.delegations
    end

    # Each delegate line in the included block of a module that extends
    # ActiveSupport::Concern, as delegations gives it, with the module's
    # name as written in its nesting in place of the owner. Active Support
    # runs that block on each class that includes the module, so the
    # method is the includer's own; which classes those are, only the
    # booted app says. A block that is not the module's included block at
    # its top, or a module that is not plainly a concern, gives nothing.
    # @rbs text: String
    #: (String) -> Array[[String, String, String, String, bool?]]
    def self.included_delegations(text)
      return [] unless text.include?("included") && text.include?("delegate")

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[[String, String, String, String, bool?]]
      queue = [[result.value, []]] #: Array[[Prism::Node, Array[String]]]
      while (node, nesting = queue.shift)
        if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
          inner = [*nesting, node.constant_path.slice]
          statements = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [] #: Array[Prism::Node]
          concern = statements.any? do
            _1.is_a?(Prism::CallNode) && _1.receiver.nil? && _1.name == :extend &&
              _1.arguments&.arguments&.map(&:slice) == ["ActiveSupport::Concern"]
          end
          if node.is_a?(Prism::ModuleNode) && concern
            statements.each do |statement|
              next unless statement.is_a?(Prism::CallNode) && statement.receiver.nil? && statement.name == :included && statement.arguments.nil?
              next unless (block = statement.block).is_a?(Prism::BlockNode) && block.parameters.nil? && (body = block.body)

              delegations("class SigfactoryIncluded\n#{body.slice}\nend\n").each do |_owner, name, method, to, allow_nil|
                found << [inner.join("::"), name, method, to, allow_nil]
              end
            end
          end
          statements.each { queue << [_1, inner] }
        else
          node.compact_child_nodes.each { queue << [_1, nesting] } if node.is_a?(Prism::ProgramNode) || node.is_a?(Prism::StatementsNode)
        end
      end
      found
    end

    # The instance method names a text may define on whatever class a
    # block runs on, and whether it may define a name it does not spell.
    # of reads no def in a block, so a caller that takes the methods of a
    # class from of withholds what it decides from them where one of these
    # names may be defined after all: a def, an attr_*, alias,
    # alias_method, or define_method inside a block, and a def in a string
    # an eval call runs. The names an included or prepended block of a
    # module defines, which Active Support runs on each class that mixes
    # the module in, are kept by the module's name as written in its
    # nesting; the others may land on any class. A text that does not
    # parse may define anything.
    # @rbs text: String
    #: (String) -> [Array[String], Hash[String, Array[String]], bool]
    def self.block_names(text)
      result = Trees.of(text)
      return [[], {}, true] unless result.success?

      anywhere = [] #: Array[String]
      mixed = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[String]]
      unspelled = false
      # Each node with the names of its nesting, whether it is in a block,
      # and the module whose included block holds it.
      queue = [[result.value, [], false, nil]] #: Array[[Prism::Node, Array[String], bool, String?]]
      while (node, nesting, inside, mixer = queue.shift)
        found = [] #: Array[String]
        case node
        when Prism::ModuleNode, Prism::ClassNode
          written = node.constant_path.slice
          nesting = written.start_with?("::") ? [written.delete_prefix("::")] : [*nesting, written]
        when Prism::DefNode
          found << node.name.to_s if inside && node.receiver.nil?
        when Prism::AliasMethodNode
          found << node.new_name.slice.delete_prefix(":") if inside
        when Prism::CallNode
          arguments = node.arguments&.arguments || []
          if inside && node.receiver.nil? && BLOCK_DEFINERS.include?(node.name)
            spelled = arguments.reject { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::BlockArgumentNode) }
            spelled = spelled.take(1) if %i[alias_method define_method].include?(node.name)
            spelled.each do |argument|
              case argument
              when Prism::SymbolNode, Prism::StringNode
                name = argument.unescaped
                found.concat(node.name == :attr_writer ? ["#{name}="] : node.name == :attr_accessor ? [name, "#{name}="] : [name])
              else unspelled = true
              end
            end
          end
          if EVALS.include?(node.name)
            arguments.each do |argument|
              next unless argument.is_a?(Prism::StringNode) || argument.is_a?(Prism::InterpolatedStringNode)

              source = argument.slice
              unspelled = true if source.match?(/\bdef\s+(?:self\.)?[^\s(;]*#\{/)
              source.scan(/\bdef\s+(?!self\.)([A-Za-z_][\w]*[?!=]?)/) { found << Regexp.last_match(1).to_s }
            end
          end
          # The included block of a module, read as written in the module's body.
          if node.receiver.nil? && arguments.empty? && %i[included prepended].include?(node.name) && !inside && mixer.nil? && node.block.is_a?(Prism::BlockNode) && !nesting.empty?
            node.compact_child_nodes.each { queue << [_1, nesting, true, nesting.join("::")] }
            next
          end
        end
        mixer ? mixed[mixer].concat(found) : anywhere.concat(found)
        within = inside || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
        node.compact_child_nodes.each { queue << [_1, nesting, within, mixer] }
      end
      [anywhere.uniq.sort, mixed.transform_values { _1.uniq.sort }.reject { |_, names| names.empty? }, unspelled]
    end

    # The calls that define methods of the names they are given.
    BLOCK_DEFINERS = %i[attr_reader attr_writer attr_accessor alias_method define_method].freeze #: Array[Symbol]
    # The calls that may run a string as code that defines methods.
    EVALS = %i[eval class_eval module_eval instance_eval class_exec module_exec].freeze #: Array[Symbol]

    # What one class or module has gathered so far. Methods are keyed by
    # whether they are singleton and by name, so a later definition
    # replaces an earlier one, as it does when Ruby loads the text.
    class Builder
      attr_reader :name #: String
      attr_reader :kind #: String
      attr_accessor :superclass #: Reference?
      attr_accessor :record #: Facts::Record?
      # Whether the class is one RSpec makes for an example group.
      attr_accessor :spec #: bool
      attr_reader :includes #: Array[Reference]
      attr_reader :extends #: Array[Reference]
      attr_reader :constants #: Array[String]
      attr_reader :private_constants #: Array[String]
      attr_reader :defined #: Hash[[bool, String], Facts::Method]
      # What each method's definition is, as Ruby compares two: each def
      # its own, an attribute by its kind and name, and an alias or a
      # module function's copy the one it copies.
      attr_reader :origins #: Hash[[bool, String], Object]
      attr_reader :ran #: Array[String]
      attr_accessor :tests #: (Reference | false)?

      # @rbs name: String
      # @rbs kind: String
      def initialize(name, kind) #: void
        @name = name
        @kind = kind
        @superclass = nil
        @record = nil
        @spec = false
        @includes = []
        @extends = []
        @constants = []
        @private_constants = []
        @defined = {}
        @origins = {}
        @ran = []
        @tests = nil
      end

      #: () -> Namespace
      def to_namespace
        Namespace.new(
          name: name, kind: kind, superclass: superclass, includes: includes, extends: extends,
          constants: (constants - private_constants).uniq.sort,
          private_constants: (constants & private_constants).uniq.sort,
          defined_methods: defined.values.sort_by { [_1.singleton ? 1 : 0, _1.name] },
          record: record, ran: ran.uniq, tests: tests
        )
      end
    end

    # The body being read: the class or module it defines into, whether it
    # is the body of `class << self`, the names around it, and the
    # visibility and module_function mode a bare def there takes.
    class Frame
      attr_reader :builder #: Builder
      attr_reader :singleton #: bool
      attr_reader :nesting #: Array[String]
      attr_accessor :visibility #: String
      attr_accessor :module_function #: bool

      # @rbs builder: Builder
      # @rbs singleton: bool
      # @rbs nesting: Array[String]
      def initialize(builder, singleton, nesting) #: void
        @builder = builder
        @singleton = singleton
        @nesting = nesting
        @visibility = "public"
        @module_function = false
      end
    end

    # Reads one parsed text, statement by statement in the order Ruby runs
    # them, because a later statement can change what an earlier one
    # defined: a visibility call, an alias, a second def.
    class Reader
      # Forwardable's macros, whose methods take what the call passes and
      # are public whatever visibility is around them. The first four are
      # SingleForwardable's too, where a class extends that one, and define
      # on the class itself then, as the names with `single` always do.
      FORWARDERS = %i[def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate
                      def_single_delegator def_single_delegators single_delegate].freeze #: Array[Symbol]
      # The receivers that are the class's own singleton class, as written.
      SINGLETON_CLASS = ["singleton_class", "self.singleton_class"].freeze #: Array[String]
      # The macros read on one. Ruby takes the visibility around a call for
      # an attribute only on the class whose body it is, so each is public.
      ON_SINGLETON_CLASS = %i[attr_reader attr_writer attr_accessor attr attr_internal attr_internal_accessor attr_internal_reader attr_internal_writer
                              delegate alias_method].freeze #: Array[Symbol]
      # Active Support's macros that define on the class or module and on
      # its instances, with the names each defines for a name it is given.
      # Redefined::MACROS lists the same, and a test holds the two together.
      SHARED_ATTRIBUTES = {
        class_attribute: %w[%s %s= %s?],
        cattr_accessor: %w[%s %s=], mattr_accessor: %w[%s %s=], cattr_reader: %w[%s], mattr_reader: %w[%s],
        cattr_writer: %w[%s=], mattr_writer: %w[%s=],
        thread_cattr_accessor: %w[%s %s=], thread_mattr_accessor: %w[%s %s=], thread_cattr_reader: %w[%s], thread_mattr_reader: %w[%s],
        thread_cattr_writer: %w[%s=], thread_mattr_writer: %w[%s=]
      }.freeze #: Hash[Symbol, Array[String]]
      # Active Support's attributes whose variable has another name.
      INTERNAL_ATTRIBUTES = {
        attr_internal: %w[%s %s=], attr_internal_accessor: %w[%s %s=], attr_internal_reader: %w[%s], attr_internal_writer: %w[%s=]
      }.freeze #: Hash[Symbol, Array[String]]

      # A call of the writer can store a value the assignments in the file never show.
      attr_reader :attribute_writers #: Array[[String, String]]

      # @rbs @found: Hash[String, Builder]
      # @rbs @hooks: Array[String]
      # @rbs @path: String?
      # @rbs @concerns: bool
      # @rbs @lets: Array[[Builder, String, Prism::CallNode, Object]]

      # @rbs hooks: Array[String]
      # @rbs path: String?
      # @rbs concerns: bool
      def initialize(hooks, path = nil, concerns: false) #: void
        @attribute_writers = []
        @lets = []
        @found = {} #: Hash[String, Builder]
        @hooks = hooks
        @path = path
        @concerns = concerns
      end

      # @rbs program: Prism::ProgramNode
      # @rbs matchers: bool
      #: (Prism::ProgramNode, ?matchers: bool) -> Array[Namespace]
      def read(program, matchers: false)
        if matchers && (path = @path)
          program.statements.body.each do |node|
            matcher = Specs.matcher(node, path) or next
            name, _, body = matcher
            @found["Sigfactory"] ||= Builder.new("Sigfactory", "module")
            builder = @found[name] = Builder.new(name, "class")
            statements(body, Frame.new(builder, false, []))
          end
        end
        statements(program.statements, nil)
        required = program.statements.body.filter_map { Outline.ran(_1) if _1.is_a?(Prism::CallNode) }.select { _1.start_with?("require ") }
        @found.each_value { _1.ran.concat(required) }
        @found.values.map(&:to_namespace)
      end

      # After read: the instance methods whose definition is still an
      # attribute's reader.
      #: () -> Array[[String, String, String]]
      def attribute_readers
        @found.values.flat_map do |builder|
          builder.origins.filter_map do |key, origin|
            singleton, name = key
            next if singleton || !origin.is_a?(Array) || origin[0] != :reader

            found = ["::#{builder.name}", name, "@#{origin[1]}"] #: [String, String, String]
            found
          end
        end.sort_by { _1.join(" ") }
      end

      # Every memoized helper read as a statement of a group's body, also
      # one a later statement replaces (Outline.dynamic_lets).
      #: () -> Array[Prism::CallNode]
      def let_calls
        @lets.map { _1[2] }
      end

      # Each method a memoized helper defines that no later statement of
      # its group replaces: the group's class, the name, and the call
      # (Outline.lets).
      #: () -> Array[[String, String, Prism::CallNode]]
      def lets
        @lets.filter_map do |builder, name, node, origin|
          [builder.name, name, node] if builder.origins[[false, name]].equal?(origin)
        end
      end

      # After read: the methods whose definition is a def written under
      # another name that still holds it.
      #: () -> Array[[String, String, bool, String]]
      def aliases
        @found.values.flat_map do |builder|
          builder.origins.filter_map do |key, origin|
            singleton, name = key
            next unless origin.is_a?(Array) && origin[0] == :def && origin[1] == singleton && origin[2] != name
            next unless builder.origins[[singleton, origin[2]]].equal?(origin)

            found = ["::#{builder.name}", name, singleton, origin[2].to_s] #: [String, String, bool, String]
            found
          end
        end.sort_by { [_1[0], _1[1], _1[2] ? 1 : 0] }
      end

      # After read: the instance methods whose definition is still a
      # delegate's.
      #: () -> Array[[String, String, String, String, bool?]]
      def delegations
        @found.values.flat_map do |builder|
          builder.origins.filter_map do |key, origin|
            singleton, name = key
            next if singleton || !origin.is_a?(Array) || origin[0] != :delegate

            found = ["::#{builder.name}", name, origin[2], origin[3], origin[4]] #: [String, String, String, String, bool?]
            found
          end
        end.sort_by { _1.take(4).join(" ") }
      end

      private

      # @rbs node: Prism::Node?
      # @rbs frame: Frame?
      #: (Prism::Node?, Frame?) -> void
      def statements(node, frame)
        return unless node.is_a?(Prism::StatementsNode)

        node.body.each { statement(_1, frame) }
      end

      # A statement at the top of the text or of a class body. Anything
      # that runs only on a condition, or in a block, does not settle what
      # is defined, so it is passed over, but for the block of a hook the
      # caller names.
      # @rbs node: Prism::Node
      # @rbs frame: Frame?
      #: (Prism::Node, Frame?) -> void
      def statement(node, frame)
        return group(node, frame) if spec?(node, frame)
        # Ruby defines a class, a module, or a constant written in a
        # group's block where the block is written, not on the group.
        return if frame&.builder&.spec && (node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) ||
                                            node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode))
        return let(node, frame) if frame&.builder&.spec && node.is_a?(Prism::CallNode) && node.receiver.nil? && Specs::LETS.include?(node.name.to_s)

        case node
        when Prism::ClassNode, Prism::ModuleNode then namespace(node, frame)
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode then constant(node, frame)
        when Prism::CallNode
          return hooked(node, frame) if hook?(node)
          return concern(node, frame) if frame && concern?(node, frame)
        end
        return top_level(node) if frame.nil? && node.is_a?(Prism::DefNode)
        return unless frame

        case node
        when Prism::SingletonClassNode then singleton_class(node, frame)
        when Prism::DefNode then define(node, frame)
        when Prism::CallNode
          if node.receiver.nil?
            macro(node, frame)
            (said = Outline.ran(node)) && !frame.singleton && frame.builder.ran << said
          elsif !frame.singleton && SINGLETON_CLASS.include?(node.receiver&.slice) && ON_SINGLETON_CLASS.include?(node.name)
            # Ruby gives an attribute the visibility around it only where
            # the class of the body is the one the call is on.
            macro(node, Frame.new(frame.builder, true, frame.nesting))
          end
        when Prism::AliasMethodNode then alias_of(node.new_name, node.old_name, frame)
        when Prism::UndefNode then node.names.each { remove(literal(_1), frame) }
        end
      end

      # Whether the call is `included do` or `class_methods do` in the body
      # of a module that extends ActiveSupport::Concern.
      # @rbs node: Prism::CallNode
      # @rbs frame: Frame
      #: (Prism::CallNode, Frame) -> bool
      def concern?(node, frame)
        @concerns && %i[included class_methods].include?(node.name) && node.receiver.nil? && node.arguments.nil? && node.block.is_a?(Prism::BlockNode) &&
          frame.builder.kind == "module" && !frame.singleton && frame.builder.extends.any? { _1.path.split("::").last == "Concern" }
      end

      # What the block says. A class, a module, or a constant in it is
      # defined where the block is written, whatever self is.
      # @rbs node: Prism::CallNode
      # @rbs frame: Frame
      #: (Prism::CallNode, Frame) -> void
      def concern(node, frame)
        body = node.block&.then { _1.is_a?(Prism::BlockNode) ? _1.body : nil }
        return unless body.is_a?(Prism::StatementsNode)

        name = "#{frame.builder.name}#{node.name == :included ? INCLUDED_BLOCK : "::ClassMethods"}"
        inner = Frame.new((@found[name] ||= Builder.new(name, node.name == :included ? "class" : "module")), false, frame.nesting)
        body.body.each do |each|
          lexical = each.is_a?(Prism::ClassNode) || each.is_a?(Prism::ModuleNode) || each.is_a?(Prism::ConstantWriteNode) || each.is_a?(Prism::ConstantOrWriteNode)
          statement(each, lexical ? frame : inner)
        end
      end

      # Whether the call opens an example group that gets a class: the
      # file's path is known, and the call is at the top of the file or in
      # the block of a group that has one.
      # @rbs node: Prism::Node
      # @rbs frame: Frame?
      #: (Prism::Node, Frame?) -> bool
      def spec?(node, frame)
        !@path.nil? && (frame.nil? || frame.builder.spec) && !Specs.opening(node).nil?
      end

      # The class of an example group, a subclass of the group around it or
      # of RSpec's, and its block read as the class's body, with the
      # nesting of the place the block is written.
      # @rbs node: Prism::Node
      # @rbs frame: Frame?
      #: (Prism::Node, Frame?) -> void
      def group(node, frame)
        path = @path or return
        line = Specs.opening(node) or return
        return unless node.is_a?(Prism::CallNode) && (block = node.block).is_a?(Prism::BlockNode)

        names = Specs::NAMESPACE.split("::")
        names.each_index do |at|
          module_name = names.take(at + 1).join("::")
          @found[module_name] ||= Builder.new(module_name, "module")
        end
        name = Specs.name(path, line)
        builder = (@found[name] ||= Builder.new(name, "class"))
        builder.spec = true
        # Only an outer description can name the module without looking
        # through a parent group's metadata.
        if !frame && (first = node.arguments&.arguments&.first) && (described = constant_path(first))
          builder.tests = Reference.new(path: described, nesting: [])
        end
        outer = frame&.nesting || []
        parent = frame ? "::#{frame.builder.name}" : "::#{Specs::EXAMPLE_GROUP}"
        builder.superclass = Reference.new(path: parent, nesting: [])
        statements(block.body, Frame.new(builder, false, outer))
      end

      # The methods a memoized helper defines on its group: the name its
      # first argument gives as a literal, and `subject` for `subject`.
      # @rbs node: Prism::CallNode
      # @rbs frame: Frame
      #: (Prism::CallNode, Frame) -> void
      def let(node, frame)
        named = literal(node.arguments&.arguments&.first)
        names = node.name.to_s.start_with?("subject") ? ["subject", named] : [named]
        names.compact.uniq.each do |name|
          origin = Object.new
          put(frame.builder, false, name, "public", [], origin)
          @lets << [frame.builder, name, node, origin]
        end
      end

      # A call the caller says runs its block, such as a load hook. A
      # name with no receiver, such as Rake's `namespace`, is a call on
      # self whose block runs where it is written.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def hook?(node)
        return false unless node.block.is_a?(Prism::BlockNode)
        return @hooks.include?(node.name.to_s) if node.receiver.nil?

        receiver = chain(node.receiver)
        !receiver.nil? && @hooks.include?("#{receiver}.#{node.name}")
      end

      # A receiver as written: a constant, or calls without arguments on
      # one, such as Rails.application.config. nil for anything else.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def chain(node)
        return constant_path(node)&.delete_prefix("::") unless node.is_a?(Prism::CallNode)
        return nil unless node.arguments.nil? && node.block.nil?

        (receiver = chain(node.receiver)) && "#{receiver}.#{node.name}"
      end

      # The classes, modules, and constants of a hook's block. Its methods
      # and macros run on whatever self the hook gives, which the text does
      # not settle, so they are passed over: a load hook runs its block
      # with instance_eval, which makes a def there the base's own. A hook
      # with no receiver yields to its block where it is written, so a def
      # in it at the top of the text is the top level's, a private method
      # of Object, as Ruby makes a def in a block it does not evaluate on
      # another object.
      # @rbs node: Prism::CallNode
      # @rbs frame: Frame?
      #: (Prism::CallNode, Frame?) -> void
      def hooked(node, frame)
        body = node.block&.then { _1.is_a?(Prism::BlockNode) ? _1.body : nil }
        return unless body.is_a?(Prism::StatementsNode)

        body.body.each do |inner|
          case inner
          when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode then statement(inner, frame)
          when Prism::DefNode then top_level(inner) if frame.nil? && node.receiver.nil?
          when Prism::CallNode then hooked(inner, frame) if hook?(inner)
          end
        end
      end

      # Ruby makes a def at the top of a file a private method of Object,
      # so every object answers it with self as the receiver, such as a
      # test that calls a helper its test helper file defines. `def
      # self.x` there is a method of the main object alone, which no other
      # code reaches by self, so it is passed over.
      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> void
      def top_level(node)
        return if node.receiver

        frame = Frame.new((@found["Object"] ||= Builder.new("Object", "class")), false, [])
        frame.visibility = "private"
        define(node, frame)
      end

      # @rbs node: Prism::ClassNode | Prism::ModuleNode
      # @rbs frame: Frame?
      #: (Prism::ClassNode | Prism::ModuleNode, Frame?) -> void
      def namespace(node, frame)
        return if frame&.singleton

        name = defined_name(node.constant_path, frame) or return
        kind = node.is_a?(Prism::ClassNode) ? "class" : "module"
        builder = (@found[name] ||= Builder.new(name, kind))
        outer = frame&.nesting || []
        superclass = node.superclass if node.is_a?(Prism::ClassNode)
        if superclass && !record(superclass, builder, outer)
          builder.superclass ||= Reference.new(path: constant_path(superclass) || Outline.indexed(superclass) || superclass.slice, nesting: outer)
        end
        statements(node.body, Frame.new(builder, false, [name, *outer]))
      end

      # The name a class or module statement defines. A bare name defines
      # it in the class or module around it. A scoped name, such as
      # Admin::OrderTest, looks its scope up through constants the text
      # may not show, so one inside another namespace is passed over.
      # @rbs path: Prism::Node
      # @rbs frame: Frame?
      #: (Prism::Node, Frame?) -> String?
      def defined_name(path, frame)
        case path
        when Prism::ConstantReadNode then frame ? "#{frame.builder.name}::#{path.name}" : path.name.to_s
        when Prism::ConstantPathNode
          written = constant_path(path) or return nil
          return written.delete_prefix("::") if written.start_with?("::")

          frame ? nil : written
        end
      end

      # A constant path as written, nil for anything but constants.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def constant_path(node) = Outline.written(node)

      # @rbs node: Prism::SingletonClassNode
      # @rbs frame: Frame
      #: (Prism::SingletonClassNode, Frame) -> void
      def singleton_class(node, frame)
        return unless node.expression.is_a?(Prism::SelfNode) && !frame.singleton

        statements(node.body, Frame.new(frame.builder, true, frame.nesting))
      end

      # `X = Struct.new(:a)` and `X = Data.define(:a)` make a class named
      # X; any other value is a constant.
      # @rbs node: Prism::ConstantWriteNode | Prism::ConstantOrWriteNode
      # @rbs frame: Frame?
      #: (Prism::ConstantWriteNode | Prism::ConstantOrWriteNode, Frame?) -> void
      def constant(node, frame)
        return if frame&.singleton

        # Struct.new or Data.define with members the text does not spell
        # makes a class whose readers and new no outline can name: a class
        # with none of them would refuse every call of one, so it stays a
        # constant, which the skeleton writes untyped.
        unless record_of(node.value)
          frame&.builder&.constants&.push(node.name.to_s)
          return
        end

        name = frame ? "#{frame.builder.name}::#{node.name}" : node.name.to_s
        record(node.value, (@found[name] ||= Builder.new(name, "class")), frame&.nesting || [])
      end

      # Makes the class a Struct or Data class when the value makes one,
      # and says whether it did. The superclass is Struct or Data as
      # written, which the caller resolves like any other name.
      # @rbs node: Prism::Node
      # @rbs builder: Builder
      # @rbs outer: Array[String]
      #: (Prism::Node, Builder, Array[String]) -> bool
      def record(node, builder, outer)
        record = record_of(node) or return false
        return false unless node.is_a?(Prism::CallNode)

        builder.record ||= record
        builder.superclass ||= Reference.new(path: constant_path(node.receiver).to_s, nesting: outer)
        # Struct.new and Data.define run their block on the class they
        # make, with the constants of the place they are called from.
        block = node.block
        statements(block.body, Frame.new(builder, false, outer)) if block.is_a?(Prism::BlockNode)
        true
      end

      # The members of Struct.new or Data.define when the call names them
      # all as literal symbols, with Struct's keyword_init when it is a
      # literal. A splat, a name for the Struct class, or any other option
      # leaves the class unsettled.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Facts::Record?
      def record_of(node)
        return nil unless node.is_a?(Prism::CallNode)

        kind = { ["Struct", :new] => "struct", ["Data", :define] => "data" }.fetch([constant_path(node.receiver)&.delete_prefix("::"), node.name], nil)
        return nil unless kind

        arguments = node.arguments&.arguments || []
        last = arguments.last
        options = last if last.is_a?(Prism::KeywordHashNode)
        members = options ? arguments[0...-1].to_a : arguments
        return nil unless members.all?(Prism::SymbolNode)

        keyword_init = nil #: bool?
        if options
          return nil unless kind == "struct" && options.elements.size == 1

          pair = options.elements.first
          return nil unless pair.is_a?(Prism::AssocNode) && literal(pair.key) == "keyword_init"

          case pair.value
          when Prism::TrueNode then keyword_init = true
          when Prism::FalseNode then keyword_init = false
          when Prism::NilNode then keyword_init = nil
          else return nil
          end
        end
        fields = members.map { literal(_1).to_s }
        Facts::Record.new(kind: kind, fields: fields, keyword_init: keyword_init)
      end

      # Defines the method and says which it is, nil when the def is not
      # one on this class or module or its singleton.
      # @rbs node: Prism::DefNode
      # @rbs frame: Frame
      #: (Prism::DefNode, Frame) -> [bool, String]?
      def define(node, frame)
        receiver = node.receiver
        return nil if receiver && (!receiver.is_a?(Prism::SelfNode) || frame.singleton)

        singleton = frame.singleton || !receiver.nil?
        name = node.name.to_s
        parameters = parameters(node.parameters)
        visibility =
          if receiver then "public"
          elsif !singleton && ALWAYS_PRIVATE.include?(name) then "private"
          else frame.visibility
          end
        # Each def is its own, and keeps the name it was written with, so an
        # alias of it can say which def it copies (Outline.aliases).
        origin = [:def, singleton, name, Object.new]
        put(frame.builder, singleton, name, visibility, parameters, origin)
        # A module function is also a public method of the module itself.
        put(frame.builder, true, name, "public", parameters, origin) if frame.module_function && !singleton
        [singleton, name]
      end

      # @rbs builder: Builder
      # @rbs singleton: bool
      # @rbs name: String
      # @rbs visibility: String
      # @rbs parameters: Array[Facts::Parameter]
      # @rbs origin: Object
      #: (Builder, bool, String, String, Array[Facts::Parameter], Object) -> void
      def put(builder, singleton, name, visibility, parameters, origin)
        # A name of bytes that are not valid in its encoding, as a define_method
        # of an image's magic number gives, has no form RBS can write, and only
        # a send by that literal reaches it, which the checker leaves untyped.
        return unless name.valid_encoding?

        # attr_writer and attr_accessor make Ruby's own writer, and an alias
        # copies it; a def of the name takes its place, with another origin.
        writer = origin.is_a?(Array) && origin[0] == :writer && !singleton
        builder.defined[[singleton, name]] = Facts::Method.new(name: name, singleton: singleton, visibility: visibility, attribute_writer: writer, parameters: parameters)
        builder.origins[[singleton, name]] = origin
      end

      # The parameters as Method#parameters gives them, which names an
      # anonymous rest, keyword rest, or block by its sigil.
      # @rbs node: Prism::ParametersNode?
      #: (Prism::ParametersNode?) -> Array[Facts::Parameter]
      def parameters(node)
        return [] unless node

        list = [] #: Array[Facts::Parameter]
        node.requireds.each { list << required(_1) }
        node.optionals.each { list << Facts::Parameter.new(kind: "opt", name: _1.name.to_s) }
        rest = node.rest
        list << Facts::Parameter.new(kind: "rest", name: rest.name&.to_s || "*") if rest.is_a?(Prism::RestParameterNode)
        node.posts.each { list << required(_1) }
        # Ruby lists the required keywords before the optional ones, in
        # whatever order they are written.
        required, optional = node.keywords.partition { _1.is_a?(Prism::RequiredKeywordParameterNode) }
        required.each { list << Facts::Parameter.new(kind: "keyreq", name: _1.name.to_s) }
        optional.each { list << Facts::Parameter.new(kind: "key", name: _1.name.to_s) }
        case (keyword_rest = node.keyword_rest)
        when Prism::KeywordRestParameterNode then list << Facts::Parameter.new(kind: "keyrest", name: keyword_rest.name&.to_s || "**")
        when Prism::NoKeywordsParameterNode then list << Facts::Parameter.new(kind: "nokey", name: nil)
        when Prism::ForwardingParameterNode then return list + FORWARDING
        end
        block = node.block
        list << Facts::Parameter.new(kind: "block", name: block.name&.to_s || "&") if block
        list
      end

      # A destructured parameter, such as (a, b), has no name of its own.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Facts::Parameter
      def required(node)
        Facts::Parameter.new(kind: "req", name: node.is_a?(Prism::RequiredParameterNode) ? node.name.to_s : nil)
      end

      # A call with no receiver in a class body that changes what the class
      # defines. It returns the methods it defined, so that a visibility
      # call around it, such as `private attr_reader :x`, can reach them.
      # @rbs node: Prism::CallNode
      # @rbs frame: Frame
      #: (Prism::CallNode, Frame) -> Array[[bool, String]]
      def macro(node, frame)
        arguments = node.arguments&.arguments || []
        return forwarded(node.name, arguments, frame) if FORWARDERS.include?(node.name)

        shared_attributes(node.name, arguments, frame) if SHARED_ATTRIBUTES.key?(node.name)
        internal_attributes(node.name, arguments, frame) if INTERNAL_ATTRIBUTES.key?(node.name)
        case node.name
        when :include, :extend then mix(node.name, arguments, frame)
        when :public, :private, :protected then visibility(node.name.to_s, arguments, frame)
        when :public_class_method, :private_class_method then class_visibility(node.name, arguments, frame)
        when :module_function then module_function(arguments, frame)
        when :attr_reader, :attr_writer, :attr_accessor, :attr then return attributes(node.name, arguments, frame)
        when :delegate then return !forwardable(frame).nil? && arguments.size == 1 ? forwarded(node.name, arguments, frame) : delegated(arguments, frame)
        when :tests then frame.builder.tests = tested(arguments, frame) unless frame.singleton
        when :alias_method
          return [] unless arguments.size == 2

          key = alias_of(arguments[0], arguments[1], frame)
          return key ? [key] : []
        when :private_constant
          frame.builder.private_constants.concat(arguments.filter_map { literal(_1) }) unless frame.singleton
        when :remove_method, :undef_method then arguments.each { remove(literal(_1), frame) }
        else
          # `memoize def total = 1`: Ruby makes the method before the call
          # gets its name, whatever the call then does with it.
          return arguments.select { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::CallNode) }.flat_map { named(_1, frame, frame.singleton) }
        end
        []
      end

      # The helper Action View's `tests` names: one constant as written.
      # A symbol or a string goes through the app's inflections to a name,
      # which the text does not settle, so it is false, as anything else.
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Array[Prism::Node], Frame) -> (Reference | false)
      def tested(arguments, frame)
        path = arguments.size == 1 ? constant_path(arguments.first) : nil
        path ? Reference.new(path: path, nesting: frame.nesting) : false
      end

      # include and extend, each mixing its arguments in from the last, so
      # that `include A, B` puts A before B among the ancestors. A module
      # already mixed in stays where it was.
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Symbol, Array[Prism::Node], Frame) -> void
      def mix(name, arguments, frame)
        return if frame.singleton && name == :extend

        list = name == :include && !frame.singleton ? frame.builder.includes : frame.builder.extends
        arguments.reverse_each do |argument|
          reference =
            if argument.is_a?(Prism::SelfNode) then Reference.new(path: "::#{frame.builder.name}", nesting: [])
            elsif argument.is_a?(Prism::CallNode) && argument.slice == ROUTES
              Reference.new(path: ROUTES, nesting: [])
            elsif (path = constant_path(argument)) then Reference.new(path: path, nesting: frame.nesting)
            end
          list << reference if reference && !list.include?(reference)
        end
      end

      # A bare visibility call sets the visibility of the defs after it,
      # and ends module_function's; with arguments it sets theirs.
      # @rbs visibility: String
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (String, Array[Prism::Node], Frame) -> void
      def visibility(visibility, arguments, frame)
        if arguments.empty?
          frame.visibility = visibility
          frame.module_function = false
          return
        end
        arguments.flat_map { named(_1, frame, frame.singleton) }.each { set_visibility(frame.builder, _1, visibility) }
      end

      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Symbol, Array[Prism::Node], Frame) -> void
      def class_visibility(name, arguments, frame)
        return if frame.singleton

        visibility = name == :private_class_method ? "private" : "public"
        arguments.flat_map { named(_1, frame, true) }.each { set_visibility(frame.builder, _1, visibility) }
      end

      # module_function makes each method a private instance method and a
      # public method of the module, which keeps the parameters the method
      # had then. Bare, it does so for the defs after it.
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Array[Prism::Node], Frame) -> void
      def module_function(arguments, frame)
        return unless frame.builder.kind == "module" && !frame.singleton

        if arguments.empty?
          frame.visibility = "private"
          frame.module_function = true
          return
        end
        arguments.flat_map { named(_1, frame, false) }.each do |key|
          method = frame.builder.defined[key] or next
          frame.builder.defined[key] = method.with(visibility: "private")
          origin = frame.builder.origins.fetch(key)
          # A class leaves a method as it is when the same definition is set
          # on it again, and the module's singleton class is a class.
          next if frame.builder.origins[[true, method.name]] == origin

          put(frame.builder, true, method.name, "public", method.parameters, origin)
        end
      end

      # The methods an argument of a visibility call names, on the side
      # the call looks them up on: a literal name, an array of them, or the
      # names a def or a macro there returns. A def or a macro is run
      # first, and returns only names, so `private def self.x` looks up an
      # instance method x, as Ruby does.
      # @rbs node: Prism::Node
      # @rbs frame: Frame
      # @rbs singleton: bool
      #: (Prism::Node, Frame, bool) -> Array[[bool, String]]
      def named(node, frame, singleton)
        return node.elements.flat_map { named(_1, frame, singleton) } if node.is_a?(Prism::ArrayNode)

        names = [] #: Array[String]
        case node
        when Prism::SymbolNode, Prism::StringNode then names << literal(node).to_s
        when Prism::DefNode then names.concat([define(node, frame)&.last].compact)
        when Prism::CallNode then names.concat(macro(node, frame).map(&:last)) if node.receiver.nil?
        end
        names.map { [singleton, _1] }
      end

      # A visibility call on a method the class does not define itself,
      # such as an inherited one, leaves the class's own methods as they are.
      # @rbs builder: Builder
      # @rbs key: [bool, String]
      # @rbs visibility: String
      #: (Builder, [bool, String], String) -> void
      def set_visibility(builder, key, visibility)
        method = builder.defined[key] or return
        builder.defined[key] = method.with(visibility: visibility)
      end

      # Readers take nothing and writers one value, which Ruby leaves
      # unnamed. A name that is not a literal is not settled, and a literal
      # true or false is attr's old way to ask for a writer.
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Symbol, Array[Prism::Node], Frame) -> Array[[bool, String]]
      def attributes(name, arguments, frame)
        return [] if arguments.any? { _1.is_a?(Prism::TrueNode) || _1.is_a?(Prism::FalseNode) }

        arguments.filter_map { literal(_1) }.flat_map do |attribute|
          methods = [] #: Array[[String, Array[Facts::Parameter]]]
          methods << [attribute, []] unless name == :attr_writer
          methods << ["#{attribute}=", [Facts::Parameter.new(kind: "req", name: nil)]] if %i[attr_writer attr_accessor].include?(name)
          methods.map do |method, parameters|
            @attribute_writers << ["::#{frame.builder.name}", "@#{attribute}"] unless frame.singleton || parameters.empty?
            put(frame.builder, frame.singleton, method, frame.visibility, parameters, [parameters.empty? ? :reader : :writer, attribute])
            [frame.singleton, method]
          end
        end
      end

      # Active Support's attributes of a class or module: each literal name
      # is a method of the class or module itself, and one of its instances
      # unless an option says false, all public whatever visibility is
      # around the call. An option whose value the text does not settle, or
      # a splat of options, leaves the instance's methods out, and
      # class_attribute's predicate too. class_attribute is a method of
      # Class, so in a module's body it is another method or an error.
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Symbol, Array[Prism::Node], Frame) -> void
      def shared_attributes(name, arguments, frame)
        return if frame.singleton || (name == :class_attribute && frame.builder.kind != "class")

        options = arguments.last
        given = { "instance_accessor" => true, "instance_reader" => nil, "instance_writer" => nil, "instance_predicate" => true } #: Hash[String, bool?]
        settled = true
        if options.is_a?(Prism::KeywordHashNode)
          options.elements.each do |pair|
            key = pair.is_a?(Prism::AssocNode) ? literal(pair.key) : nil
            next settled = false unless key && pair.is_a?(Prism::AssocNode)
            next unless given.key?(key)

            case pair.value
            when Prism::TrueNode then given[key] = true
            when Prism::FalseNode, Prism::NilNode then given[key] = false
            else settled = false
            end
          end
        end
        both = given["instance_accessor"]
        # class_attribute takes the accessor's option as the default of the
        # other two; the others ask for both of them.
        on_instance = %w[instance_reader instance_writer].to_h do |key|
          value = given[key]
          [key, settled && (name == :class_attribute ? (value.nil? ? both : value) : both && value != false)]
        end
        arguments.filter_map { literal(_1) }.each do |attribute|
          # The instance's writer of class_attribute is Ruby's own, so it
          # writes the variable of the name. An option that is not settled
          # may ask for it.
          @attribute_writers << ["::#{frame.builder.name}", "@#{attribute}"] if name == :class_attribute && (!settled || on_instance["instance_writer"])
          SHARED_ATTRIBUTES.fetch(name).each do |form|
            next if form == "%s?" && !(settled && given["instance_predicate"])

            writer = form.end_with?("=")
            parameters = writer ? [Facts::Parameter.new(kind: "req", name: name == :class_attribute ? "value" : "val")] : [] #: Array[Facts::Parameter]
            method = form.sub("%s", attribute)
            put(frame.builder, true, method, "public", parameters, [:shared, name, method])
            next unless on_instance[writer ? "instance_writer" : "instance_reader"]

            put(frame.builder, false, method, "public", parameters, [:shared, name, method])
          end
        end
      end

      # Active Support's attr_internal and its two halves: attributes whose
      # variable has another name, public whatever visibility is around
      # them, since the call that makes each runs in a method of its own.
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Symbol, Array[Prism::Node], Frame) -> void
      def internal_attributes(name, arguments, frame)
        arguments.filter_map { literal(_1) }.each do |attribute|
          INTERNAL_ATTRIBUTES.fetch(name).each do |form|
            method = form.sub("%s", attribute)
            parameters = form.end_with?("=") ? [Facts::Parameter.new(kind: "req", name: nil)] : [] #: Array[Facts::Parameter]
            @attribute_writers << ["::#{frame.builder.name}", "@_#{attribute}"] unless frame.singleton || parameters.empty?
            put(frame.builder, frame.singleton, method, "public", parameters, [:internal, method])
          end
        end
      end

      # Active Support's delegate, which every Rails app has: a method per
      # name that forwards its arguments, public whatever visibility is
      # around it unless private: true says so, named with the prefix the
      # options give. Options the text does not settle define nothing.
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Array[Prism::Node], Frame) -> Array[[bool, String]]
      def delegated(arguments, frame)
        options = arguments.last
        return [] unless options.is_a?(Prism::KeywordHashNode)

        given = {} #: Hash[String, Prism::Node]
        options.elements.each do |pair|
          return [] unless pair.is_a?(Prism::AssocNode) && (key = literal(pair.key))

          given[key] = pair.value
        end
        written = arguments[0...-1].to_a
        names = written.filter_map { literal(_1) }
        to = given["to"]&.then { literal(_1) }
        return [] if names.empty? || names.size != written.size || to.nil?

        prefix =
          case (value = given["prefix"])
          when nil, Prism::FalseNode, Prism::NilNode then ""
          when Prism::TrueNode then to.match?(/\A[a-z_]/) ? "#{to}_" : (return [])
          else literal(value)&.then { "#{_1}_" } or return []
          end
        visibility =
          case given["private"]
          when nil, Prism::FalseNode, Prism::NilNode then "public"
          when Prism::TrueNode then "private"
          else return []
          end
        allow_nil =
          case given["allow_nil"]
          when nil, Prism::FalseNode, Prism::NilNode then false
          when Prism::TrueNode then true
          end
        names.map do |name|
          method = "#{prefix}#{name}"
          parameters = method.end_with?("=") ? [Facts::Parameter.new(kind: "req", name: "arg")] : FORWARDING
          put(frame.builder, frame.singleton, method, visibility, parameters, [:delegate, method, name, to, allow_nil])
          [frame.singleton, method]
        end
      end

      # The methods that one of Forwardable's macros makes: the names after
      # the accessor, the last name of def_delegator, or the keys of the
      # hash that `delegate` and its like take. A name the text does not
      # give defines nothing here.
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs frame: Frame
      #: (Symbol, Array[Prism::Node], Frame) -> Array[[bool, String]]
      def forwarded(name, arguments, frame)
        single = name.name.include?("single") || (!name.name.include?("instance") && forwardable(frame) == true)
        # Ruby has neither macro in the other place without another extend.
        return [] if single && frame.singleton

        given = arguments.flat_map { _1.is_a?(Prism::SplatNode) && (list = _1.expression).is_a?(Prism::ArrayNode) ? list.elements : [_1] }
        names =
          if name.end_with?("delegators") then given.drop(1).filter_map { literal(_1) } - %w[__send__ __id__]
          elsif name.end_with?("delegator") then given.size.between?(2, 3) ? given.last(1).filter_map { literal(_1) } : []
          else
            hash = given.first
            pairs = hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode) ? hash.elements : [] #: Array[Prism::Node]
            pairs.flat_map { |pair| pair.is_a?(Prism::AssocNode) ? ((keys = pair.key).is_a?(Prism::ArrayNode) ? keys.elements : [keys]) : [] }.filter_map { literal(_1) }
          end #: Array[String]
        names.each { put(frame.builder, frame.singleton || single, _1, "public", FORWARDING, [:forwarded, _1]) }
        single ? [] : names.map { [frame.singleton, _1] }
      end

      # Whether the class's macros of Forwardable define on the class itself:
      # true where the last of the two modules it extends is
      # SingleForwardable, false where it is Forwardable, and nil where the
      # text extends neither.
      # @rbs frame: Frame
      #: (Frame) -> bool?
      def forwardable(frame)
        found = frame.builder.extends.map { _1.path.delete_prefix("::") }.reverse.find { %w[Forwardable SingleForwardable].include?(_1) }
        found && found == "SingleForwardable"
      end

      # Whether this Ruby, which is the one that runs the text, leaves a name
      # as it is where an alias gives it the definition that it has.
      ALIAS_KEPT = (RUBY_VERSION.split(".").map(&:to_i) <=> [4, 1]).to_i.negative? #: bool

      # An alias is a copy of the method as it is now, with its visibility.
      # The method of a superclass or a library is not in the text. Ruby
      # raises where there is none, so the alias is a method for sure, and
      # only its parameters and its visibility are not known: it is written
      # to take anything, and public, which refuses no call.
      # @rbs new_name: Prism::Node
      # @rbs old_name: Prism::Node
      # @rbs frame: Frame
      #: (Prism::Node, Prism::Node, Frame) -> [bool, String]?
      def alias_of(new_name, old_name, frame)
        added = literal(new_name) or return nil
        builder = frame.builder
        key = [frame.singleton, literal(old_name).to_s] #: [bool, String]
        target = [frame.singleton, added] #: [bool, String]
        unless builder.defined.key?(key)
          put(builder, frame.singleton, added, "public", FORWARDING, [:copied, Object.new])
          return target
        end
        method = builder.defined.fetch(key)
        origin = builder.origins.fetch(key)
        # In a class, an alias of the definition the name already has changes
        # nothing before Ruby 4.1, not even the visibility it has now; a
        # module, and a class since then, replaces it.
        unchanged = ALIAS_KEPT && (builder.kind == "class" || frame.singleton) && builder.origins[target] == origin
        put(builder, frame.singleton, added, method.visibility, method.parameters, origin) unless unchanged
        target
      end

      # @rbs name: String?
      # @rbs frame: Frame
      #: (String?, Frame) -> void
      def remove(name, frame)
        return unless name

        frame.builder.defined.delete([frame.singleton, name])
        frame.builder.origins.delete([frame.singleton, name])
      end

      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def literal(node)
        case node
        when Prism::SymbolNode, Prism::StringNode then node.unescaped
        end
      end
    end
  end
end
