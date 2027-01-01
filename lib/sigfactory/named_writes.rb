# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Says which variables a method of the project may write, itself or through
  # the methods it calls, and which ones a reader reads, both by name. `check`
  # asks it whether a call between a test of a reader and its next read can
  # change what the reader gives: `log("sent")` writes nothing that `note`
  # reads, and `drop`, whose body is `@note = nil`, does.
  #
  # A variable stands as it is written (`@note`, `@@count`, `$out`, `LIST`),
  # and what it holds stands with a `~` after it: `@lines.clear` writes
  # `@lines~`, which `def last = @lines.last` reads and `def lines = @lines`
  # does not. `~` alone is what an argument holds, and `*` is anything. An
  # attribute whose writer no text defines, as a column's, is `.note`:
  # `self.note = nil`, `update!(note: nil)`, and `self[:note] = nil` write it,
  # and `save!` writes what the callbacks that the texts name do.
  #
  # Methods go by their name alone, on whatever class defines them, but where
  # the checker says that a call reached a library. So a write that belongs to
  # another class of the project can count, and one that the text hides (a
  # library that calls back, a name that comes from data) does not: a finding
  # needs a reason, and no type stands on what this says.
  #
  # Pure: the texts and the checker's calls by place in, the names out. It
  # knows Prism and nothing of the checker or files.
  class NamedWrites
    # What a library's method may change of its receiver, by a name that ends
    # in neither `!` nor `=`.
    IN_PLACE = %i[<< concat prepend replace insert clear setbyte append_as_bytes shift pop delete delete_at delete_if keep_if push append unshift store update add
                  compare_by_identity rehash default_proc= []=].to_set.freeze #: Set[Symbol]

    # The calls that run the method their first argument names, or a text.
    SENDS = %i[send public_send __send__ method public_method instance_method].to_set.freeze #: Set[Symbol]
    EVALS = %i[instance_eval class_eval module_eval eval instance_exec class_exec module_exec].to_set.freeze #: Set[Symbol]
    SETS = %i[instance_variable_set remove_instance_variable class_variable_set remove_class_variable].to_set.freeze #: Set[Symbol]

    DEFINERS = %i[alias_method define_method].freeze #: Array[Symbol]

    # Active Record's writers of the attributes that their keywords, or their
    # first argument, name, and what saves a row, which runs the callbacks.
    ASSIGNS = %i[assign_attributes attributes= update update! update_columns update_attribute update_attribute! update_column write_attribute
                 toggle toggle! increment increment! decrement decrement!].to_set.freeze #: Set[Symbol]
    SAVES = %i[save save! update update! update_attribute update_attribute! toggle! touch valid? invalid? validate validate! destroy destroy!].to_set.freeze #: Set[Symbol]
    # What reads the row again, or takes back what was assigned.
    READS_AGAIN = %i[reload restore_attributes rollback! clear_attribute_changes].to_set.freeze #: Set[Symbol]
    CALLBACK = /\A(?:before|after|around)_(?:validation|save|create|update|destroy|commit|rollback|touch|(?:create|update|save|destroy)_commit)\z|\Avalidate\z/ #: Regexp
    # The name that every callback of the texts goes by.
    CALLBACKS = :"(callbacks)" #: Symbol

    # A validation does not run the save callbacks. A save from a
    # validation reaches those through the call, as any save does.
    VALIDATIONS = :"(validations)" #: Symbol
    CHECKS = %i[valid? invalid? validate validate!].freeze #: Array[Symbol]

    ANYTHING = "*" #: String
    HELD = "~" #: String

    # What one name's defs do: the variables they write and read, and the
    # methods they call.
    Body = Data.define(
      :writes, #: Set[String]
      :reads, #: Set[String]
      :calls #: Set[Symbol]
    )

    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs @bodies: Hash[Symbol, Array[Body]]
    # @rbs @owned: Set[String]
    # @rbs @names: Set[Symbol]
    # @rbs @writes: Hash[Symbol, Set[String]]
    # @rbs @reads: Hash[Symbol, Set[String]]

    # @rbs texts: Hash[String, String]
    # @rbs calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    #: (Hash[String, String], Hash[[String, Integer, String], Array[Parameters::Call]]) -> void
    def initialize(texts, calls)
      @calls = calls
      @bodies = {}
      @owned = Set.new
      @names = Set[CALLBACKS, VALIDATIONS]
      add(CALLBACKS, Body.new(writes: Set.new, reads: Set.new, calls: Set[VALIDATIONS]))
      @writes = {}
      @reads = {}
      roots = texts.to_h { |path, text| [path, Trees.parse(text).value] } #: Hash[String, Prism::Node]
      roots.each_value { declare(_1, []) }
      roots.each { |path, root| gather(root, path) }
    end

    # Whether a def, or a reader or writer that Ruby makes, has the name.
    #: (Symbol) -> bool
    def defines?(name) = @names.include?(name)

    # Whether the declaration is of a method that a text defines.
    #: (String) -> bool
    def own?(declaration) = @owned.include?(declaration)

    # Whether the call assigns attributes or saves the row, which writes what
    # it names and what the callbacks do.
    #: (Prism::CallNode) -> bool
    def saves?(node) = ASSIGNS.include?(node.name) || SAVES.include?(node.name)

    # The variables that a call of the name may write.
    #: (Symbol) -> Set[String]
    def writes(name) = @writes[name] ||= settled(reach(name, &:writes))

    # The variables that a call of the name reads.
    #: (Symbol) -> Set[String]
    def reads(name) = @reads[name] ||= reach(name, &:reads)

    # What a node of a def writes by itself, without the nodes in it. local
    # gives what a local of the def holds.
    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs locals: Hash[Symbol, Set[String]]
    #: (Prism::Node, String, ?Hash[Symbol, Set[String]]) -> Set[String]
    def written(node, path, locals = {})
      found = settled(own_writes(node, path, locals, direct: true))
      called(node, path).each { found |= given(node, writes(_1), locals) }
      found
    end

    private

    # What a reader of the project holds is named after the reader (held)
    # until every def is read.
    # @rbs written: Set[String]
    #: (Set[String]) -> Set[String]
    def settled(written)
      readers, others = written.partition { _1.end_with?("()") }
      readers.reduce(others.to_set) { |all, reader| all | reads(reader.delete_suffix("()").to_sym).reject { _1.end_with?(HELD) }.map { "#{_1}#{HELD}" } }
    end

    # The defs a node may call, by name: none where the checker says that the
    # call reached a library.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> Array[Symbol]
    def called(node, path)
      names = case node
              when Prism::CallNode then run_by(node)
              when Prism::CallTargetNode then [node.name]
              when Prism::CallOperatorWriteNode, Prism::CallAndWriteNode then [node.read_name, node.write_name]
              when Prism::CallOrWriteNode then [node.read_name]
              when Prism::IndexTargetNode then [:[]=]
              when Prism::IndexOperatorWriteNode, Prism::IndexAndWriteNode, Prism::IndexOrWriteNode then %i[[] []=]
              else [] #: Array[Symbol]
              end
      names.select { defines?(_1) && !library?(node, _1, path) }
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Symbol]
    def sent(node)
      first = node.arguments&.arguments&.first
      # Bytes that are no text name no method.
      SENDS.include?(node.name) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped.valid_encoding? ? [first.unescaped.to_sym] : []
    end

    # The names of the defs that a call may run: its own, the one it sends, the
    # writers of the attributes it names, and the callbacks where it saves.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Symbol]
    def run_by(node)
      names = [node.name, *sent(node), *assigned(node).keys.map { :"#{_1}=" }] #: Array[Symbol]
      names << (CHECKS.include?(node.name) ? VALIDATIONS : CALLBACKS) if SAVES.include?(node.name)
      names
    end

    # Whether the call reached methods of a library alone.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs path: String
    #: (Prism::Node, Symbol, String) -> bool
    def library?(node, name, path)
      reached = @calls.fetch([path, node.location.start_line, name.to_s], []).flat_map(&:reached)
      !reached.empty? && reached.none? { @owned.include?(_1) }
    end

    # What a call of a def writes where it is called: what an argument holds
    # is what the call hands over.
    # @rbs node: Prism::Node
    # @rbs written: Set[String]
    # @rbs locals: Hash[Symbol, Set[String]]
    #: (Prism::Node, Set[String], Hash[Symbol, Set[String]]) -> Set[String]
    def given(node, written, locals)
      return written unless written.include?(HELD)

      arguments = node.is_a?(Prism::CallNode) ? node.arguments&.arguments || [] : [] #: Array[Prism::Node]
      arguments.reduce(written - [HELD]) { |all, argument| all | held(argument, locals) }
    end

    # What a node writes with no method of the project.
    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs locals: Hash[Symbol, Set[String]]
    # @rbs direct: bool -- whether the caller asks about the node itself, and not about a def that holds it
    #: (Prism::Node, String, Hash[Symbol, Set[String]], ?direct: bool) -> Set[String]
    def own_writes(node, path, locals, direct: false)
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode,
           Prism::ClassVariableWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::ClassVariableAndWriteNode, Prism::ClassVariableTargetNode,
           Prism::GlobalVariableWriteNode, Prism::GlobalVariableOperatorWriteNode, Prism::GlobalVariableAndWriteNode, Prism::GlobalVariableTargetNode,
           Prism::ConstantWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode
        # A text or a number is a new value, and not nil.
        NamedWrites.given?(node) ? Set["#{node.name}#{HELD}"] : Set[node.name.to_s, "#{node.name}#{HELD}"]
      when Prism::CallTargetNode, Prism::CallOperatorWriteNode, Prism::CallAndWriteNode
        name = node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name
        reaches?(node.receiver, locals, direct) ? Set[".#{name.to_s.delete_suffix("=")}"] : Set.new
      when Prism::IndexTargetNode, Prism::IndexOperatorWriteNode, Prism::IndexAndWriteNode then held(node.receiver, locals)
      when Prism::CallNode
        if SETS.include?(node.name)
          first = node.arguments&.arguments&.first
          return first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? Set[first.unescaped, "#{first.unescaped}#{HELD}"] : Set[ANYTHING]
        end
        return Set[ANYTHING] if SENDS.include?(node.name) && sent(node).empty? && node.arguments
        return Set[ANYTHING] if EVALS.include?(node.name) && !node.block && node.arguments
        if reaches?(node.receiver, locals, direct)
          return Set[ANYTHING] if READS_AGAIN.include?(node.name) && node.arguments.nil?

          named = assigned(node)
          return Set[ANYTHING] if named.empty? && ASSIGNS.include?(node.name) && node.arguments
          return named.filter_map { |name, value| ".#{name}" unless NamedWrites.literal?(value) }.to_set unless named.empty?
        end
        return held(node.receiver, locals) if changes_receiver?(node) && called(node, path).empty?

        Set.new
      else Set.new
      end
    end

    # Whether an attribute written on the receiver may be the object's own:
    # on self, on an argument, or on any receiver of a node that the caller
    # asks about. In a def, `customer.note = nil` is the customer's note.
    # @rbs receiver: Prism::Node?
    # @rbs locals: Hash[Symbol, Set[String]]
    # @rbs direct: bool
    #: (Prism::Node?, Hash[Symbol, Set[String]], bool) -> bool
    def reaches?(receiver, locals, direct)
      direct || receiver.nil? || receiver.is_a?(Prism::SelfNode) || (receiver.is_a?(Prism::LocalVariableReadNode) && locals.fetch(receiver.name, Set.new).include?(HELD))
    end

    # The attributes that a call of a writer names, each with its new value.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Hash[String, Prism::Node?]
    def assigned(node)
      given = node.arguments&.arguments || []
      first = given.first
      found = {} #: Hash[String, Prism::Node?]
      if node.attribute_write? && node.name != :[]= then found[node.name.to_s.delete_suffix("=")] = first
      elsif node.name == :[]= || ASSIGNS.include?(node.name)
        case first
        when Prism::SymbolNode, Prism::StringNode then found[first.unescaped] = given[1]
        when Prism::KeywordHashNode, Prism::HashNode
          first.elements.each do |each|
            key = each.key if each.is_a?(Prism::AssocNode)
            # A key that the text does not give may be any.
            return {} unless each.is_a?(Prism::AssocNode) && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))

            found[key.unescaped] = each.value
          end
        end
      end
      found
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def changes_receiver?(node)
      IN_PLACE.include?(node.name) || (node.name.end_with?("!") && node.name != :!)
    end

    # What a value holds, as a write of it says: a variable, a reader of the
    # project, or a local that holds one. A new object is no one else's.
    # @rbs node: Prism::Node?
    # @rbs locals: Hash[Symbol, Set[String]]
    #: (Prism::Node?, Hash[Symbol, Set[String]]) -> Set[String]
    def held(node, locals)
      case node
      when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode, Prism::ConstantReadNode then Set["#{node.name}#{HELD}"]
      when Prism::ConstantPathNode then Set["#{node.name}#{HELD}"]
      when Prism::LocalVariableReadNode then locals.fetch(node.name, Set.new)
      when Prism::ParenthesesNode then held(node.body.is_a?(Prism::StatementsNode) ? node.body.body.last : nil, locals)
      when Prism::CallNode
        own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        own && defines?(node.name) ? Set["#{node.name}()"] : held(node.receiver, locals)
      else Set.new
      end
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> void
    def declare(node, nesting)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = nesting + [node.constant_path.slice.delete_prefix("::")]
        node.compact_child_nodes.each { declare(_1, inner) }
        return
      when Prism::DefNode then own(node.name, nesting)
      when Prism::AliasMethodNode then own(node.new_name.unescaped.to_sym, nesting) if node.new_name.is_a?(Prism::SymbolNode)
      when Prism::CallNode
        made(node).each { |name, _| own(name, nesting) }
        first = node.arguments&.arguments&.first
        own(first.unescaped.to_sym, nesting) if DEFINERS.include?(node.name) && first.is_a?(Prism::SymbolNode)
      end
      node.compact_child_nodes.each { declare(_1, nesting) }
    end

    # @rbs name: Symbol
    # @rbs nesting: Array[String]
    #: (Symbol, Array[String]) -> void
    def own(name, nesting)
      @names << name
      @owned << "::#{nesting.join("::")}##{name}" << "::#{nesting.join("::")}.#{name}"
    end

    # The methods that Ruby makes from the call, each with the name it stands
    # for: a variable, or the method an alias gives another name.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[[Symbol, String]]
    def made(node)
      return [] unless node.receiver.nil?

      names = (node.arguments&.arguments || []).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }.select(&:valid_encoding?)
      case node.name
      when :attr_reader, :attr then readers = true
      when :attr_writer then writers = true
      when :attr_accessor then readers = writers = true
      end
      found = [] #: Array[[Symbol, String]]
      names.each do |each|
        found << [each.to_sym, "@#{each}"] if readers
        found << [:"#{each}=", "@#{each}"] if writers
      end
      found
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> void
    def gather(node, path)
      case node
      when Prism::DefNode then add(node.name, body(node, path))
      when Prism::AliasMethodNode
        names = [node.new_name, node.old_name].filter_map { _1.unescaped.to_sym if _1.is_a?(Prism::SymbolNode) }
        add(names.fetch(0), Body.new(writes: Set.new, reads: Set.new, calls: Set[names.fetch(1)])) if names.size == 2
      when Prism::CallNode
        made(node).each do |name, variable|
          writer = name.end_with?("=")
          add(name, Body.new(writes: writer ? Set[variable, "#{variable}#{HELD}"] : Set.new, reads: writer ? Set.new : Set[variable], calls: Set.new))
        end
        given = node.arguments&.arguments || []
        if node.receiver.nil? && CALLBACK.match?(node.name.to_s)
          group = node.name == :validate || node.name.to_s.end_with?("_validation") ? VALIDATIONS : CALLBACKS
          add(group, Body.new(writes: Set.new, reads: Set.new, calls: given.filter_map { _1.unescaped.to_sym if _1.is_a?(Prism::SymbolNode) }.to_set))
          [node.block, *given].each { |each| add(group, body(each, path)) if each.is_a?(Prism::BlockNode) || each.is_a?(Prism::LambdaNode) }
        elsif node.receiver.nil? && node.name == :normalizes
          names = given.filter_map { ".#{_1.unescaped}" if _1.is_a?(Prism::SymbolNode) }
          add(VALIDATIONS, Body.new(writes: names.to_set, reads: Set.new, calls: Set.new))
        end
        if DEFINERS.include?(node.name) && (first = given.first).is_a?(Prism::SymbolNode)
          second = given[1]
          if second.is_a?(Prism::SymbolNode) then add(first.unescaped.to_sym, Body.new(writes: Set.new, reads: Set.new, calls: Set[second.unescaped.to_sym]))
          elsif node.block.is_a?(Prism::BlockNode) then add(first.unescaped.to_sym, body(node.block, path))
          end
        end
      end
      node.compact_child_nodes.each { gather(_1, path) }
    end

    # @rbs name: Symbol
    # @rbs body: Body
    #: (Symbol, Body) -> void
    def add(name, body)
      (@bodies[name] ||= []) << body
    end

    # @rbs node: Prism::DefNode | Prism::BlockNode | Prism::LambdaNode
    # @rbs path: String
    #: (Prism::DefNode | Prism::BlockNode | Prism::LambdaNode, String) -> Body
    def body(node, path)
      nodes = [node.body].compact #: Array[Prism::Node]
      nodes.each { |each| nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::DefNode) }
      locals = NamedWrites.locals(node, nodes)
      fresh = NamedWrites.fresh(nodes)
      writes = Set.new #: Set[String]
      reads = Set.new #: Set[String]
      calls = Set.new #: Set[Symbol]
      nodes.each do |each|
        # What the methods called write joins later (reach).
        writes |= own_writes(each, path, locals)
        calls.merge(candidates(each, path)) unless (on = NamedWrites.receiver(each)).is_a?(Prism::LocalVariableReadNode) && fresh.include?(on.name)
        reads.merge(read(each))
      end
      only = node.body
      only = only.body.first if only.is_a?(Prism::StatementsNode) && only.body.one?
      reads |= reads.map { "#{_1}#{HELD}" } unless only.is_a?(Prism::InstanceVariableReadNode)
      Body.new(writes: writes, reads: reads, calls: calls)
    end

    # The names of any call in a def but one that reached a library. A write
    # of a new object's own (`one = Item.new; one.note = 1`) is no one else's.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> Array[Symbol]
    def candidates(node, path)
      names = case node
              when Prism::CallNode then run_by(node)
              when Prism::CallTargetNode then [node.name]
              when Prism::CallOperatorWriteNode, Prism::CallAndWriteNode then [node.read_name, node.write_name]
              when Prism::CallOrWriteNode then [node.read_name]
              when Prism::IndexTargetNode then [:[]=]
              when Prism::IndexOperatorWriteNode, Prism::IndexAndWriteNode, Prism::IndexOrWriteNode then %i[[] []=]
              else [] #: Array[Symbol]
              end
      names.reject { library?(node, _1, path) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def read(node)
      case node
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::ClassVariableReadNode, Prism::ClassVariableOrWriteNode,
           Prism::GlobalVariableReadNode, Prism::GlobalVariableOrWriteNode, Prism::ConstantReadNode, Prism::ConstantPathNode then [node.name.to_s]
      else []
      end
    end

    # What the bodies of a name hold, with those of each name they call.
    # @rbs name: Symbol
    # @rbs &part: (Body) -> Set[String]
    #: (Symbol) { (Body) -> Set[String] } -> Set[String]
    def reach(name, &part)
      seen = Set[name] #: Set[Symbol]
      pending = [name] #: Array[Symbol]
      found = Set.new #: Set[String]
      pending.each do |each|
        (@bodies[each] || []).each do |body|
          found.merge(yield(body))
          body.calls.each { pending << _1 if seen.add?(_1) }
        end
      end
      found
    end

    # Whether a write gives a value that is not nil for sure.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.given?(node)
      case node
      when Prism::InstanceVariableWriteNode, Prism::ClassVariableWriteNode, Prism::GlobalVariableWriteNode then literal?(node.value)
      else false
      end
    end

    LITERALS = [Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::ArrayNode, Prism::HashNode,
                Prism::SelfNode].freeze #: Array[singleton(Prism::Node)]

    #: (Prism::Node?) -> bool
    def self.literal?(value) = LITERALS.include?(value.class)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def self.receiver(node)
      case node
      when Prism::CallNode, Prism::CallTargetNode, Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode,
           Prism::IndexTargetNode, Prism::IndexOperatorWriteNode, Prism::IndexAndWriteNode, Prism::IndexOrWriteNode then node.receiver
      end
    end

    # The locals that only ever hold an object the def made.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[Symbol]
    def self.fresh(nodes)
      made = Set.new #: Set[Symbol]
      other = Set.new #: Set[Symbol]
      nodes.each do |node|
        next unless node.is_a?(Prism::LocalVariableWriteNode)

        value = node.value
        (value.is_a?(Prism::CallNode) && value.name == :new ? made : other) << node.name
      end
      made - other
    end

    # What the locals of a def hold of the variables, as far as the text of
    # their writes says: `lines = @lines` holds what @lines does, and an
    # argument what the caller hands over.
    # @rbs node: Prism::Node
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> Hash[Symbol, Set[String]]
    def self.locals(node, nodes)
      found = Hash.new { |hash, name| hash[name] = Set.new } #: Hash[Symbol, Set[String]]
      parameters = node.parameters if node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
      parameters = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode)
      if parameters.is_a?(Prism::ParametersNode)
        [*parameters.requireds, *parameters.optionals, *parameters.keywords].each { |each| found[each.name] << HELD unless each.is_a?(Prism::MultiTargetNode) }
      end
      nodes.each do |each|
        next unless each.is_a?(Prism::LocalVariableWriteNode)

        value = each.value
        case value
        when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode, Prism::ConstantReadNode then found[each.name] << "#{value.name}#{HELD}"
        when Prism::LocalVariableReadNode then found[each.name].merge(found[value.name].to_a)
        end
      end
      found
    end
  end
end
