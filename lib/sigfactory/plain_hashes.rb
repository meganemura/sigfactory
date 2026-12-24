# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "library_objects"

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

    # What gives a class the methods of a module.
    MIXERS = %i[include prepend extend].to_set.freeze #: Set[Symbol]

    WRITERS = %i[attr_writer attr_accessor attr].to_set.freeze #: Set[Symbol]

    # What may run its block on an object of another class.
    ELSEWHERE = %i[new class_eval module_eval instance_eval class_exec module_exec instance_exec].to_set.freeze #: Set[Symbol]

    # @rbs @names: Set[String]
    # @rbs @lists: Set[String]
    # @rbs @reads: Set[[Symbol, Integer]]
    # @rbs @owners: Set[String]
    # @rbs @replaced: ^(Symbol) -> bool

    # @rbs texts: Hash[String, String] -- every text of the app
    # @rbs replaced: ^(Symbol) -> bool -- whether the app may give a name of Ruby's own a method of its own
    # @rbs held: ^() -> Set[String]? -- the instance variables that code writes with no such line, nil where it may be any
    #: (Hash[String, String] texts, ^(Symbol) -> bool replaced, ?held: ^() -> Set[String]?) -> void
    def initialize(texts, replaced, held: -> { Set.new })
      @replaced = replaced
      @names = Set.new
      @lists = Set.new
      @owners = Set.new
      @reads = Set.new
      spelled = LibraryObjects.computed(texts)
      return if spelled.nil? || texts.each_value.any? { _1.b.match?(CHANGED) }

      # A constant is known by the last part of its name, on any owner.
      written = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[Prism::node?]]
      texts.each_value do |text|
        text.b.scan(/\b(?:class|module)\s+(?:::)?(?:[A-Z]\w*::)*([A-Z]\w*)/n) { |name,| @owners << name.to_s }
        next unless text.b.match?(/\b[A-Z]\w*\s*(?:\|\||&&)?=|,\s*(?:\w+::)*[A-Z]\w*\s*(?:,|=)/n)

        parsed = Prism.parse(text)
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
    #: (Prism::CallNode call) -> bool
    def reads?(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      return false unless READS.include?(call.name) && call.block.nil? && !@replaced.call(call.name) && !@replaced.call(:hash)
      return false unless arguments.size == (call.name == :fetch ? 2 : 1)

      hash?(call.receiver)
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

        queue = [[Prism.parse(text).value]] #: Array[Array[Prism::node]]
        while (path = queue.pop)
          node = path.fetch(-1)
          if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
            name = node.name.to_s
            found << name if names.include?(name) && !(path[-2].is_a?(Prism::ConstantPathNode)) && handed?(path)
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
        next unless text.b.match?(/@|\b(?:class|include|prepend|extend|attr\w*)\b/n)

        parsed = Prism.parse(text)
        next trees << parsed.value if parsed.success?

        # A text that Prism does not read may write each name it holds.
        text.b.scan(/(?<!@)@[a-z_]\w*/in) { loose << $~.to_s.to_sym }
      end
      classes = Set.new #: Set[String]
      shared = Set.new #: Set[String]
      trees.each { shared(_1, classes, shared) }
      writes = Hash.new { |hash, key| hash[key] = [] } #: Hash[[String, Symbol], Array[bool]]
      reads = Hash.new { |hash, key| hash[key] = [] } #: Hash[[Symbol, Integer], Array[String?]]
      return Set.new unless trees.all? { stored(_1, classes, writes, reads, loose, shared) }

      held_so = writes.select { |(owner, name), all| all.all? && !shared.include?(owner) && !loose.include?(name) }.keys.to_set
      return Set.new if held_so.empty? || (others = held.call).nil?

      reads.select { |(name, _), owners| !others.include?(name.to_s) && owners.all? { |owner| owner && held_so.include?([owner, name]) } }.keys.to_set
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
    #: (Prism::node tree, Set[String] classes, Hash[[String, Symbol], Array[bool]] writes, Hash[[Symbol, Integer], Array[String?]] reads, Set[Symbol] loose, Set[String] shared) -> bool
    def stored(tree, classes, writes, reads, loose, shared)
      queue = [[[tree], nil]] #: Array[[Array[Prism::node], String?]]
      while (path, owner = queue.pop)
        node = path.fetch(-1)
        case node
        when Prism::InstanceVariableReadNode
          (reads[[node.name, node.location.start_offset]] ||= []) << owner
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
      receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :Hash && !@owners.include?("Hash") && !@replaced.call(:new) && node.block.nil?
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

      frozen?(node) ? plain?(node.receiver) : MADE.include?(node.name) && !@replaced.call(node.name) && list?(node.receiver)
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
    def frozen?(node) = node.name == :freeze && node.arguments.nil? && !@replaced.call(:freeze)
  end
end
