# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../literal"
require_relative "../closed_world"
require_relative "loaded_files"
require_relative "../trees"

module Sigfactory
  # Which names a parameter can hold, where a method calls by a name one of
  # its callers gives it, as `def self.load(records, direction)` does with
  # `records.public_send(direction)`. It is pure: the app's texts in, the
  # names out, or nil where a caller the texts do not show may give another.
  #
  # Two kinds of methods qualify. One is a class method of a class that no
  # text hands on. Code outside the texts then holds the class only through
  # one of its objects, by `object.class`, and the calls that the app's
  # libraries write of the name come with the texts (LibraryCalls). The
  # other is a private method of an object. The object travels to a library
  # easily (a test case, a job, a controller), but Ruby lets the library run
  # the method only by its name, and the texts that spell the name are all
  # read. A public method of an object does not qualify: a library may call
  # it for what it is, as it does a job's perform.
  #
  # It knows Prism and nothing of Rails or files.
  class GivenNames
    # The classes of Ruby's own that run no hook on a class derived from them.
    CORE = %w[Object Array Hash String Struct Data].to_set.freeze #: Set[String]

    # The calls that give back their receiver, a method of it, or a value
    # that holds it, so a constant they are called on is handed on.
    KEEPERS = %i[
      itself tap then yield_self freeze dup clone send public_send __send__ try try!
      method public_method instance_method public_instance_method singleton_class singleton_method
      instance_eval instance_exec class_eval class_exec module_eval module_exec
      presence with_options in? to_enum enum_for name to_s inspect
    ].concat(ClosedWorld::MIXERS).to_set.freeze #: Set[Symbol]

    # The calls that find a class by a name or from another class, and the
    # ones that give many at once.
    LOOKUPS = %i[const_get constantize safe_constantize const_missing module_parent superclass attached_object].to_set.freeze #: Set[Symbol]
    COLLECTIONS = %i[constants each_object subclasses descendants].to_set.freeze #: Set[Symbol]

    # The calls that give the classes below their receiver.
    FAMILIES = %i[subclasses descendants].to_set.freeze #: Set[Symbol]

    # The methods Ruby defines for a class itself, every hook among them
    # (method_added, inherited, const_missing), and the names it asks a value
    # for by itself. Ruby may call a class method of such a name with no text
    # that says so. load is left out: Kernel's is a function that only a
    # written call runs.
    ASKED = %i[coerce call each exception deconstruct deconstruct_keys refined _load _dump marshal_load marshal_dump init_with encode_with].freeze #: Array[Symbol]
    RUBYS = (Class.instance_methods + Class.private_instance_methods + Module.private_instance_methods + ASKED - [:load]).to_set.freeze #: Set[Symbol]

    # What `sent` takes for granted beside the texts: a library may reach the
    # method by a name that it was handed as an argument or in an object, or
    # that it puts together, and no one file shows such a call. `sigfactory
    # assumed` prints the sentence with each send that is read so, and
    # `Sigfactory.does_not_hold` takes the reading away.
    PREMISE = "library names: a library that calls the method around this line by a name that the library's files do not show passes no other names than the app's own callers pass" #: String

    # Whether a file is one the app is made of. A test, a task, or a script
    # stands apart, though a check reads it: what it spells for its own
    # ends names no method of a class it never mentions.
    # @rbs path: String
    #: (String) -> bool
    def self.own?(path) = (path.start_with?("app/", "config/", "lib/") || !path.include?("/")) && path.end_with?(".rb")

    # Whether Ruby may call a method of the name by itself.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def self.rubys?(name) = RUBYS.include?(name) || name.match?(/\A(?:to_|respond_to)|_missing\??\z|\W\z/)

    # @rbs @calls: Hash[Symbol, Array[Prism::CallNode]]
    # @rbs @above: Set[String]
    # @rbs @named: Set[String]
    # @rbs @apart: Array[[Set[String], Set[String], bool]]
    # @rbs @computes: bool
    # @rbs @spelled: Set[String]
    # @rbs @handed: Set[String]
    # @rbs @renamed: Set[String]
    # @rbs @supers: Set[Symbol]
    # @rbs @parents: Hash[String, Array[String?]]
    # @rbs @looked_up: bool
    # @rbs @unread: Array[String]
    # @rbs @partly: Array[Regexp]
    # @rbs @open: Array[[Integer?, Holder?]]
    # @rbs @settled: Hash[bool, Set[Holder]]
    # @rbs @blocks: Array[Symbol]
    # @rbs @method: Prism::DefNode?
    # @rbs @defined: Set[String]
    # @rbs @words: Array[String]?

    # The class methods of the texts that call by a name a parameter holds,
    # each as `Box.load`: the ones whose callers in the libraries this class
    # has to know.
    #: (Array[String]) -> Array[String]
    def self.asked(texts)
      senders = texts.flat_map do |text|
        senders(text, BY_NAME).select do |sender|
          taken = sender.method.parameters&.requireds || [] #: Array[Prism::Node]
          taken.any? { _1.is_a?(Prism::RequiredParameterNode) && _1.name == sender.read.name }
        end
      end
      lines = senders.any?(&:hidden) ? lines(senders.select(&:hidden).map(&:owner).uniq, texts) : {} #: Hash[String, Array[String]]
      senders.map { |sender| "#{lines.fetch(sender.owner, []).map { "#{_1}<" }.join if sender.hidden}#{sender.key}" }.uniq.sort
    end

    # For each class of the texts by its last name, the ones that may stand
    # above it as the texts write them, with a `?` after a class that no text
    # opens, which a library has to show (ClassesAbove). A module, and a class
    # where the texts compute a superclass, give one of the names a value, or
    # open it in a string, has none.
    # @rbs owners: Array[String]
    # @rbs texts: Array[String]
    #: (Array[String], Array[String]) -> Hash[String, Array[String]]
    def self.lines(owners, texts)
      trees = texts.filter_map { |text| Trees.parse(text).value if text.match?(/\b(?:class|module|const_set)\b|\b[A-Z]\w*\s*=/) }
      held = HeldConstants.new(trees)
      return {} if held.any

      above = {} #: Hash[String, Array[String?]]
      nodes = trees #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        if node.is_a?(Prism::ModuleNode) then (above[node.name.to_s] ||= []) << nil
        elsif node.is_a?(Prism::ClassNode)
          superclass = node.superclass
          name = superclass.slice.gsub(/\s/, "") if superclass.is_a?(Prism::ConstantReadNode) || superclass.is_a?(Prism::ConstantPathNode)
          written = above[node.name.to_s] ||= []
          written << name unless superclass.nil?
        # `Shelf = Class.new(Visitor)` makes a class, and HeldConstants takes
        # its name for its own.
        elsif node.is_a?(Prism::ConstantWriteNode) then (above[node.name.to_s] ||= []) << nil
        elsif node.is_a?(Prism::ConstantPathWriteNode) then (above[node.target.name.to_s] ||= []) << nil
        elsif node.is_a?(Prism::StringNode) then node.unescaped.scrub.scan(/\bclass\s+(?:\w*::)*([A-Z]\w*)/) { (above[$1.to_s] ||= []) << nil }
        end
      end
      owners.to_h do |owner|
        found = [owner]
        found.each { |name| found.concat((above[name.split("::").last] || []).map(&:to_s) - found) }
        next [owner, []] unless found.all? { |name| name.match?(/\A(?:::)?[A-Z]/) && name.split("::").none? { held.last.include?(_1) } }

        names = found.drop(1).map { |name| above.key?(name.split("::").last) ? name : "#{name}?" }
        [owner, names.empty? ? ["::Object"] : names]
      end
    end
    private_class_method :lines

    # The calls that run the method they name on their receiver.
    CARRIERS = (ClosedWorld::SENDS + ClosedWorld::TRIES).freeze #: Array[Symbol]

    # Every call that takes the name of what it runs.
    BY_NAME = (CARRIERS + ClosedWorld::METHOD_OBJECTS).freeze #: Array[Symbol]

    # Whether a node writes a name out.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.spelled_out?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # Whether a node names, or may name, a call that takes a method's name:
    # what holds such a call can run any method, a private one included.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.carrier?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then (HANDS.include?(node.unescaped.b))
      when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode then (names = pattern(node)) && HANDS.any? { names.match?(_1) }
      else false
      end
    end

    # The names that a name written in part can be.
    # @rbs node: Prism::InterpolatedSymbolNode | Prism::InterpolatedStringNode
    #: (Prism::InterpolatedSymbolNode | Prism::InterpolatedStringNode) -> Regexp
    def self.pattern(node)
      head, tail = [node.parts.first, node.parts.last].map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : "" }
      node.parts.one? ? /\A#{head}\z/m : /\A#{head}.*#{tail}\z/m
    end

    # A method that may qualify, and in it a call by the name a local holds.
    Sender = Data.define(
      :owner, #: String
      :method, #: Prism::DefNode
      :hidden, #: bool
      :read #: Prism::LocalVariableReadNode
    )

    class Sender
      # The method as `asked` gives it: `Box.load`, or `Box#load` for a
      # private one of an object.
      #: () -> String
      def key = "#{owner}#{hidden ? "#" : "."}#{method.name}"
    end

    # A def of the texts, and the parameter that a send in it calls by.
    Holder = Data.define(
      :method, #: Prism::DefNode
      :owner, #: String
      :name #: Symbol
    )

    # The calls of a text, among the ones with these names, that stand in a
    # method that may qualify and take a local.
    # @rbs text: String
    # @rbs calls: Array[Symbol]
    #: (String, Array[Symbol]) -> Array[Sender]
    def self.senders(text, calls)
      found = [] #: Array[Sender]
      return found unless text.match?(/\bdef self\.|\bprivate\b/) && text.match?(/\b(?:#{Regexp.union(calls.map(&:to_s)).source})\b/)

      hidden = Set.new.compare_by_identity #: Set[Prism::Node]
      pending = [[Trees.parse(text).value, "", nil]] #: Array[[Prism::Node, String, Prism::DefNode?]]
      while (entry = pending.pop)
        node, owner, method = entry
        case node
        when Prism::ClassNode, Prism::ModuleNode
          owner = node.name.to_s
          method = nil
          hidden.merge(hidden(node))
        when Prism::SingletonClassNode then owner = ""
        when Prism::DefNode then method = node
        when Prism::CallNode
          read = node.arguments&.arguments&.first
          if method && !owner.empty? && calls.include?(node.name) && read.is_a?(Prism::LocalVariableReadNode) && (method.receiver.is_a?(Prism::SelfNode) || hidden.include?(method))
            found << Sender.new(owner:, method:, hidden: hidden.include?(method), read:)
          end
        end
        node.compact_child_nodes.each { pending << [_1, owner, method] }
      end
      found
    end

    # The words that say who may call the defs after them.
    LEVELS = %i[private public protected module_function].freeze #: Array[Symbol]

    # The defs of a class or module body that a `private` before them, or
    # around them, hides. One of another level in a statement that is none
    # of these, as `public if DEBUG`, leaves the ones after it out.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    #: (Prism::ClassNode | Prism::ModuleNode) -> Array[Prism::DefNode]
    def self.hidden(node)
      found = [] #: Array[Prism::DefNode]
      closed = false
      body = node.body
      return found unless body.is_a?(Prism::StatementsNode)

      body.body.each do |step|
        case step
        when Prism::DefNode then found << step if closed && step.receiver.nil?
        else
          if step.is_a?(Prism::CallNode) && step.receiver.nil? && step.name == :private && step.block.nil?
            given = step.arguments&.arguments || [] #: Array[Prism::Node]
            closed = true if given.empty?
            given.each { found << _1 if _1.is_a?(Prism::DefNode) && _1.receiver.nil? }
          elsif levels?(step) then closed = false
          end
        end
      end
      found
    end

    # Whether a statement of a class body may change who may call the defs
    # after it: it calls one of LEVELS, by its name or by a send, runs a
    # string, or calls by a name that it does not show. What it defines runs
    # later, with levels of its own.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.levels?(node)
      if node.is_a?(Prism::CallNode)
        name, given = Redefined.sent(node)
        return true if LEVELS.include?(name) || (ClosedWorld::STRING_EVALS.include?(name) && !given.empty?)
        return true if CARRIERS.include?(name) || (ClosedWorld::METHOD_OBJECTS.include?(name) && !(word = given.first).nil? && (!spelled_out?(word) || carrier?(word)))
      end
      node.compact_child_nodes.any? { !_1.is_a?(Prism::DefNode) && levels?(_1) }
    end

    # @rbs @callers: Hash[String, Array[Array[String?]?]]

    # Unread are sources that hold Ruby no one parsed, such as a template
    # with no handler sigfactory reads. Others are the trees of files the
    # check leaves out: a script that spells `:load` for its own ends names no
    # method of a class it never mentions. Callers are what the calls that
    # may reach each method from the app's libraries pass (LibraryCalls), by
    # the method as `asked` gives it. No method that it lacks is settled.
    #: (Array[Prism::Node], ?Array[String], ?Array[Prism::Node], ?Hash[String, Array[Array[String?]?]]) -> void
    def initialize(trees, unread = [], others = [], callers = {})
      # The classes above an owner say which calls were read, not whose
      # method it is.
      @callers = {}
      callers.each do |method, passed|
        key = method.sub(/\A.*<(?=[^<]*#)/, "")
        @callers[key] = (@callers[key] || []) | passed
      end
      @unread = unread
      @calls = {}
      @above = Set.new
      @named = Set.new
      @spelled = Set.new
      @handed = Set.new
      @renamed = Set.new
      @supers = Set.new
      @parents = {}
      @looked_up = false
      @partly = []
      @open = []
      @computes = false
      @blocks = []
      @settled = {}
      @method = nil
      @defined = Set.new
      trees.each { read(_1, nil, nil, :instance) }
      whole = @spelled
      @apart = others.map do |tree|
        @spelled = Set.new
        @named = Set.new
        @computes = false
        read(tree, nil, nil, :instance)
        [@spelled, @named, @computes]
      end
      @spelled = whole
    end

    # The names a local of the def can hold where the text reads it, nil
    # where that is not settled. Owner is the last name of the class whose
    # body holds the def. With blocks, no text writes a local through a
    # block's binding.
    # @rbs method: Prism::DefNode
    # @rbs owner: String
    # @rbs name: Symbol
    # @rbs blocks: bool
    # @rbs assumed: Set[Holder]?
    #: (Prism::DefNode, String, Symbol, ?blocks: bool, ?assumed: Set[Holder]?) -> Array[Symbol]?
    def of(method, owner, name, blocks: false, assumed: nil)
      index = (method.parameters&.requireds || []).index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == name } or return nil
      hidden = method.receiver.nil?
      return nil unless hidden ? hidden?(method, index, blocks, assumed) : method.receiver.is_a?(Prism::SelfNode) && closed?(owner) && !spelled?(owner, method.name.to_s)
      return nil if GivenNames.rubys?(method.name) || @supers.include?(method.name)
      return nil if @partly.any? { method.name.match?(_1) }
      return nil unless GivenNames.bindings(method, name) == 1
      word = Literal.pattern(method.name.to_s)
      reach = hidden ? /\b(?:#{word}|send|__send__|method|eval|instance_eval|binding)\b/ : /\b(?:#{owner}|#{word}|constantize|safe_constantize|const_get)\b|\.class\b/
      return nil if @unread.any? { _1.match?(hidden && LoadedFiles.foreign?(_1) ? /\b#{word}\b/ : reach) }

      # Every call of the name counts, also one with no receiver in another
      # class or outside any: `def Box.last = pick(:last)` is written there,
      # and a block can run with this class as self.
      calls = @calls.fetch(method.name, []).reject { short?(_1, index) }
      return nil if calls.empty?

      outside = @callers["#{owner}#{hidden ? "#" : "."}#{method.name}"] or return nil
      names = calls.map { |call| given(call, index) }.uniq
      return nil if names.include?(nil)
      # The readers of the texts judge a name where a text spells it, so one
      # that only a library writes is left open.
      return nil unless outside.select { fits?(method, _1) }.all? { |passed| passed && names.include?(passed[index]&.to_sym) }

      names.compact
    end

    # The names the sends of the texts call by, where a method that
    # qualifies reads them from a parameter that every call of it gives a
    # symbol: by the path, the text, and in it the names by the offset of
    # the read. The method runs nothing that could write the parameter by
    # its name. With blocks, a private one may hold a block: the caller sees
    # to it that no text writes a local through a block's binding.
    # @rbs texts: Hash[String, String]
    # @rbs blocks: bool
    #: (Hash[String, String], ?blocks: bool) -> Hash[String, [String, Hash[Integer, Array[String]]]]
    def sent(texts, blocks: true)
      found = {} #: Hash[String, [String, Hash[Integer, Array[String]]]]
      texts.each do |path, text|
        GivenNames.senders(text, ClosedWorld::SENDS).each do |sender|
          next if GivenNames.rebinds?(sender.method, blocks: blocks && sender.hidden) || !(names = of(sender.method, sender.owner, sender.read.name, blocks:))

          (found[path] ||= [text, {}])[1][sender.read.location.start_offset] = names.map(&:to_s)
        end
      end
      found
    end

    # What the whole app shows to a reader of a part of its texts: the names
    # its sends call by (sent), the modules a library holds, which a text of
    # the app only opens again, and the classes whose objects are no modules,
    # as the booted app holds them. mailed holds the calls by which a record of
    # Devise sends its mails, each with the classes that one may define a
    # method on (RecordMails), and beside the modules that the mailer's class or
    # an object of it may have, by their last names, nil for any. loads holds
    # the ones that run files of the app that are all among the texts
    # (ListedLoads). procs says that in the body of a class or a module
    # `proc { }` is Ruby's own, as `lambda { }` is. tails holds the lines whose
    # sends run a method with a name that ends so (FrameWrites.tails).
    Known = Data.define(
      :sent, #: Hash[String, [String, Hash[Integer, Array[String]]]]
      :libraries, #: Set[String]
      :plain, #: Set[String]
      :mailed, #: Hash[String, [String, Hash[Integer, Array[String]]]]
      :beside, #: Array[String]?
      :loads, #: Hash[String, [String, Hash[Integer, Array[String]]]]
      :procs, #: bool
      :tails #: Hash[[String, Integer], String]
    )

    class Known
      # @rbs sent: Hash[String, [String, Hash[Integer, Array[String]]]]
      # @rbs libraries: Set[String]
      # @rbs plain: Set[String]
      # @rbs mailed: Hash[String, [String, Hash[Integer, Array[String]]]]
      # @rbs beside: Array[String]?
      # @rbs loads: Hash[String, [String, Hash[Integer, Array[String]]]]
      # @rbs procs: bool
      # @rbs tails: Hash[[String, Integer], String]
      #: (sent: Hash[String, [String, Hash[Integer, Array[String]]]], libraries: Set[String], ?plain: Set[String], ?mailed: Hash[String, [String, Hash[Integer, Array[String]]]], ?beside: Array[String]?, ?loads: Hash[String, [String, Hash[Integer, Array[String]]]], ?procs: bool, ?tails: Hash[[String, Integer], String]) -> void
      def initialize(sent:, libraries:, plain: Set.new, mailed: {}, beside: nil, loads: {}, procs: false, tails: {}) = super
    end

    NONE = Known.new(sent: Hash.new.freeze, libraries: Set.new.freeze, plain: Set.new.freeze, mailed: Hash.new.freeze, beside: nil, loads: Hash.new.freeze, procs: false, tails: Hash.new.freeze) #: Known

    # Runs the block with what the whole app shows.
    # @rbs [T] (Known) { () -> T } -> T
    def self.knowing(known)
      before = @known
      begin
        @known = known
        yield
      ensure
        @known = before
      end
    end

    # @rbs self.@known: Known?

    #: () -> Known
    def self.known = @known || NONE

    # Whether the block of knowing runs. Outside it no one says which
    # modules a library holds, so a reader takes a name for no more than the
    # text around it settles.
    #: () -> bool
    def self.whole? = !@known.nil?

    #: (String) -> bool
    def self.library?(name) = known.libraries.include?(name.delete_prefix("::"))

    # The names by the offset of each read, for this text at the path.
    #: (String, String) -> Hash[Integer, Array[String]]
    def self.names_in(path, text)
      kept = known.sent[path]
      kept && kept[0] == text ? kept[1] : {}
    end

    # The offsets of the calls by which a record of Devise sends its mails, for
    # this text at the path. Each runs a method of the mailer's class with the
    # record first, so it writes no constant and no instance variable by a
    # name, mixes no module in, and runs no text as code: Ruby takes a name, a
    # module, or a text there, and raises for the record.
    #: (String, String) -> Set[Integer]
    def self.mails_in(path, text)
      kept = known.mailed[path]
      kept && kept[0] == text ? kept[1].keys.to_set : Set.new
    end

    # The files that each load of a list runs, by the offset of the load, for
    # this text at the path.
    #: (String, String) -> Hash[Integer, Array[String]]
    def self.loads_in(path, text)
      kept = known.loads[path]
      kept && kept[0] == text ? kept[1] : {}
    end

    # The loads themselves, by their nodes in the text's tree.
    #: (String, String, Prism::Node) -> Array[Prism::Node]
    def self.loads(path, text, tree)
      known = loads_in(path, text)
      known.empty? ? [] : Trees.nodes(tree).select { _1.is_a?(Prism::CallNode) && _1.name == :load && known.key?(_1.location.start_offset) }
    end

    # Whether the node reads a local, or calls a method by its bare name as a
    # read of a `let` does (LetNames).
    #: (Prism::Node?) -> bool
    def self.read?(node) = node.is_a?(Prism::LocalVariableReadNode) || (node.is_a?(Prism::CallNode) && node.variable_call?)

    # The same by the read's node in the text's tree.
    #: (String, String, Prism::Node) -> Hash[Prism::Node, Array[String]]
    def self.reads(path, text, tree)
      names = names_in(path, text)
      return {} if names.empty?

      found = {} #: Hash[Prism::Node, Array[String]]
      pending = [tree] #: Array[Prism::Node]
      while (node = pending.pop)
        found[node] = names.fetch(node.location.start_offset) if read?(node) && names.key?(node.location.start_offset)
        pending.concat(node.compact_child_nodes)
      end
      found
    end

    # Whether a def may write one of its locals by name: it holds a block,
    # whose binding reaches them, or asks for its own binding, or runs text.
    # A default runs before the body and may write any of them. With blocks,
    # a block passes, and what it holds counts as the def's own.
    # @rbs method: Prism::DefNode
    # @rbs blocks: bool
    #: (Prism::DefNode, ?blocks: bool) -> bool
    def self.rebinds?(method, blocks: false)
      pending = [method.parameters, method.body].compact #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::BlockNode, Prism::LambdaNode then return true unless blocks
        when Prism::DefNode then return true
        when Prism::CallNode
          return true if node.name == :binding || ClosedWorld::STRING_EVALS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
          return true if ClosedWorld::SENDS.include?(node.name) && !(node.arguments&.arguments&.first.is_a?(Prism::LocalVariableReadNode) && node.receiver && !node.receiver.is_a?(Prism::SelfNode))
        end
        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # How often a tree binds a local of the name: as a parameter, or by any
    # write or target.
    #: (Prism::Node, Symbol) -> Integer
    def self.bindings(node, name)
      own = case node
            when Prism::LocalVariableReadNode, Prism::CallNode, Prism::DefNode then 0
            when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode,
                 Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
                 Prism::BlockLocalVariableNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
                 Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
              node.name == name ? 1 : 0
            else 0
            end
      node.compact_child_nodes.sum(own) { bindings(_1, name) }
    end

    # The words that a call by a name may be handed for the method it runs,
    # and that then take a name themselves: `x.public_send(:send, name)`.
    HANDS = (BY_NAME + LEVELS + %i[alias_method instance_method define_method to_enum enum_for]).to_set { _1.name.b }.freeze #: Set[String]

    # The sends that run a private method. The ones of public_send and try
    # run public methods alone, `send` and `method` among them.
    HIDDEN_CALLS = %i[send __send__].freeze #: Array[Symbol]

    private

    # Whether only a call that a text of the app writes, or one of a library
    # by the method's name, runs a private method with an argument at the
    # place. Any word of a string may be a call in it, so a text that spells
    # the name in one settles nothing, and neither does one that gives
    # `private` a body, asks a block for its binding, or shows a method by a
    # name that it computes.
    #: (Prism::DefNode, Integer, bool, Set[Holder]?) -> bool
    def hidden?(method, index, blocks, assumed)
      words = (@words ||= [@spelled, *@apart.map(&:first)].flat_map(&:to_a))
      word = /(?<![a-zA-Z0-9_])#{Regexp.escape(method.name.to_s)}(?![a-zA-Z0-9_])|\A\s*binding\s*\z|\.\s*binding\b|\bdef\s+(?:self\.)?private\b/n
      return false if words.any? { _1.b.match?(word) } || @defined.include?("private")

      stands = assumed || settled(blocks)
      @open.none? { |passed, by| (passed.nil? || passed > index) && !(by && stands.include?(by)) }
    end

    # The sends of the texts by the name that a parameter holds, where the
    # callers give it only names that take no name themselves. Such a send
    # runs no private method whose name no text spells. Each answer may rest
    # on the others: they all stand until one of them falls, and the first
    # call that broke one would have come from a send that is not in here.
    # @rbs blocks: bool
    #: (bool) -> Set[Holder]
    def settled(blocks)
      @settled[blocks] ||= begin
        held = @open.filter_map(&:last).to_set #: Set[Holder]
        size = -1
        until held.size == size
          size = held.size
          assumed = held
          held = assumed.select do |holder|
            next false if GivenNames.rebinds?(holder.method, blocks: blocks && holder.method.receiver.nil?)

            names = of(holder.method, holder.owner, holder.name, blocks:, assumed:)
            names&.none? { HANDS.include?(_1.name.b) }
          end.to_set
        end
        held
      end
    end

    # Whether a text may name the method for a call by name on its class. In
    # a file apart, only where the file mentions the class, or asks a value
    # for its class. One such file may hand the name to a call of another
    # that computes the name it calls, so there the other one is asked.
    #: (String, String) -> bool
    def spelled?(owner, name)
      return true if @spelled.include?(name)

      word = /\b(?:#{Regexp.escape(owner)}|class)\b/
      near = @apart.select { |spelled, named, _| named.include?(owner) || named.include?("class") || spelled.any? { !_1.valid_encoding? || _1.match?(word) } }
      return true if near.any? { |spelled, _, _| spelled.include?(name) }
      return false if @apart.none? { |spelled, _, _| spelled.include?(name) }

      # Of the strings that hold the word, one that nothing runs as code
      # gives the class by its name alone.
      near.any? do |spelled, named, computes|
        computes && (named.include?(owner) || named.include?("class") || named.include?("eval") || spelled.any? { !_1.valid_encoding? || _1 == "class" || _1.match?(/\b#{Regexp.escape(owner)}\z/) || EVALS.include?(_1) })
      end
    end

    EVALS = ClosedWorld::STRING_EVALS.map(&:to_s).freeze #: Array[String]

    # Whether no text hands the class on: each place that names it calls a
    # method of it, derives from it, or looks a constant up in it, no string
    # spells it, its own class methods keep self to themselves, and nothing
    # above it is a library's, whose inherited hook would hold it.
    #: (String) -> bool
    def closed?(owner)
      return false if @looked_up || @handed.include?(owner) || [@spelled, *@apart.map(&:first)].any? { |words| words.any? { _1 == owner || _1.end_with?("::#{owner}") } }

      # A class gives only its own family, so one that is no class of Ruby's
      # own, under its own name, gives none of the owner's.
      return false if @above.any? { CORE.include?(_1) || _1 == "BasicObject" || _1 == owner || @renamed.include?(_1) }

      parents = @parents[owner] or return false
      parents.all? { _1.nil? || CORE.include?(_1) } && @parents.none? { |_, above| above.include?(owner) }
    end

    # Whether a call from a library runs the method: Ruby raises on one that
    # passes more or fewer arguments than it takes.
    #: (Prism::DefNode, Array[String?]?) -> bool
    def fits?(method, passed)
      return true if passed.nil? || (taken = method.parameters).nil?

      least = taken.requireds.size + taken.posts.size
      passed.size >= least && (!taken.rest.nil? || passed.size <= least + taken.optionals.size)
    end

    # A call that passes too few arguments to give the parameter one never
    # runs the method: Ruby raises on it.
    #: (Prism::CallNode, Integer) -> bool
    def short?(call, index)
      arguments = call.arguments&.arguments || []
      arguments.size <= index && arguments.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
    end

    # Only a symbol stays the name the caller wrote: a string can be changed
    # in place before the call by a name reads it.
    #: (Prism::CallNode, Integer) -> Symbol?
    def given(call, index)
      arguments = (call.arguments&.arguments || []).first(index + 1)
      return nil if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      node = arguments[index]
      Literal.symbol(node.unescaped) if node.is_a?(Prism::SymbolNode)
    end

    # Host is the last name of the enclosing class or module. Place says
    # what self is there: `:body` that class or module, `:meta` the body of
    # its singleton class, whose defs are its class methods, and `:instance`
    # one of its objects.
    #: (Prism::Node, Prism::Node?, String?, Symbol) -> void
    def read(node, parent, host, place)
      case node
      when Prism::ClassNode
        name = node.constant_path.slice.split("::").last.to_s
        (@parents[name] ||= []) << node.superclass&.slice&.delete_prefix("::")
        return read_body(node, name)
      when Prism::ModuleNode
        return read_body(node, node.constant_path.slice.split("::").last.to_s)
      when Prism::SingletonClassNode then place = :meta
      when Prism::BlockNode, Prism::LambdaNode
        place = :body
        blocks = @blocks | LibraryCalls::Held.block(node)
      when Prism::DefNode
        place = node.receiver || place == :meta ? :body : :instance
        blocks = LibraryCalls::Held.block(node)
        @supers << node.name if GivenNames.super?(node)
        @defined << node.name.to_s
      when Prism::AliasMethodNode then node.new_name.then { @defined << _1.unescaped if _1.is_a?(Prism::SymbolNode) }
      when Prism::SymbolNode, Prism::StringNode
        @spelled << node.unescaped
      when Prism::SelfNode
        @handed << host if host && place != :instance && !kept?(node, parent)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        @named << node.name.to_s
        @handed << node.name.to_s unless kept?(node, parent)
      when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        # A name given again by hand may be another class.
        @handed << node.name.to_s
        @renamed << node.name.to_s
      when Prism::CallNode
        (@calls[node.name] ||= []) << node
        partly(node)
        # A macro may give a method any name that it is handed: one of a
        # library takes a symbol, and Ruby's take a string too.
        given = node.arguments&.arguments || []
        sent = given.first
        strings = [node.name.to_s, (sent.unescaped if sent.is_a?(Prism::SymbolNode))].compact.any? { _1.b.match?(/\A(?:define|alias|attr|def_|(?:instance_)?delegate)/n) }
        # A send calls the first name it is given, and an index looks one up.
        made = ClosedWorld::SENDS.include?(node.name) ? given.drop(1) : given
        made.each { @defined << _1.unescaped if _1.is_a?(Prism::SymbolNode) || (strings && _1.is_a?(Prism::StringNode)) } unless node.name == :[]
        open(node).each { @open << [_1, holder(node, host)] }
        @computes ||= computes?(node)
        @named << "class" if node.name == :class
        @named << "eval" if ClosedWorld::STRING_EVALS.include?(node.name)
        # `self.class` is the class itself, and a module's class methods can
        # hand on the class that takes them. A keeper with no receiver is called
        # on self, so it hands on the class as `self.itself` does.
        @handed << host if host && (ClosedWorld::MIXERS.include?(node.name) || (KEEPERS.include?(node.name) && node.receiver.nil? && place != :instance) || (node.name == :class && !kept?(node, parent)))
        above = node.receiver
        if FAMILIES.include?(node.name) && (above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)) then @above << above.name.to_s
        elsif COLLECTIONS.include?(node.name) || (LOOKUPS.include?(node.name) && !literal?(node) && !kept?(node, parent)) then @looked_up = true
        end
      end
      before, around = @blocks, @method
      @blocks = blocks || before
      @method = node if node.is_a?(Prism::DefNode)
      node.compact_child_nodes.each { read(_1, node, host, place) }
      @blocks, @method = before, around
    end

    # The calls of a node that may run or show a private method that no text
    # names, each as the most arguments that it passes, nil for any number.
    # `partly` keeps the names that a call by a name computes in part.
    #: (Prism::CallNode) -> Array[Integer?]
    def open(node)
      return [nil] if node.name == :binding && node.receiver
      return [nil] if (block = node.block).is_a?(Prism::BlockArgumentNode) && (each = block.expression) && !callable?(each)
      return [nil] if node.name == :to_proc && (each = node.receiver) && (!GivenNames.spelled_out?(each) || GivenNames.carrier?(each))

      name, given = Redefined.sent(node)
      return [] if given.empty?

      first = given.fetch(0)
      open = if LEVELS.include?(name) then name != :private && given.any? { !(_1.is_a?(Prism::DefNode) || GivenNames.spelled_out?(_1)) }
             # A fold with a block takes no name.
             elsif LibraryCalls::PASSING.include?(name) then node.block.nil? && given.any? { !names?(_1) }
             elsif name == :alias_method then !GivenNames.spelled_out?(given.last)
             elsif ClosedWorld::METHOD_OBJECTS.include?(name) then GivenNames.carrier?(first) || computed?(first)
             elsif Redefined::DEFINES.include?(name) then computed?(first) && node.block.is_a?(Prism::BlockNode) && GivenNames.super?(node.block)
             elsif ClosedWorld::STRING_EVALS.include?(name) then computed?(first)
             elsif CARRIERS.include?(name) && (computed?(first) || GivenNames.carrier?(first))
               second = given[1]
               unless given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) } || !(second.nil? || GivenNames.spelled_out?(second) || literal_value?(second))
                 return HIDDEN_CALLS.include?(name) && computed?(first) ? [given.size - 1] : []
               end

               # The name may be a send, which takes the next one.
               true
             end
      open ? [nil] : []
    end

    # The parameter that a send may take its name from.
    #: (Prism::CallNode, String?) -> Holder?
    def holder(node, host)
      method = @method
      first = node.arguments&.arguments&.first
      Holder.new(method:, owner: host, name: first.name) if method && host && node.block.nil? && CARRIERS.include?(node.name) && first.is_a?(Prism::LocalVariableReadNode)
    end

    # Whether no part of a name is written.
    #: (Prism::Node) -> bool
    def computed?(node) = !(GivenNames.spelled_out?(node) || node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode))

    # Whether a value is no name of a method.
    #: (Prism::Node) -> bool
    def literal_value?(node) = [Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::KeywordHashNode].any? { node.is_a?(_1) }

    # Whether what a macro is given shows each name in it.
    #: (Prism::Node) -> bool
    def names?(node)
      case node
      when Prism::KeywordHashNode, Prism::HashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && names?(_1.key) }
      when Prism::ArrayNode then node.elements.all? { names?(_1) }
      else GivenNames.spelled_out?(node)
      end
    end

    # Whether a block argument is a callable that its text makes, the block
    # that the def around it takes, or a symbol that names no send. A symbol
    # that the run computes may be `send`, which takes the next name.
    #: (Prism::Node) -> bool
    def callable?(node)
      case node
      when Prism::LambdaNode, Prism::NilNode then true
      when Prism::SymbolNode then !GivenNames.carrier?(node)
      when Prism::LocalVariableReadNode then @blocks.include?(node.name)
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        ClosedWorld::METHOD_OBJECTS.include?(node.name) ? !first.nil? && GivenNames.spelled_out?(first) && !GivenNames.carrier?(first) : %i[proc lambda].include?(node.name) && !node.block.nil?
      else false
      end
    end

    # Whether a call runs or shows a method, public or not, by a name that
    # the text does not write: a send, a method object, a macro or a fold,
    # and a value made a block.
    #: (Prism::CallNode) -> bool
    def computes?(node)
      given = node.arguments&.arguments || []
      made = node.block
      each = made.expression if made.is_a?(Prism::BlockArgumentNode)
      return true unless each.nil? || each.is_a?(Prism::SymbolNode) || (each.is_a?(Prism::LocalVariableReadNode) && @blocks.include?(each.name))

      asked = if [ClosedWorld::SENDS, ClosedWorld::TRIES, ClosedWorld::METHOD_OBJECTS].any? { _1.include?(node.name) } then given.first(1)
              elsif LibraryCalls::PASSING.include?(node.name) then given
              else [] #: Array[Prism::Node]
              end
      asked.any? { !(_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::KeywordHashNode)) }
    end

    # Keeps the names that a call by a partly computed name, such as
    # `send("#{key}_at", value)`, can have. Assigned lets such a call pass
    # where none of the names that build an object fits, and the method this
    # reader answers for is not one it knows.
    #: (Prism::CallNode) -> void
    def partly(node)
      name, given = Redefined.sent(node)
      block = node.block
      by = [(given.first if BY_NAME.include?(name) || Redefined::DEFINES.include?(name)), *(given if BY_NAME.include?(node.name)), (block.expression if block.is_a?(Prism::BlockArgumentNode))]
      by.each { @partly << GivenNames.pattern(_1) if _1.is_a?(Prism::InterpolatedStringNode) || _1.is_a?(Prism::InterpolatedSymbolNode) }
    end

    # Whether a lookup names its constant with a literal, which `spelled`
    # holds.
    #: (Prism::CallNode) -> bool
    def literal?(node)
      first = node.arguments&.arguments&.first || node.receiver
      first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
    end

    #: (Prism::ClassNode | Prism::ModuleNode, String) -> void
    def read_body(node, name)
      node.superclass&.then { read(_1, node, nil, :instance) } if node.is_a?(Prism::ClassNode)
      node.body&.then { read(_1, node, name, :body) }
    end

    # Whether the place that reads a class keeps it from going on as a value.
    #: (Prism::Node, Prism::Node?) -> bool
    def kept?(node, parent)
      case parent
      when Prism::CallNode then parent.receiver.equal?(node) && !KEEPERS.include?(parent.name)
      # `def Box.x` and `class << Box` run code with Box as self outside the
      # body that names it, where a self is not known to be Box.
      when Prism::DefNode, Prism::SingletonClassNode then node.is_a?(Prism::SelfNode)
      when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantPathNode, Prism::RescueNode then true
      else false
      end
    end

    #: (Prism::Node) -> bool
    def self.super?(node)
      return true if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)

      node.compact_child_nodes.any? { super?(_1) }
    end
  end
end

# It reads the texts with this one's help, so it comes last.
require_relative "../library_calls"
