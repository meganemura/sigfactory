# frozen_string_literal: true
# rbs_inline: enabled

require_relative "literal"
require_relative "named_writes"
require "prism"
require "set"
require_relative "diagnosis"
require_relative "parameters"
require_relative "trees"

module Sigfactory
  # Finds the reads of a record's reader that the checker took as not nil
  # because of a test, where code that runs between the test and the read
  # can change what the reader returns.
  #
  # Rails' readers of a column or of a singular association are marked
  # pure in the signatures, so after `return unless domain` the checker
  # reads `domain` as not nil. It keeps that for the rest of the def: a
  # write such as `self.domain = nil`, a reload, or any other method that
  # changes the record does not end it. This module names those reads, so
  # the narrowing never says more than the code holds.
  #
  # A read is named when the checker reached a pure reader with it, a test
  # of the same reader on the same receiver comes before it, and between
  # that test and the read there is a change of the receiver: a call on it
  # that is not known to change nothing (a writer, reload, update, or
  # save), a new value of its variable, yield, or super. A writer that the
  # caller says changes only some readers, as a column writer of Rails
  # changes its column and the belongs_to keyed by it, is a change of
  # those alone, and a method of the app is a change of what its body can
  # change (Effects), or, where that body cannot be followed to its end, of
  # what the texts show it to write (NamedWrites), as a save is of what the
  # callbacks write. When the read is inside a loop or a block that the
  # test is not in, a change anywhere in that loop or block counts, since
  # it can run before the next read. Where the read is the
  # receiver of a call, it is named only when the checker gave that call a
  # receiver without nil, which says that the test narrowed it. A record
  # that reaches a method of the app as an argument is changed by what that
  # method calls on the parameter; one that reaches a library's is not
  # followed. A block kept in a local changes what its body changes where
  # the local is read. A test written after the code it guards, as a
  # modifier is, runs before it.
  #
  # It is pure: the app's Ruby texts, the calls the checker found in them,
  # and the methods the signatures declare pure or without effect in; the
  # reads out. It knows Prism, and nothing of Steep or files.
  module ChangedReads
    # The id of the diagnostic sigfactory check prints for a read.
    ID = "Sigfactory::ChangedRead" #: String

    # The methods of a record that write the readers their keywords name.
    ASSIGNS = %i[assign_attributes attributes= update update! update_columns update_attribute update_column write_attribute []=].to_set.freeze #: Set[Symbol]

    # A read, the test that narrowed it, and the first change between them.
    Read = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :owner, #: String
      :name, #: String
      :tested, #: Integer
      :changed, #: Integer
      :change #: String
    )

    class Read
      # What sigfactory check prints for the read.
      #: () -> String
      def message
        "#{owner}##{name} can be nil here. It was checked on line #{tested}, but #{change} on line #{changed} can change it."
      end

      # The read as a diagnostic, which the shelf can hold.
      #: () -> Diagnostic
      def diagnostic
        Diagnostic.new(path: path, line: line, column: column, severity: "error", id: ID, message: message,
                       model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
      end
    end

    # The methods of Ruby and Rails that change no attribute and no
    # association of a record, by name, for the calls whose declaration
    # the checker did not reach. Kernel's own functions are here too: they
    # run no code of the record.
    READ_ONLY = %i[
      new_record? persisted? destroyed? previously_new_record? errors id changed? changes changed_attributes
      has_changes_to_save? class is_a? kind_of? instance_of? nil? present? blank? presence respond_to?
      frozen? to_s to_param inspect hash == != eql? equal? !
      raise fail format sprintf puts p print lambda proc Integer Float String Array Hash
    ].to_set.freeze #: Set[Symbol]

    # The writer a node calls with no call written: `self.a, self.b = 1, 2`,
    # `for self.a in list`, `self.a += 1`, `self.a &&= nil`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.writer(node)
      case node
      when Prism::CallTargetNode then node.name.to_s
      when Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode then node.write_name.to_s
      end
    end

    # The receiver of such a node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def self.written_on(node)
      case node
      when Prism::CallTargetNode, Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode then node.receiver
      end
    end

    # A name a reader can have.
    READER = /\A[a-z_][A-Za-z0-9_]*\z/ #: Regexp

    # The reads in the files. pure holds the declarations of the pure
    # readers, as the checker names them (`::Story::_Record#domain`),
    # read_only the declarations of the methods that change nothing, and
    # writes, for a writer that changes some readers of its receiver and
    # no other, the names of those readers by the writer's declaration
    # (`::Story#domain_id=` to `domain_id` and `domain`). keys holds the
    # columns that a writer of an association sets with it, by the
    # association's name (`domain` to `domain_id`).
    # @rbs files: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs pure: Set[String]
    # @rbs read_only: Set[String]
    #
    # A record handed on, or written by a writer whose text does not say what
    # it changes, is a change only where a write of the reader is found: the
    # checker calls such a read sound, and a finding on it needs a reason.
    # With guessed, what cannot be read is a change too, for a caller that
    # asks whether a refusal the checker gave may go.
    # @rbs writes: Hash[String, Set[String]]
    # @rbs keys: Hash[String, Set[String]]
    # @rbs guessed: bool
    # @rbs named: NamedWrites? -- what the methods of the whole app write, where files is a part of it
    #: (Hash[String, String], Array[Parameters::Call], Set[String], Set[String], ?Hash[String, Set[String]], ?keys: Hash[String, Set[String]], ?guessed: bool, ?named: NamedWrites?) -> Array[Read]
    def self.of(files, calls, pure, read_only, writes = {}, keys: {}, guessed: false, named: nil)
      by_place = places(calls)
      effects = Effects.new(files, by_place, pure, read_only, writes, keys, named || NamedWrites.new(files, by_place))
      files.sort.flat_map do |path, text|
        next [] unless calls.any? { _1.path == path && _1.reached.any? { |reached| pure.include?(reached) } }

        Code.new(path, text, by_place, pure, read_only, writes, effects, guessed:).reads
      end
    end

    # Whether one of the texts gives a method the name raise.
    # @rbs texts: Array[String]
    #: (Array[String]) -> bool
    def self.own_raise?(texts)
      texts.grep(/\braise\b/).any? do |text|
        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::DefNode then node.name == :raise
          when Prism::SymbolNode, Prism::StringNode then node.unescaped == "raise"
          else false
          end
        end
      end
    end

    # The calls by their path, line, and name.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Hash[[String, Integer, String], Array[Parameters::Call]]
    def self.places(calls)
      found = {} #: Hash[[String, Integer, String], Array[Parameters::Call]]
      calls.each { (found[[_1.path, _1.line, _1.name]] ||= []) << _1 }
      found
    end

    # What each call can change (Effects), for a caller that asks about one.
    # @rbs files: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs pure: Set[String]
    # @rbs read_only: Set[String]
    # @rbs writes: Hash[String, Set[String]]
    # @rbs keys: Hash[String, Set[String]]
    #: (Hash[String, String], Array[Parameters::Call], Set[String], Set[String], Hash[String, Set[String]], ?Hash[String, Set[String]]) -> Effects
    def self.effects(files, calls, pure, read_only, writes, keys = {})
      Effects.new(files, places(calls), pure, read_only, writes, keys)
    end

    # What a call of the app's own methods can change of its receiver,
    # read from the bodies of those methods. A body changes an instance
    # variable it writes, the readers a column writer it calls on self
    # names, and a reader of self it calls a method on that is not known
    # to change nothing; and through each method of the app it calls on
    # self, what that one changes. Anything it cannot read makes it a
    # change of everything: yield, super, self handed on as a value, a call
    # on self that the checker did not resolve or that reached a library
    # method not known to change nothing (such as send or save), and a
    # method that calls itself again. A call on anything that is not self
    # or a reader of self is not followed, as within one def. A method
    # that another class of the app defines with the same name counts too,
    # since the receiver can be an object of a subclass.
    class Effects
      # Names whose call on self runs code that sigfactory does not read.
      DYNAMIC = %i[send public_send __send__ instance_variable_set instance_eval instance_exec method tap then].to_set.freeze #: Set[Symbol]

      # @rbs @files: Hash[String, String]
      # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs @pure: Set[String]
      # @rbs @read_only: Set[String]
      # @rbs @writes: Hash[String, Set[String]]
      # @rbs @keys: Hash[String, Set[String]]
      # @rbs @declared: Hash[String, String]?
      # @rbs @owned: Hash[String, Array[[String, Prism::DefNode]]]
      # @rbs @defs: Hash[String, Array[[String, Prism::DefNode, Set[Symbol]]]]
      # @rbs @memo: Hash[[String, Integer], Set[String]?]
      # @rbs @own_raise: bool?
      # @rbs @named: NamedWrites?

      # @rbs files: Hash[String, String]
      # @rbs calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs pure: Set[String]
      # @rbs read_only: Set[String]
      # @rbs writes: Hash[String, Set[String]]
      # @rbs keys: Hash[String, Set[String]]
      # @rbs named: NamedWrites?
      #: (Hash[String, String], Hash[[String, Integer, String], Array[Parameters::Call]], Set[String], Set[String], Hash[String, Set[String]], ?Hash[String, Set[String]], ?NamedWrites?) -> void
      def initialize(files, calls, pure, read_only, writes, keys = {}, named = nil)
        @named = named
        @files = files
        @calls = calls
        @pure = pure
        @read_only = read_only
        @writes = writes
        @keys = keys
        @declared = nil
        @owned = {}
        @defs = {}
        @memo = {}
        @own_raise = nil
      end

      # What each method of the app writes, by its name, where the caller
      # gave it.
      #: () -> NamedWrites?
      def named = @named

      # The columns that key the association of the name.
      #: (String) -> Set[String]
      def keyed(name) = @keys.fetch(name, Set.new)

      # Whether a text gives a method the name raise: with a def, or in a
      # symbol or a string that a call may define it by.
      #: () -> bool
      def own_raise?
        @own_raise = ChangedReads.own_raise?(@files.values) if @own_raise.nil?
        @own_raise == true
      end

      # The readers a writer of the name changes, where the checker names no
      # call: those of every column writer of the name, and nil, anything,
      # where there is none or the app defines the writer.
      # @rbs name: String
      #: (String) -> Set[String]?
      def by_writer(name)
        index
        return if @defs.key?(name)

        found = @writes.select { |declaration, _| declaration.end_with?("##{name}") }.values
        found.reduce(:|) unless found.empty?
      end

      # The readers that a writer of the name changes for sure: those of
      # by_writer, or else the one it is named after, with the columns that
      # key an association of the name.
      # @rbs name: String
      #: (String) -> Set[String]
      def written_by(name)
        by_writer(name) || Set[name.delete_suffix("=")] | @keys.fetch(name.delete_suffix("="), Set.new)
      end

      # The readers of the object passed as the argument of the index that
      # the methods reached write, in their own text or in a method of the
      # app they hand the object or a call on it to. What cannot be read
      # adds none.
      # @rbs reached: Array[String]
      # @rbs at: Integer
      #: (Array[String], Integer) -> Set[String]
      def written(reached, at)
        index
        found = Set.new #: Set[String]
        gather_written(reached, at, found, Set.new)
        found
      end

      # What a call of the app's own methods can change of the object it
      # passes as the argument of the index, as of says it: what the method
      # calls on its parameter. A method of a library is not followed.
      # @rbs reached: Array[String]
      # @rbs at: Integer
      # @rbs seen: Array[[Prism::DefNode, Integer]]
      #: (Array[String], Integer, ?Array[[Prism::DefNode, Integer]]) -> Set[String]?
      def given(reached, at, seen = [])
        return if reached.empty?

        index
        found = Set.new #: Set[String]
        reached.each do |declaration|
          name = (@declared || {})[declaration] or next
          (@defs[name] || []).each do |path, definition, readers|
            next if seen.include?([definition, at])

            parameters = definition.parameters or next
            parameter = [*parameters.requireds, *parameters.optionals][at]
            # A splat, or one the text takes apart, holds the object in a list.
            return unless parameter.is_a?(Prism::RequiredParameterNode) || parameter.is_a?(Prism::OptionalParameterNode)

            deeper = seen.dup << [definition, at]
            return unless passed(definition.body, parameter.name, path, readers, found, deeper)
          end
        end
        found
      end

      # The paths of its receiver a call can change, each a reader (`user`,
      # `user.profile`) or an instance variable (`ivar:@cache`), when every
      # declaration the checker reached with it is a method of the app or
      # one known to change nothing or only some readers; nil when the call
      # can change anything.
      # @rbs reached: Array[String]
      #: (Array[String]) -> Set[String]?
      def of(reached)
        return if reached.empty?

        index
        found = Set.new #: Set[String]
        reached.each do |declaration|
          next if @pure.include?(declaration) || @read_only.include?(declaration)

          if (readers = @writes[declaration])
            found.merge(readers)
            next
          end
          name = (@declared || {})[declaration] or return
          (@defs[name] || []).each do |path, definition, readers|
            changed = body(path, definition, readers) or return
            found.merge(changed)
          end
        end
        found
      end

      private

      # Adds the writes of written. Without an index, the object is the
      # receiver of the call.
      # @rbs reached: Array[String]
      # @rbs at: Integer?
      # @rbs found: Set[String]
      # @rbs seen: Set[[Prism::DefNode, Integer?]]
      #: (Array[String], Integer?, Set[String], Set[[Prism::DefNode, Integer?]]) -> void
      def gather_written(reached, at, found, seen)
        reached.flat_map { @owned[_1] || [] }.each do |path, definition|
          next unless seen.add?([definition, at])

          local = nil #: Symbol?
          if at
            parameters = definition.parameters or next
            parameter = [*parameters.requireds, *parameters.optionals][at]
            next unless parameter.is_a?(Prism::RequiredParameterNode) || parameter.is_a?(Prism::OptionalParameterNode)

            local = parameter.name
          end
          # From a new value on, the local holds another object.
          other = local && definition.body&.breadth_first_search { |node| Effects.writes_local?(node, local) }
          add_written(definition.body, local, path, found, seen, other&.location&.start_offset)
        end
      end

      # @rbs node: Prism::Node?
      # @rbs local: Symbol?
      # @rbs path: String
      # @rbs found: Set[String]
      # @rbs seen: Set[[Prism::DefNode, Integer?]]
      # @rbs upto: Integer?
      #: (Prism::Node?, Symbol?, String, Set[String], Set[[Prism::DefNode, Integer?]], ?Integer?) -> void
      def add_written(node, local, path, found, seen, upto = nil)
        return if node.nil? || node.is_a?(Prism::DefNode) || (upto && node.location.start_offset >= upto)

        if (name = ChangedReads.writer(node))
          if self_path(ChangedReads.written_on(node), local) == ""
            # `a ||= b` writes only where the reader is nil already.
            written = written_by(name)
            written -= [node.read_name.to_s] if node.is_a?(Prism::CallOrWriteNode)
            found.merge(written)
          end
        elsif node.is_a?(Prism::CallNode)
          arguments = node.arguments&.arguments || []
          reached = @calls.fetch([path, node.location.start_line, node.name.to_s], []).flat_map(&:reached)
          if self_path(node.receiver, local) == ""
            if ASSIGNS.include?(node.name) then keys(arguments).each { found.merge(written_by("#{_1}=")) }
            elsif node.attribute_write? then found.merge(written_by(node.name.to_s))
            else gather_written(reached, nil, found, seen)
            end
          end
          arguments.each_with_index do |argument, at|
            same = local ? argument.is_a?(Prism::LocalVariableReadNode) && argument.name == local : argument.is_a?(Prism::SelfNode)
            gather_written(reached, at, found, seen) if same
          end
        end
        node.compact_child_nodes.each { add_written(_1, local, path, found, seen, upto) }
      end

      # Whether the node gives the local a new value.
      # @rbs node: Prism::Node
      # @rbs local: Symbol
      #: (Prism::Node, Symbol) -> bool
      def self.writes_local?(node, local)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode then node.name == local
        else false
        end
      end

      # The names that the arguments of one of ASSIGNS spell.
      # @rbs arguments: Array[Prism::Node]
      #: (Array[Prism::Node]) -> Array[String]
      def keys(arguments)
        first = arguments.first
        names = first.is_a?(Prism::KeywordHashNode) || first.is_a?(Prism::HashNode) ? first.elements.filter_map { _1.key if _1.is_a?(Prism::AssocNode) } : [first]
        names.filter_map { |name| name.unescaped if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) }
      end

      # Adds what the node and the nodes in it change of the object in the
      # local to found; false when they can change anything of it.
      # @rbs node: Prism::Node?
      # @rbs local: Symbol
      # @rbs path: String
      # @rbs readers: Set[Symbol]
      # @rbs found: Set[String]
      # @rbs seen: Array[[Prism::DefNode, Integer]]
      #: (Prism::Node?, Symbol, String, Set[Symbol], Set[String], Array[[Prism::DefNode, Integer]]) -> bool
      def passed(node, local, path, readers, found, seen)
        return true if node.nil? || node.is_a?(Prism::DefNode)
        return false if (name = ChangedReads.writer(node)) && !write(name, self_path(ChangedReads.written_on(node), local), found)

        # Kept in a variable, a list, or a keyword, the object can be changed
        # by code that does not name the local.
        held = node.is_a?(Prism::CallNode) || node.is_a?(Prism::ArgumentsNode)
        return false if !held && node.compact_child_nodes.any? { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == local }

        if node.is_a?(Prism::CallNode)
          return false unless call(node, path, readers, found, local)

          node.arguments&.arguments&.each_with_index do |argument, at|
            next unless argument.is_a?(Prism::LocalVariableReadNode) && argument.name == local
            # An object built with it may keep it.
            return false if node.name == :new

            reached = @calls.fetch([path, node.location.start_line, node.name.to_s], []).flat_map(&:reached)
            found.merge(given(reached, at, seen) || (return false))
          end
        end
        node.compact_child_nodes.all? { passed(_1, local, path, readers, found, seen) }
      end

      # Adds what a writer called on the reader path changes; false when
      # that can be anything.
      # @rbs name: String
      # @rbs on: String?
      # @rbs found: Set[String]
      #: (String, String?, Set[String]) -> bool
      def write(name, on, found)
        return true if on.nil?

        changed = on.empty? ? by_writer(name) : Set[on]
        return false unless changed

        found.merge(changed)
        true
      end

      # The app's instance methods: by declaration, as the checker names
      # it, the method's name; by name, every def of it.
      #: () -> void
      def index
        return if @declared

        declared = {} #: Hash[String, String]
        @files.each do |path, text|
          root = Trees.parse(text).value
          readers = Set.new #: Set[Symbol]
          gather_readers(root, readers)
          collect(root, [], path, readers, declared)
        end
        @declared = declared
      end

      # @rbs node: Prism::Node
      # @rbs nesting: Array[String]
      # @rbs path: String
      # @rbs readers: Set[Symbol]
      # @rbs declared: Hash[String, String]
      #: (Prism::Node, Array[String], String, Set[Symbol], Hash[String, String]) -> void
      def collect(node, nesting, path, readers, declared)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          inner = nesting + [node.constant_path.slice.delete_prefix("::")]
          node.compact_child_nodes.each { collect(_1, inner, path, readers, declared) }
          return
        when Prism::SingletonClassNode then return
        when Prism::DefNode
          return if node.receiver || nesting.empty?

          name = node.name.to_s
          declared["::#{nesting.join("::")}##{name}"] = name
          (@defs[name] ||= []) << [path, node, readers]
          (@owned["::#{nesting.join("::")}##{name}"] ||= []) << [path, node]
          return
        end
        node.compact_child_nodes.each { collect(_1, nesting, path, readers, declared) }
      end

      # The names a file gives to attr_reader or attr_accessor.
      # @rbs node: Prism::Node
      # @rbs readers: Set[Symbol]
      #: (Prism::Node, Set[Symbol]) -> void
      def gather_readers(node, readers)
        if node.is_a?(Prism::CallNode) && node.receiver.nil? && %i[attr_reader attr_accessor].include?(node.name)
          node.arguments&.arguments&.each { readers << Literal.symbol(_1.unescaped) if _1.is_a?(Prism::SymbolNode) }
        end
        node.compact_child_nodes.each { gather_readers(_1, readers) }
      end

      # What one def can change of self, or nil.
      # @rbs path: String
      # @rbs definition: Prism::DefNode
      # @rbs readers: Set[Symbol]
      #: (String, Prism::DefNode, Set[Symbol]) -> Set[String]?
      def body(path, definition, readers)
        key = [path, definition.location.start_offset] #: [String, Integer]
        # A method that reaches itself again is read as a change of
        # everything, rather than followed to a fixed point.
        return @memo[key] if @memo.key?(key)

        @memo[key] = nil
        found = Set.new #: Set[String]
        @memo[key] = walk(definition.body, definition, path, readers, found) ? found : nil
      end

      # Adds what the node and the nodes in it change to found; false when
      # they can change anything.
      # @rbs node: Prism::Node?
      # @rbs parent: Prism::Node
      # @rbs path: String
      # @rbs readers: Set[Symbol]
      # @rbs found: Set[String]
      #: (Prism::Node?, Prism::Node, String, Set[Symbol], Set[String]) -> bool
      def walk(node, parent, path, readers, found)
        return true if node.nil?

        case node
        when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then return true
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then return false
        when Prism::SelfNode
          return parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
          found << "ivar:#{node.name}"
        when Prism::CallNode
          return false unless call(node, path, readers, found)
        when Prism::CallTargetNode, Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode
          return false unless write(ChangedReads.writer(node).to_s, self_path(ChangedReads.written_on(node)), found)
          # The receiver is written on, and not handed on.
          return node.compact_child_nodes.all? { _1.is_a?(Prism::SelfNode) || walk(_1, node, path, readers, found) }
        end
        node.compact_child_nodes.all? { walk(_1, node, path, readers, found) }
      end

      # Adds what a call changes of self; false when it can change anything.
      # @rbs node: Prism::CallNode
      # @rbs path: String
      # @rbs readers: Set[Symbol]
      # @rbs found: Set[String]
      # @rbs local: Symbol?
      #: (Prism::CallNode, String, Set[Symbol], Set[String], ?Symbol?) -> bool
      def call(node, path, readers, found, local = nil)
        on = self_path(node.receiver, local) or return true
        return false if on.empty? && DYNAMIC.include?(node.name)
        return true if READ_ONLY.include?(node.name)

        reached = @calls.fetch([path, node.location.start_line, node.name.to_s], []).flat_map(&:reached)
        return true if !reached.empty? && reached.all? { @pure.include?(_1) || @read_only.include?(_1) }

        unless on.empty?
          # A call on a reader of self changes what that reader gives.
          found << on
          return true
        end
        return true if readers.include?(node.name) && node.arguments.nil?

        changed = of(reached) or return false
        found.merge(changed)
        true
      end

      # The reader path of self a receiver is ("" for self itself), or nil
      # when it is not self or a read of a reader of self. Where a local is
      # given, the object in it stands for self.
      # @rbs node: Prism::Node?
      # @rbs local: Symbol?
      #: (Prism::Node?, ?Symbol?) -> String?
      def self_path(node, local = nil)
        case node
        when nil, Prism::SelfNode then local ? nil : ""
        when Prism::LocalVariableReadNode then "" if local == node.name
        when Prism::CallNode
          return unless node.arguments.nil? && node.block.nil? && node.name.to_s.match?(READER)

          inner = self_path(node.receiver, local) or return
          inner.empty? ? node.name.to_s : "#{inner}.#{node.name}"
        end
      end
    end

    # One file's reads.
    class Code
      # @rbs @path: String
      # @rbs @root: Prism::Node
      # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs @pure: Set[String]
      # @rbs @read_only: Set[String]
      # @rbs @writes: Hash[String, Set[String]]
      # @rbs @effects: Effects
      # @rbs @guessed: bool
      # @rbs @parents: Hash[Prism::Node, Prism::Node]
      # @rbs @readers: Set[Symbol]
      # @rbs @modifiers: Array[[Range[Integer], Range[Integer]]]
      # @rbs @same: Hash[String, String]

      # @rbs path: String
      # @rbs text: String
      # @rbs calls: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs pure: Set[String]
      # @rbs read_only: Set[String]
      # @rbs writes: Hash[String, Set[String]]
      # @rbs effects: Effects
      # @rbs guessed: bool
      #: (String, String, Hash[[String, Integer, String], Array[Parameters::Call]], Set[String], Set[String], Hash[String, Set[String]], Effects, ?guessed: bool) -> void
      def initialize(path, text, calls, pure, read_only, writes, effects, guessed: false)
        @guessed = guessed
        @path = path
        @root = Trees.parse(text).value
        @calls = calls
        @pure = pure
        @read_only = read_only
        @writes = writes
        @effects = effects
        @parents = {}
        @modifiers = []
        @same = {}
        link(@root)
        @readers = attribute_readers
      end

      #: () -> Array[Read]
      def reads
        found = [] #: Array[Read]
        each_def(@root) { found.concat(reads_in(_1)) }
        found
      end

      private

      # @rbs node: Prism::Node
      #: (Prism::Node) -> void
      def link(node)
        case node
        when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode
          guarded = node.statements&.location
          test = node.predicate.location
          looped = (node.is_a?(Prism::WhileNode) || node.is_a?(Prism::UntilNode)) && node.begin_modifier?
          if guarded && guarded.start_offset < test.start_offset && !looped
            @modifiers << [test.start_offset...test.end_offset, guarded.start_offset...guarded.end_offset]
          end
        end
        node.compact_child_nodes.each do |child|
          @parents[child] = node
          link(child)
        end
      end

      # @rbs node: Prism::Node
      # @rbs &block: (Prism::DefNode) -> void
      #: (Prism::Node) { (Prism::DefNode) -> void } -> void
      def each_def(node, &block)
        yield node if node.is_a?(Prism::DefNode)
        node.compact_child_nodes.each { each_def(_1, &block) }
      end

      # The names the file gives to attr_reader or attr_accessor, and to
      # no def: such a reader returns its variable and changes nothing.
      #: () -> Set[Symbol]
      def attribute_readers
        named = Set.new #: Set[Symbol]
        defined = Set.new #: Set[Symbol]
        gather(@root, named, defined)
        named - defined
      end

      # @rbs node: Prism::Node
      # @rbs named: Set[Symbol]
      # @rbs defined: Set[Symbol]
      #: (Prism::Node, Set[Symbol], Set[Symbol]) -> void
      def gather(node, named, defined)
        case node
        when Prism::DefNode then defined << node.name
        when Prism::CallNode
          if node.receiver.nil? && %i[attr_reader attr_accessor].include?(node.name)
            node.arguments&.arguments&.each { named << Literal.symbol(_1.unescaped) if _1.is_a?(Prism::SymbolNode) }
          end
        end
        node.compact_child_nodes.each { gather(_1, named, defined) }
      end

      # The nodes of a def's body,  outside the defs and classes in it, in
      # the order they start.
      # @rbs node: Prism::Node
      # @rbs found: Array[Prism::Node]
      #: (Prism::Node, ?Array[Prism::Node]) -> Array[Prism::Node]
      def body_nodes(node, found = [])
        node.compact_child_nodes.each do |child|
          next if child.is_a?(Prism::DefNode) || child.is_a?(Prism::ClassNode) || child.is_a?(Prism::ModuleNode) || child.is_a?(Prism::SingletonClassNode)

          found << child
          body_nodes(child, found)
        end
        found
      end

      # @rbs definition: Prism::DefNode
      #: (Prism::DefNode) -> Array[Read]
      def reads_in(definition)
        nodes = body_nodes(definition)
        @same = same_records(nodes)
        reads = [] #: Array[[Prism::CallNode, String]]
        nodes.each do |node|
          next unless node.is_a?(Prism::CallNode)

          key = read_key(node)
          reads << [node, key] if key
        end
        reads.filter_map do |pair|
          node, key = pair
          owner = pure_owner(node) or next
          next if !narrowed?(node) || (asked?(node) && !@guessed)

          tests = reads.map(&:first).select { |other| read_key(other) == key && other.name == node.name && before?(other, node, node) && tested?(other) }
          tested, change = changed_since(nodes, key, tests, node)
          next unless tested && change

          location = node.location
          Read.new(path: @path, line: location.start_line, column: (node.message_loc || location).start_character_column,
                   owner: owner, name: node.name.to_s, tested: tested.location.start_line,
                   changed: change.location.start_line, change: describe(change))
        end
      end

      # The receiver of a read as a key, or nil when the node is not a read
      # of a reader: a call with no argument and no block on self, a
      # local, an instance variable, or another such read.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> String?
      def read_key(node)
        return unless node.arguments.nil? && node.block.nil? && node.name.to_s.match?(READER)

        receiver_key(node.receiver)
      end

      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def receiver_key(node)
        case node
        when nil, Prism::SelfNode then "self"
        when Prism::LocalVariableReadNode then "lvar:#{node.name}"
        when Prism::InstanceVariableReadNode then "ivar:#{node.name}"
        when Prism::CallNode
          inner = read_key(node)
          inner && "#{inner}.#{node.name}"
        end
      end

      # The locals that hold the record of another name for the whole def,
      # as `other = row` does, by that name: written once, from a local
      # that is written once at most. A change through either is one of both.
      # @rbs nodes: Array[Prism::Node]
      #: (Array[Prism::Node]) -> Hash[String, String]
      def same_records(nodes)
        found = {} #: Hash[String, String]
        nodes.each do |node|
          next unless node.is_a?(Prism::LocalVariableWriteNode)

          held = node.value
          next unless held.is_a?(Prism::SelfNode) || held.is_a?(Prism::LocalVariableReadNode)
          next if writes(nodes, node.name) != 1 || (held.is_a?(Prism::LocalVariableReadNode) && writes(nodes, held.name) > 1)

          found["lvar:#{node.name}"] = receiver_key(held).to_s
        end
        found
      end

      # How many nodes write the local.
      # @rbs nodes: Array[Prism::Node]
      # @rbs name: Symbol
      #: (Array[Prism::Node], Symbol) -> Integer
      def writes(nodes, name) = nodes.count { Effects.writes_local?(_1, name) }

      # A key by the first name its record has in the def (same_records).
      # @rbs key: String
      #: (String) -> String
      def first_name(key)
        root, rest = key.split(".", 2)
        seen = [] #: Array[String]
        while (held = @same[root.to_s]) && !seen.include?(held)
          seen << held
          root = held
        end
        rest ? "#{root}.#{rest}" : root.to_s
      end

      # What a node changes, by the first name of its record.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def changed_key(node)
        key = receiver_key(node)
        key && first_name(key)
      end

      # The model of the pure reader the checker reached with the read, or
      # nil when it reached none.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> String?
      def pure_owner(node)
        reached = calls_at(node).flat_map(&:reached).find { @pure.include?(_1) } or return
        owner = reached.split("#").first.to_s.delete_prefix("::")
        owner.sub(/::_(Record|Unsaved)\z/, "")
      end

      # Whether the checker read the value as narrowed: where the read is
      # the receiver of a call, that call's receiver has no nil; anywhere
      # else the checker does not say, and the read counts.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def narrowed?(node)
        parent = @parents[node]
        return true unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
        return false if parent.call_operator == "&."

        receivers = calls_at(parent).map(&:receiver_type)
        receivers.empty? || receivers.any? { |type| type && type != "untyped" && !type.include?("nil") && !type.end_with?("?") }
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> Array[Parameters::Call]
      def calls_at(node) = @calls.fetch([@path, node.location.start_line, node.name.to_s], [])

      # Whether the one runs before the other on the way to the read: in the
      # order of the text, but for the test of a modifier that guards the
      # read, which runs before the code it follows. Past a modifier the
      # checker holds nothing from its test that the test alone does not say.
      # @rbs earlier: Prism::Node
      # @rbs later: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node, Prism::Node) -> bool
      def before?(earlier, later, read)
        flipped?(earlier, later, read) || (earlier.location.end_offset <= later.location.start_offset && !flipped?(later, earlier, read))
      end

      # @rbs earlier: Prism::Node
      # @rbs later: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node, Prism::Node) -> bool
      def flipped?(earlier, later, read)
        at = read.location.start_offset
        @modifiers.any? { |test, guarded| guarded.cover?(at) && test.cover?(earlier.location.start_offset) && guarded.cover?(later.location.start_offset) }
      end

      # Whether the node is in the branch of a condition that the read is not
      # in, so that no way leads from the one to the other but a loop's.
      # @rbs node: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node) -> bool
      def other_branch?(node, read)
        child = node
        while (parent = @parents[child])
          if (parent.is_a?(Prism::IfNode) || parent.is_a?(Prism::UnlessNode)) && parent.statements.equal?(child)
            otherwise = parent.is_a?(Prism::IfNode) ? parent.subsequent : parent.else_clause
            return true if otherwise && inside?(read, otherwise)
          end
          child = parent
        end
        false
      end

      # Whether the code asks of the value only whether it is nil or false,
      # as `return unless box` does: a nil there is what it asks for.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def asked?(node)
        child = node
        while (parent = @parents[child])
          case parent
          when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode then return parent.predicate.equal?(child)
          when Prism::OrNode then return true if parent.left.equal?(child)
          when Prism::CallNode then return parent.receiver.equal?(child) && %i[! nil?].include?(parent.name)
          when Prism::AndNode, Prism::ParenthesesNode, Prism::StatementsNode then nil
          else return false
          end
          child = parent
        end
        false
      end

      # Whether the read is part of a test: the condition of an if,
      # unless, while, or until, the left side of `&&` or `||`, or what `!`
      # negates.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def tested?(node)
        child = node
        while (parent = @parents[child])
          case parent
          when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode
            return parent.predicate.equal?(child)
          when Prism::AndNode, Prism::OrNode
            return true if parent.left.equal?(child)
          when Prism::CallNode
            return true if parent.name == :! && parent.receiver.equal?(child)
          when Prism::StatementsNode, Prism::DefNode then return false
          end
          child = parent
        end
        false
      end

      # The test and the first change after it that reaches the read. The
      # last test answers for the ones before it only where every way to the
      # read passes it: one in the other arm of a condition says nothing of
      # a change in this one.
      # @rbs nodes: Array[Prism::Node]
      # @rbs key: String
      # @rbs tests: Array[Prism::CallNode]
      # @rbs read: Prism::Node
      #: (Array[Prism::Node], String, Array[Prism::CallNode], Prism::Node) -> [Prism::CallNode, Prism::Node]?
      def changed_since(nodes, key, tests, read)
        later = [] #: Array[Prism::CallNode]
        tests.reverse_each do |test|
          change = first_change(nodes, key, test, read, later)
          return [test, change] if change
          return nil if arms(test).all? { inside?(read, _1) }

          later << test
        end
        nil
      end

      # The parts of the def that hold the node and may not run, or not to
      # their end. The right side of `&&` or `||` is not one here: what the
      # whole test says of it is the checker's to tell.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def arms(node)
        found = [] #: Array[Prism::Node]
        child = node
        while (parent = @parents[child]) && !child.is_a?(Prism::DefNode)
          found << child if optional?(child, parent)
          child = parent
        end
        found
      end

      # @rbs child: Prism::Node
      # @rbs parent: Prism::Node
      #: (Prism::Node, Prism::Node) -> bool
      def optional?(child, parent)
        case parent
        when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode, Prism::CaseNode, Prism::CaseMatchNode
          !parent.predicate.equal?(child)
        when Prism::CallNode then child.is_a?(Prism::BlockNode)
        when Prism::LambdaNode, Prism::ForNode, Prism::RescueModifierNode, Prism::RescueNode then true
        when Prism::BeginNode then !parent.rescue_clause.nil? && !parent.ensure_clause.equal?(child)
        else false
        end
      end

      # Whether no way leads from the node to the read, since the arm that
      # holds the node and not the read returns or raises after it. A block
      # or a lambda may give its return to itself, a rescue or an ensure may
      # go on from it, and a loop may go on before it.
      # @rbs node: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node) -> bool
      def left?(node, read)
        child = node
        while (parent = @parents[child]) && !inside?(read, child)
          return around(parent).none? { GOES_ON.include?(_1.class) } if parent.is_a?(Prism::StatementsNode) && !inside?(read, parent) && parent.body.drop_while { !_1.equal?(child) }.any? { leaves?(_1) }

          child = parent
        end
        false
      end

      # @rbs statement: Prism::Node
      #: (Prism::Node) -> bool
      def leaves?(statement)
        return true if statement.is_a?(Prism::ReturnNode)
        return false unless statement.is_a?(Prism::CallNode) && statement.receiver.nil? && statement.name == :raise

        reached = calls_at(statement).flat_map(&:reached)
        !reached.empty? && reached.all?("::Kernel#raise") && !own_raise?
      end

      # Whether an object of the project may answer raise with a method of
      # its own, which may return.
      #: () -> bool
      def own_raise? = @effects.own_raise?

      # What may go on past a return or a raise in it, or before one.
      GOES_ON = [Prism::BeginNode, Prism::RescueModifierNode, Prism::BlockNode, Prism::LambdaNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode].freeze #: Array[singleton(Prism::Node)]

      # The nodes of the def around a node.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def around(node)
        found = [] #: Array[Prism::Node]
        current = node #: Prism::Node?
        found << current while (current = @parents[current]) && !current.is_a?(Prism::DefNode)
        found
      end

      # Whether each way from the change to the read passes the test: it lies
      # between them, and each arm that holds it holds the one or the other.
      # @rbs test: Prism::Node
      # @rbs change: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node, Prism::Node) -> bool
      def passes?(test, change, read)
        before?(change, test, read) && !inside?(test, change) && arms(test).all? { inside?(read, _1) || inside?(change, _1) }
      end

      # The first change of the receiver between the test and the read,
      # or anywhere in a loop or block that holds the read and not the
      # test, that no later test answers for.
      # @rbs nodes: Array[Prism::Node]
      # @rbs key: String
      # @rbs test: Prism::Node
      # @rbs read: Prism::Node
      # @rbs later: Array[Prism::CallNode]
      #: (Array[Prism::Node], String, Prism::Node, Prism::Node, Array[Prism::CallNode]) -> Prism::Node?
      def first_change(nodes, key, test, read, later)
        loop_node = loop_around(read, test)
        nodes.find do |node|
          starts = flipped?(node, read, read) || (node.location.start_offset < read.location.start_offset && !flipped?(read, node, read))
          between = starts && before?(test, node, read) && !other_branch?(node, read)
          within = loop_node && inside?(node, loop_node)
          (between || within) && !inside?(read, node) && !inside?(test, node) &&
            (changes?(node, key, read) || kept_change?(nodes, node, key, read) || (@guessed && unread_change?(nodes, node, key))) &&
            !left?(node, read) && later.none? { passes?(_1, node, read) }
        end
      end

      # Whether the node reads a local that holds a block of the def whose
      # body can change what the read gives: it may be called there.
      # @rbs nodes: Array[Prism::Node]
      # @rbs node: Prism::Node
      # @rbs key: String
      # @rbs read: Prism::Node
      #: (Array[Prism::Node], Prism::Node, String, Prism::Node) -> bool
      def kept_change?(nodes, node, key, read)
        return false unless node.is_a?(Prism::LocalVariableReadNode)

        nodes.any? do |write|
          next false unless write.is_a?(Prism::LocalVariableWriteNode) && write.name == node.name && (block = kept_block(write.value))

          !inside?(read, block) && body_nodes(block).any? { changes?(_1, key, read) }
        end
      end

      # Whether the node keeps the record, or one it was read from, where
      # other code finds it, or calls an object whose code the def does not
      # give.
      # @rbs nodes: Array[Prism::Node]
      # @rbs node: Prism::Node
      # @rbs key: String
      #: (Array[Prism::Node], Prism::Node, String) -> bool
      def unread_change?(nodes, node, key)
        case node
        when Prism::CallNode
          return false unless node.name == :call && node.receiver

          on = node.receiver
          !(on.is_a?(Prism::LocalVariableReadNode) && nodes.any? { |write| write.is_a?(Prism::LocalVariableWriteNode) && write.name == on.name && kept_block(write.value) })
        when Prism::SelfNode, Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
          parent = @parents[node]
          return false if parent.nil? || parent.is_a?(Prism::CallNode) || parent.is_a?(Prism::ArgumentsNode) || parent.is_a?(Prism::IfNode) || parent.is_a?(Prism::UnlessNode)

          on = receiver_key(node)
          !on.nil? && (key == on || key.start_with?("#{on}."))
        else false
        end
      end

      # @rbs value: Prism::Node
      #: (Prism::Node) -> Prism::Node?
      def kept_block(value)
        return value if value.is_a?(Prism::LambdaNode)

        value.block if value.is_a?(Prism::CallNode) && value.block.is_a?(Prism::BlockNode) && %i[lambda proc new].include?(value.name)
      end

      # The outermost loop or block around the read that does not hold the
      # test.
      # @rbs read: Prism::Node
      # @rbs test: Prism::Node
      #: (Prism::Node, Prism::Node) -> Prism::Node?
      def loop_around(read, test)
        found = nil #: Prism::Node?
        node = read
        while (node = @parents[node])
          break if node.is_a?(Prism::DefNode)
          next unless node.is_a?(Prism::WhileNode) || node.is_a?(Prism::UntilNode) || node.is_a?(Prism::ForNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

          found = node unless inside?(test, node)
        end
        found
      end

      # Whether the node is the outer one or a part of it. The tree says so
      # and the offsets do not: a heredoc's text lies after the call that
      # takes it, and is read before that call runs.
      # @rbs node: Prism::Node
      # @rbs outer: Prism::Node
      #: (Prism::Node, Prism::Node) -> bool
      def inside?(node, outer)
        current = node #: Prism::Node?
        current = @parents[current] while current && !current.equal?(outer)
        !current.nil?
      end

      # Whether the node can change what the read gives, whose receiver
      # is the key.
      # @rbs node: Prism::Node
      # @rbs key: String
      # @rbs read: Prism::Node
      #: (Prism::Node, String, Prism::Node) -> bool
      def changes?(node, key, read)
        # A write of a name changes that name alone, a change of a record
        # each name that holds it.
        root = key.split(".").first.to_s
        key = first_name(key)
        case node
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then true
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode
          root == "lvar:#{node.name}"
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
          root == "ivar:#{node.name}"
        when Prism::CallTargetNode, Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode
          on = changed_key(ChangedReads.written_on(node)) or return false
          path = read.is_a?(Prism::CallNode) ? "#{key}.#{read.name}" : key
          # `a ||= b` writes only where the reader is nil, which it is not
          # after the test.
          return false if node.is_a?(Prism::CallOrWriteNode) && path == "#{on}.#{node.read_name}"

          name = ChangedReads.writer(node).to_s
          written = @guessed ? @effects.by_writer(name) : @effects.written_by(name)
          return key == on || key.start_with?("#{on}.") unless written

          path.start_with?("#{on}.") && written.include?(path.delete_prefix("#{on}.").split(".").first.to_s)
        when Prism::CallNode
          return true if handed?(node, key, read)
          return false if read_only?(node)

          on = changed_key(node.receiver)
          return false unless on
          # A writer that changes only some readers changes no instance
          # variable of the program's own and not the receiver itself.
          path = read.is_a?(Prism::CallNode) ? "#{key}.#{read.name}" : key
          if (written = written_readers(node))
            return path.start_with?("#{on}.") && written.include?(path.delete_prefix("#{on}.").split(".").first.to_s)
          end
          # A method of the app changes what its body can change.
          if (changed = @effects.of(calls_at(node).flat_map(&:reached)))
            return changed.any? do |change|
              next on == "self" && root == change if change.start_with?("ivar:")

              path == "#{on}.#{change}" || path.start_with?("#{on}.#{change}.")
            end
          end
          # A finding needs a reason: what the texts show the call to write.
          if !@guessed && (named = @effects.named) && (named.saves?(node) || calls_at(node).flat_map(&:reached).any? { named.own?(_1) })
            return false unless key == on || key.start_with?("#{on}.")

            return writes_name?(named.written(node, @path), path, on)
          end
          # A method of self can write any instance variable of self.
          return true if on == "self" && root.start_with?("ivar:")

          key == on || key.start_with?("#{on}.")
        else false
        end
      end

      # Whether one of the variables or attributes written is a part of the
      # path to the read, or keys an association on it.
      # @rbs written: Set[String]
      # @rbs path: String
      # @rbs on: String
      #: (Set[String], String, String) -> bool
      def writes_name?(written, path, on)
        named = @effects.named or return true
        return true if written.include?(NamedWrites::ANYTHING)

        path.delete_prefix("#{on}.").split(".").any? do |name|
          written.intersect?([name, *@effects.keyed(name)].to_set { ".#{_1}" }) || (named.defines?(name.to_sym) && written.intersect?(named.reads(name.to_sym)))
        end
      end

      # Whether the call passes the record the read is on, or one the record
      # was read from, to a method of the app that can change what the read
      # gives.
      # @rbs node: Prism::CallNode
      # @rbs key: String
      # @rbs read: Prism::Node
      #: (Prism::CallNode, String, Prism::Node) -> bool
      def handed?(node, key, read)
        path = read.is_a?(Prism::CallNode) ? "#{key}.#{read.name}" : key
        (node.arguments&.arguments || []).each_with_index.any? do |argument, at|
          next false unless argument.is_a?(Prism::SelfNode) || argument.is_a?(Prism::LocalVariableReadNode) || argument.is_a?(Prism::InstanceVariableReadNode)

          on = changed_key(argument)
          next false unless on && path.start_with?("#{on}.")

          reached = calls_at(node).flat_map(&:reached)
          return true if @guessed && node.name == :new

          changed = @guessed ? @effects.given(reached, at) : @effects.written(reached, at)
          changed.nil? || changed.any? { path == "#{on}.#{_1}" || path.start_with?("#{on}.#{_1}.") }
        end
      end

      # Whether the call changes nothing of its receiver: a method of Ruby
      # or Rails that changes nothing, or one whose declarations the
      # checker reached are all pure readers or declared without effect.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def read_only?(node)
        return true if READ_ONLY.include?(node.name)
        return true if @readers.include?(node.name) && receiver_key(node.receiver) == "self"

        reached = calls_at(node).flat_map(&:reached)
        !reached.empty? && reached.all? { @pure.include?(_1) || @read_only.include?(_1) }
      end

      # The readers of its receiver a call can change, when every
      # declaration the checker reached with it is a writer that changes
      # only those; nil when the call can change any.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> Set[String]?
      def written_readers(node)
        reached = calls_at(node).flat_map(&:reached)
        return if reached.empty?

        names = Set.new #: Set[String]
        reached.each do |declaration|
          readers = @writes[declaration] or return
          names.merge(readers)
        end
        names
      end

      # The change in the words of a line.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> String
      def describe(node)
        case node
        when Prism::YieldNode then "yield"
        when Prism::SuperNode, Prism::ForwardingSuperNode then "super"
        when Prism::CallNode then "the call #{node.name}"
        when Prism::LocalVariableReadNode then "the block in #{node.name}"
        else "the write #{node.location.slice.lines.first.to_s.strip}"
        end
      end
    end
  end
end
