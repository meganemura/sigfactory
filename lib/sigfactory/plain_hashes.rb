# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "library_objects"
require_relative "closed_world"
require_relative "trees"

module Sigfactory
  # The reads of a hash that ask the key for `hash` and `eql?` alone, which
  # every object answers. A hash of Ruby's own does more only where it was
  # made with a block, which gets the key. So the hash has to be one that the
  # texts show: a literal, or a constant or an instance variable that every text
  # writes as one. One that is not frozen counts only where no text hands it to
  # other code, since `replace` gives it the block of another hash. It is pure: the app's texts in, whether a call is such a read
  # out. It knows Prism and nothing of the checker or files.
  class PlainHashes
    # The methods of a hash that look for a key. What `fetch` gives in place
    # of a missing one is another place of the call. With nothing there, it
    # refuses every key that the hash does not hold, so a class could be written.
    READS = %i[[] fetch key? has_key? include? member? dig].to_set.freeze #: Set[Symbol]

    # Methods of a list that give a new hash, made with no block of its own.
    MADE = %i[index_by group_by index_with tally].to_set.freeze #: Set[Symbol]

    # What gives a hash a block after it was made.
    CHANGED = /\bdefault_proc\s*=/ #: Regexp

    # What gives back the hash itself, and to no other code.
    SELVES = %i[clear each each_pair each_key each_value].to_set.freeze #: Set[Symbol]

    # What a text may call on such a hash and still be the only one to have it.
    USES = (READS | SELVES | %i[[]= store delete size length count empty? any? keys values shift]).freeze #: Set[Symbol]

    # What gives a key of the hash back. any? and count do where they have a
    # block, or an argument that is asked about each pair.
    GIVES = %i[each each_pair each_key keys shift].to_set.freeze #: Set[Symbol]

    # What gives a class the methods of a module.
    MIXERS = %i[include prepend extend].to_set.freeze #: Set[Symbol]

    WRITERS = %i[attr_writer attr_accessor attr].to_set.freeze #: Set[Symbol]

    # What gives code outside of a class the value of a variable.
    READERS = %i[attr_reader attr_accessor attr].to_set.freeze #: Set[Symbol]

    # What gives it each variable, or one by a name that it computes.
    ALL_VALUES = %i[instance_variables instance_values binding].to_set.freeze #: Set[Symbol]

    # What may run its block on an object of another class.
    ELSEWHERE = %i[new class_eval module_eval instance_eval class_exec module_exec instance_exec].to_set.freeze #: Set[Symbol]

    # @rbs!
    #   type keyed = Prism::CallNode | Prism::IndexOrWriteNode | Prism::IndexAndWriteNode | Prism::IndexOperatorWriteNode

    # @rbs @names: Set[String]
    # @rbs @lists: Set[String]
    # @rbs @reads: Set[[Symbol, Integer]]
    # @rbs @given: Set[String | [Symbol, Integer]]
    # @rbs @outside: bool
    # @rbs @owners: Set[String]
    # @rbs @replaced: ^(Symbol) -> bool
    # @rbs @listed: ^(Symbol) -> bool

    # @rbs texts: Hash[String, String] -- every text of the app
    # @rbs replaced: ^(Symbol) -> bool -- whether the app may give a name of Ruby's own a method of its own, on any object
    # @rbs listed: ^(Symbol) -> bool -- the same for a hash or a list of Ruby's own, and for its class: `def [](id)` of a class of the app says nothing of a hash
    # @rbs held: ^() -> Set[String]? -- the instance variables that code writes with no such line, nil where it may be any
    #: (Hash[String, String] texts, ^(Symbol) -> bool replaced, ?listed: ^(Symbol) -> bool, ?held: ^() -> Set[String]?) -> void
    def initialize(texts, replaced, listed: replaced, held: -> { Set.new })
      @replaced = replaced
      @listed = listed
      @names = Set.new
      @lists = Set.new
      @owners = Set.new
      @reads = Set.new
      @given = Set.new
      @outside = false
      spelled = LibraryObjects.computed(texts)
      return if spelled.nil? || texts.each_value.any? { _1.b.match?(CHANGED) }

      # A constant is known by the last part of its name, on any owner.
      written = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[Prism::node?]]
      texts.each_value do |text|
        text.b.scan(/\b(?:class|module)\s+(?:::)?(?:[A-Z]\w*::)*([A-Z]\w*)/n) { |name,| @owners << name.to_s }
        next unless text.b.match?(/\b[A-Z]\w*\s*(?:\|\||&&)?=|,\s*(?:\w+::)*[A-Z]\w*\s*(?:,|=)/n)

        parsed = Trees.parse(text)
        next unless parsed.success?

        writes(parsed.value).each { |name, value| (written[name] ||= []) << value }
      end
      handed = handed_constants(texts, written.select { |_, all| all.none? { _1.is_a?(Prism::CallNode) && frozen?(_1) } }.keys.to_set)
      written = written.except(*spelled.to_a)
      @lists = written.select { |_, all| all.all? { list?(_1) } }.keys.to_set
      @names = written.select { |name, all| !handed.include?(name) && all.all? { plain?(_1) } }.keys.to_set
      @reads = reads(texts, held)
    end

    # Whether a call only looks for its first argument in such a hash.
    #: (keyed call) -> bool
    def reads?(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      return false unless call.is_a?(Prism::CallNode) && READS.include?(call.name) && call.block.nil? && !@listed.call(call.name) && !@replaced.call(:hash)
      return false unless arguments.size == (call.name == :fetch ? 2 : 1)

      hash?(call.receiver)
    end

    # Whether a write of an element, as `@users[id] ||= find(id)` is, does
    # the same with its key: the hash holds the key from then on, and no
    # line of the texts gives it back.
    #: (keyed node) -> bool
    def keeps?(node)
      return false if node.is_a?(Prism::CallNode) && node.name != :[]=

      arguments = node.arguments&.arguments || [] #: Array[Prism::node]
      return false unless node.block.nil? && arguments.size == (node.is_a?(Prism::CallNode) ? 2 : 1) && arguments.none?(Prism::SplatNode)
      return false if %i[[] []=].any?(&@listed) || @replaced.call(:hash)

      kept = node.receiver
      case kept
      when Prism::InstanceVariableReadNode then !@outside && hash?(kept) && !@given.include?([kept.name, kept.location.start_offset])
      when Prism::ConstantReadNode, Prism::ConstantPathNode then hash?(kept) && !@given.include?(kept.name.to_s)
      else false
      end
    end

    private

    #: (Prism::node? node) -> bool
    def hash?(node)
      case node
      when Prism::ConstantReadNode then @names.include?(node.name.to_s)
      when Prism::ConstantPathNode
        # A library may hold a constant of the same name.
        parent = node.parent
        @names.include?(node.name.to_s) && (parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode)) && @owners.include?(parent.name.to_s)
      when Prism::InstanceVariableReadNode then @reads.include?([node.name, node.location.start_offset])
      when Prism::HashNode then true
      when Prism::ParenthesesNode then (body = node.body).is_a?(Prism::StatementsNode) && body.body.one? && hash?(body.body.first)
      else false
      end
    end

    # Those of the constants that some text does more with than USES.
    #: (Hash[String, String] texts, Set[String] names) -> Set[String]
    def handed_constants(texts, names)
      found = Set.new #: Set[String]
      return found if names.empty?

      spelled = /\b(?:#{names.to_a.join("|")})\b/
      texts.each_value do |text|
        next unless text.dup.force_encoding(Encoding::UTF_8).scrub.match?(spelled)

        queue = [[Trees.parse(text).value]] #: Array[Array[Prism::node]]
        while (path = queue.pop)
          node = path.fetch(-1)
          if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
            name = node.name.to_s
            if names.include?(name) && !path[-2].is_a?(Prism::ConstantPathNode)
              found << name if handed?(path)
              @given << name if gives?(path)
            end
          end
          node.compact_child_nodes.each { queue << [*path, _1] }
        end
      end
      found
    end

    # Whether the hash at the end of the path may reach other code there.
    #: (Array[Prism::node] path) -> bool
    def handed?(path)
      node = path.fetch(-1)
      parent = path[-2]
      case parent
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode then !node.equal?(parent.receiver)
      when Prism::CallNode
        return true unless node.equal?(parent.receiver) && USES.include?(parent.name) && !parent.block.is_a?(Prism::BlockArgumentNode)

        SELVES.include?(parent.name) && given?(path[0...-1] || [])
      else given?(path)
      end
    end

    # Whether the call on the hash at the end of the path gives a key back.
    #: (Array[Prism::node] path) -> bool
    def gives?(path)
      call = path[-2]
      call.is_a?(Prism::CallNode) && path.fetch(-1).equal?(call.receiver) && (GIVES.include?(call.name) || (!call.block.nil? && !READS.include?(call.name) && call.name != :each_value) ||
                                                                                                    (%i[any? count].include?(call.name) && !call.arguments.nil?))
    end

    # Whether the value at the end of the path goes on to anything.
    #: (Array[Prism::node] path) -> bool
    def given?(path)
      node = path.fetch(-1)
      above = path[0...-1] || []
      case (parent = above.last)
      when Prism::StatementsNode then node.equal?(parent.body.last) && given?(above)
      when Prism::IfNode, Prism::UnlessNode then !node.equal?(parent.predicate) && given?(above)
      when Prism::ElseNode, Prism::BeginNode, Prism::RescueNode then given?(above)
      when Prism::DefNode then parent.name != :initialize
      when Prism::ClassNode, Prism::ModuleNode, Prism::ProgramNode, Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode then false
      else true
      end
    end

    # The reads of an instance variable that holds such a hash, each by its name
    # and where it starts, which has to be so in every text that reads the name
    # there. The variable is one of a class that takes nothing from another
    # and gives nothing to one, so its objects run the lines of its own
    # statements alone. A line that may run on an object of any class, as one of
    # a module does, counts on each of them.
    #: (Hash[String, String] texts, ^() -> Set[String]? held) -> Set[[Symbol, Integer]]
    def reads(texts, held)
      trees = [] #: Array[Prism::node]
      loose = Set.new #: Set[Symbol]
      texts.each_value do |text|
        next unless text.b.match?(/@|\b(?:class|include|prepend|extend|attr\w*|binding|\w*eval|instance_va\w+)\b/n)

        parsed = Trees.parse(text)
        next trees << parsed.value if parsed.success?

        # A text that Prism does not read may write each name it holds.
        text.b.scan(/(?<!@)@[a-z_]\w*/in) { loose << $~.to_s.to_sym }
      end
      classes = Set.new #: Set[String]
      shared = Set.new #: Set[String]
      trees.each { shared(_1, classes, shared) }
      writes = Hash.new { |hash, key| hash[key] = [] } #: Hash[[String, Symbol], Array[bool]]
      reads = Hash.new { |hash, key| hash[key] = [] } #: Hash[[Symbol, Integer], Array[String?]]
      giving = Set.new #: Set[Symbol]
      return Set.new unless trees.all? { stored(_1, classes, writes, reads, loose, shared, giving) }

      held_so = writes.select { |(owner, name), all| all.all? && !shared.include?(owner) && !loose.include?(name) }.keys.to_set
      return Set.new if held_so.empty? || (others = held.call).nil?

      by_name = named_outside(trees)
      @outside = by_name.nil?
      giving.merge(by_name || [])
      # The place of a read names no class, so the variables of one name count
      # as one where a line gives a key back.
      found = reads.select { |(name, _), owners| !others.include?(name.to_s) && owners.all? { |owner| owner && held_so.include?([owner, name]) } }.keys.to_set
      @given.merge(found.select { |name, _| giving.include?(name) })
      found
    end

    # The variables that a text names in another way than a line that reads
    # one, as `attr_reader :rates`, `delegate :each_key, to: :@rates`, and
    # `eval("@rates")` do. Nil where it may name any.
    #: (Array[Prism::node] trees) -> Set[Symbol]?
    def named_outside(trees)
      names = Set.new #: Set[Symbol]
      queue = trees.dup
      while (node = queue.pop)
        case node
        when Prism::SymbolNode, Prism::StringNode
          spelled = node.unescaped.b
          return nil if spelled == "instance_variable_get" || ALL_VALUES.include?(spelled.to_sym)

          spelled.scan(/@[a-z_]\w*/in) { names << $~.to_s.to_sym }
        when Prism::CallNode
          return nil if ALL_VALUES.include?(node.name)

          given = node.arguments&.arguments || [] #: Array[Prism::node]
          words = given.map { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) ? _1.unescaped : nil }
          return nil if (node.name == :instance_variable_get || ClosedWorld::STRING_EVALS.include?(node.name)) && !given.empty? && words.first.nil?

          if READERS.include?(node.name)
            return nil if words.include?(nil)

            names.merge(words.compact.map { :"@#{_1}" })
          end
        end
        queue.concat(node.compact_child_nodes)
      end
      names
    end

    # Adds the last part of the name of each class, and of each one that takes
    # something from another or gives something to one.
    #: (Prism::node tree, Set[String] classes, Set[String] shared) -> void
    def shared(tree, classes, shared)
      queue = [tree]
      while (node = queue.pop)
        case node
        when Prism::ClassNode
          classes << node.name.to_s
          above = node.superclass
          shared << node.name.to_s unless above.nil? && alone?(node.body)
          shared << above.name.to_s if above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)
        when Prism::CallNode
          receiver = node.receiver
          shared << receiver.name.to_s if MIXERS.include?(node.name) && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode))
          # `Class.new(Cart)` makes a class below, which another name opens.
          (node.arguments&.arguments || []).each { shared << _1.name.to_s if _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) } if node.name == :new
        end
        queue.concat(node.compact_child_nodes)
      end
    end

    # Adds what each line does with an instance variable, by the class it
    # stands in, and to loose what it writes on an object of a class that it
    # does not show, and each one that it hands on. False where a writer hides its name there.
    #: (Prism::node tree, Set[String] classes, Hash[[String, Symbol], Array[bool]] writes, Hash[[Symbol, Integer], Array[String?]] reads, Set[Symbol] loose, Set[String] shared, Set[Symbol] giving) -> bool
    def stored(tree, classes, writes, reads, loose, shared, giving)
      queue = [[[tree], nil]] #: Array[[Array[Prism::node], String?]]
      while (path, owner = queue.pop)
        node = path.fetch(-1)
        case node
        when Prism::InstanceVariableReadNode
          (reads[[node.name, node.location.start_offset]] ||= []) << owner
          giving << node.name if gives?(path)
          (owner ? (writes[[owner, node.name]] ||= []) << false : loose << node.name) if handed?(path)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          plain = (node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode)) && made?(node.value) && !given?(path)
          owner ? (writes[[owner, node.name]] ||= []) << plain : loose << node.name
        when Prism::ClassNode
          above = node.superclass
          known = above.nil? || ((above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)) && classes.include?(above.name.to_s))
          owner = known ? node.name.to_s : nil
        when Prism::ModuleNode then owner = nil
        # Its lines run on an object that may be of any class.
        when Prism::DefNode then owner = nil unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when Prism::SingletonClassNode then owner = nil unless node.expression.is_a?(Prism::SelfNode)
        when Prism::CallNode
          owner = nil if node.block.is_a?(Prism::BlockNode) && ELSEWHERE.include?(node.name)
          return false unless !WRITERS.include?(node.name) || written_by(node, owner, writes, loose, shared)
        end
        node.compact_child_nodes.each { queue << [[*path, _1], owner] }
      end
      true
    end

    # Adds the variables of a line such as `attr_accessor :name`, whose value
    # is what the writer is called with. False where no text shows the class,
    # and the line does not name them.
    #: (Prism::CallNode call, String? owner, Hash[[String, Symbol], Array[bool]] writes, Set[Symbol] loose, Set[String] shared) -> bool
    def written_by(call, owner, writes, loose, shared)
      names = (call.arguments&.arguments || []).map { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) ? :"@#{_1.unescaped}" : nil }
      return false if names.include?(nil) && owner.nil?

      shared << owner if owner && names.include?(nil)
      names.compact.each { |name| owner ? (writes[[owner, name]] ||= []) << false : loose << name }
      true
    end

    # Whether the body of a class mixes nothing in.
    #: (Prism::node? body) -> bool
    def alone?(body) = !body.is_a?(Prism::StatementsNode) || body.body.none? { _1.is_a?(Prism::CallNode) && MIXERS.include?(_1.name) && !_1.arguments&.arguments&.all?(Prism::SelfNode) }

    # A hash written out, `Hash.new` with no block, or one that a list is made to.
    #: (Prism::node node) -> bool
    def made?(node)
      return plain?(node) unless node.is_a?(Prism::CallNode) && !frozen?(node)
      return MADE.include?(node.name) && !node.receiver.nil? && !@replaced.call(node.name) unless node.name == :new

      receiver = node.receiver
      receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :Hash && !@owners.include?("Hash") && !@listed.call(:new) && node.block.nil?
    end

    # Each constant that a text writes, with its value where that is one node.
    #: (Prism::node node) -> Array[[String, Prism::node?]]
    def writes(node)
      found = [] #: Array[[String, Prism::node?]]
      queue = [node]
      while (each = queue.pop)
        case each
        when Prism::ConstantWriteNode then found << [each.name.to_s, each.value]
        when Prism::ConstantPathWriteNode then found << [each.target.name.to_s, each.value]
        when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ClassNode, Prism::ModuleNode
          found << [each.name.to_s, nil]
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          found << [each.target.name.to_s, nil]
        end
        queue.concat(each.compact_child_nodes)
      end
      found
    end

    # A hash that is written out, or one that a list written out is made to.
    #: (Prism::node? node) -> bool
    def plain?(node)
      return node.elements.all? { _1.is_a?(Prism::AssocNode) } if node.is_a?(Prism::HashNode)
      return false unless node.is_a?(Prism::CallNode)

      frozen?(node) ? plain?(node.receiver) : MADE.include?(node.name) && !@listed.call(node.name) && list?(node.receiver)
    end

    # A list that is written out, or a constant that every text writes as one.
    #: (Prism::node? node) -> bool
    def list?(node)
      case node
      when Prism::ArrayNode then true
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @lists.include?(node.name.to_s)
      when Prism::CallNode then frozen?(node) && list?(node.receiver)
      else false
      end
    end

    #: (Prism::CallNode node) -> bool
    def frozen?(node) = node.name == :freeze && node.arguments.nil? && !@listed.call(:freeze)
  end
end
