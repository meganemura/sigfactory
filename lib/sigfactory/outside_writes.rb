# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "names/ruby_calls"
require_relative "trees"

module Sigfactory
  # Says which instance variables other code may leave without a value while a
  # method of their object runs: `return unless @top; board.clear; show(@top)`,
  # where the board holds the object and calls `card.top = nil`. Guarded
  # follows the calls on self alone. That is enough for a check, which then
  # leaves a finding out, and not for a type, which would be wrong.
  #
  # Other code reaches the object by a method that it calls on a receiver, by
  # a name it holds as a symbol or a string (a callback, a send), or by a block
  # that writes the variable and runs later. A controller is reached by its own
  # code alone, unless that hands self on, or a page or a helper calls a method
  # on `controller`, which a render in the middle of an action runs. A write whose value the checker
  # typed without nil takes no value away.
  #
  # It is pure: the app's Ruby texts, the classes that Assigned read, the
  # controllers, and those writes in; a verdict for a variable out. It knows
  # Prism, and nothing of Steep or files.
  class OutsideWrites
    # A name that a symbol or a string may give a method.
    NAME = /\A[A-Za-z_]\w*[?!=]?\z/ #: Regexp

    # The calls that run the method whose name they are given.
    SENDS = %i[send __send__ public_send try try! method public_method].freeze #: Array[Symbol]

    # The calls that only read the variable whose name they are given.
    READS = %i[instance_variable_get instance_variable_defined?].freeze #: Array[Symbol]

    # What a page, a helper, or a test calls the controller by.
    HOLDERS = %i[@controller @_controller].freeze #: Array[Symbol]

    # The calls that give their receiver on, or run a block on it.
    HANDS = %i[itself presence tap then yield_self instance_exec instance_eval class_exec dup clone].to_set.freeze #: Set[Symbol]

    # The macros of a controller that run a method ahead of its action, or after
    # it, and never while it runs.
    CALLBACKS = /\A(?:prepend_|append_|skip_)?(?:before|after)_action\z/ #: Regexp

    # @rbs @code: Assigned::Code
    # @rbs @controllers: Set[String]
    # @rbs @written: Set[[String, Integer, String]]
    # @rbs @spoken: Set[String]
    # @rbs @published: bool
    # @rbs @helpers: Set[String]
    # @rbs @variables: Set[String]
    # @rbs @blocks: Set[String]
    # @rbs @block_writes: Set[String]
    # @rbs @handed: Set[[String?, Integer?]] -- each def whose code hands self on, by its path and place; no place for a block outside of a def, and no path either for one in a module. A def that code does not hold, as one under a condition or the first of two of a name, stands under the last part of its class's name, with the place 0
    # @rbs @module_defs: Array[Assigned::Def]
    # @rbs @known: Set[[String, Integer]] -- the defs that code holds, by path and place
    # @rbs @open: Hash[[String, String, bool], bool]
    # @rbs @called: Set[String]
    # @rbs @asked: Set[String]
    # @rbs @made: bool
    # @rbs @sent: Set[String] -- the names that a text calls on `controller`
    # @rbs @passed: bool -- whether a text hands `controller` on
    # @rbs @any: bool -- whether one calls a name on it that the text does not give
    # @rbs @revived: bool
    # @rbs @named: Set[String] -- the names that a text calls on a receiver or spells, but for the ones that a controller's callbacks are given
    # @rbs @block_calls: Set[String] -- the names that a block calls on self
    # @rbs @accessors: Set[String] -- the names that a text gives a macro of Ruby's or of a library's that makes writers

    # @rbs code: Assigned::Code
    # @rbs files: Hash[String, String] -- the texts that code was made of
    # @rbs others: Hash[String, String] -- the app's other texts, and the Ruby of its templates
    # @rbs controllers: Set[String]
    # @rbs written: Set[[String, Integer, String]] -- the writes of a value that is not nil, by path, line, and variable
    # @rbs published: bool -- whether code that is not among the texts calls the public methods, as with a gem
    #: (Assigned::Code, Hash[String, String], Hash[String, String], Set[String], Set[[String, Integer, String]], ?published: bool) -> void
    def initialize(code, files, others, controllers, written, published: false)
      @published = published
      @code = code
      @controllers = controllers
      @written = written
      @spoken = Set.new
      @helpers = Set.new
      @variables = Set.new
      @blocks = Set.new
      @block_writes = Set.new
      @handed = Set.new
      @module_defs = []
      @known = Set.new
      code.classes.each_value { |body| body.defs.each_value { |one| @known << [one.path, one.node.location.start_offset] } }
      @called = Set.new
      @asked = Set.new
      @made = false
      @sent = Set.new
      @passed = false
      @any = false
      @revived = false
      @named = Set.new
      @block_calls = Set.new
      @accessors = Set.new
      @open = {}
      # The strings given to a method of another object, each with that
      # method's name and the place among the arguments.
      told = [] #: Array[[String, String, Integer]]
      defs = {} #: Hash[String, Array[Prism::DefNode]]
      files.merge(others).each { |path, text| read(path, Trees.of(text).value, told, defs) }
      told.each { |word, method, at| @named << word unless defs.fetch(method, []).then { |all| all.any? && all.all? { |one| shows_alone?(one, at) } } }
    end

    # Whether code outside the object may take the variable's value away while
    # one of its methods runs.
    # @rbs owner: String
    # @rbs name: String
    # @rbs any: bool -- whether a write of another value counts too
    #: (String, String, ?any: bool) -> bool
    def open?(owner, name, any: false)
      key = [owner, name, any] #: [String, String, bool]
      @open.fetch(key) { @open[key] = @variables.include?(name) || (any ? @block_writes : @blocks).include?(name) || reached?(owner, name, any) }
    end

    # Whether the variable keeps its value while a call of the object's own
    # method runs, whatever that call reaches: a query loads a record, whose
    # callback may hold the object, or it runs a block that subscribes to it.
    # Nothing here asks who holds the object, so a method that writes the
    # variable may be named in no way but by the object's own calls, outside
    # of a block, and by its callbacks.
    # @rbs owner: String
    # @rbs name: String
    #: (String, String) -> bool
    def still?(owner, name)
      return false if open?(owner, name, any: true)

      emptying = emptying(own_defs(owner), name, true)
      # `comment.user = one` writes a variable only where Ruby makes the writer.
      plain = name.delete_prefix("@")
      emptying.delete("#{plain}=") unless @accessors.include?(plain)
      !emptying.intersect?(@named) && !emptying.intersect?(@block_calls) && emptying.none? { RubyCalls.may_call?(_1.to_sym) }
    end

    # Whether some code may take a response back, so that a request that a
    # callback has answered goes on to its action.
    #: () -> bool
    def revived? = @revived

    # Whether a block, which may run at any time, takes the variable's value
    # away.
    # @rbs name: String
    #: (String) -> bool
    def block?(name) = @blocks.include?(name)

    # Whether a text calls a method of the name on a receiver.
    # @rbs name: String
    #: (String) -> bool
    def spoken?(name) = @spoken.include?(name)

    # Whether other code may run an action of a controller by a call of its
    # name, with no callback ahead of it. A name such as `create` is called
    # on records all over an app, so a call counts only where other code can
    # hold a controller: one is made in a text, or hands self on. A call on
    # what is named a controller always counts.
    # @rbs owner: String
    # @rbs name: String
    #: (String, String) -> bool
    def runs?(owner, name)
      return true if @asked.include?(name)

      @called.include?(name) && (@made || !alone?(owner, (@code.family(owner) | @code.chain(owner)).filter_map { @code.classes.fetch(_1, nil) }))
    end

    private

    # Reads what a text calls on a receiver, the names it spells, the variables
    # its blocks empty, the files that hand self on, and the defs of modules.
    # @rbs path: String
    # @rbs root: Prism::Node
    # @rbs told: Array[[String, String, Integer]]
    # @rbs defs: Hash[String, Array[Prism::DefNode]]
    #: (String, Prism::Node, Array[[String, String, Integer]], Hash[String, Array[Prism::DefNode]]) -> void
    def read(path, root, told, defs)
      pending = [[root, false, nil, false, [[path, nil]]]] #: Array[[Prism::Node, bool, String?, bool, Array[[String?, Integer?]]]]
      asked = Set.new.compare_by_identity #: Set[Prism::Node]
      receivers = Set.new.compare_by_identity #: Set[Prism::Node]
      given = Set.new.compare_by_identity #: Set[Prism::Node]
      pending.each do |node, block, in_class, object, within|
        on = nil #: Prism::Node?
        @revived ||= revives?(node)
        @passed ||= holder?(node) && !receivers.include?(node)
        case node
        when Prism::CallNode
          on = node.receiver
          asked.merge((node.arguments&.arguments || []).first(1)) if READS.include?(node.name)
          given.merge(parts(node.arguments)) if on.nil? && node.arguments && CALLBACKS.match?(node.name)
          @named.merge(node.arguments.slice.scrub.split(/[^\w?!=]+/)) if node.arguments && node.name.end_with?("eval")
          if on && !on.is_a?(Prism::SelfNode)
            @spoken << node.name.to_s
            @named << node.name.to_s
            (node.arguments&.arguments || []).each_with_index do |each, at|
              break if each.is_a?(Prism::SplatNode)
              next unless each.is_a?(Prism::StringNode)

              told << [each.unescaped.scrub, node.name.to_s, at]
              given << each
            end
          elsif block
            @block_calls << node.name.to_s
          end
          called(node, on) if on && !on.is_a?(Prism::SelfNode)
          if on && holder?(on)
            receivers << on
            sent(node)
          end
          @helpers.merge(literals(node)) if node.name == :helper_method
          @accessors.merge(literals(node)) if node.name.match?(/attr|accessor|writer/)
        when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode
          on = node.receiver
          @spoken << node.read_name.to_s << node.write_name.to_s unless on.nil? || on.is_a?(Prism::SelfNode)
          @named << node.read_name.to_s << node.write_name.to_s
          @sent << node.read_name.to_s << node.write_name.to_s if on && holder?(on)
        when Prism::CallTargetNode
          on = node.receiver
          @spoken << node.name.to_s unless on.is_a?(Prism::SelfNode)
          @named << node.name.to_s
          @sent << node.name.to_s if holder?(on)
        when Prism::SymbolNode, Prism::StringNode
          spelled(node.unescaped) unless asked.include?(node)
          @named << node.unescaped.scrub unless given.include?(node)
        when Prism::SelfNode then @handed.merge(within) if object
        when Prism::BlockNode, Prism::LambdaNode then block = object = true
        when Prism::ClassNode, Prism::SingletonClassNode
          in_class = node.is_a?(Prism::ClassNode) ? node.constant_path.slice[/\w+\z/].to_s : in_class.to_s
          object = false
          within = [[path, nil]] #: Array[[String?, Integer?]]
        when Prism::ModuleNode
          in_class = nil
          object = false
          within = [[nil, nil]] #: Array[[String?, Integer?]]
        when Prism::DefNode
          (defs[node.name.to_s] ||= []) << node
          @module_defs << Assigned::Def.new(node:, path:, visibility: :public) if !in_class && node.receiver.nil?
          block = false
          object = node.receiver.nil?
          # A block in a method of the class itself, as `included do` in one,
          # may still run on other objects.
          within = within.reject { |_, at| at.nil? } if node.receiver.nil?
          place = [path, node.location.start_offset] #: [String?, Integer?]
          within += [place]
          apart = [in_class, 0] #: [String?, Integer?]
          within += [apart] if in_class && node.receiver.nil? && !@known.include?([path, node.location.start_offset])
          on = node.receiver
        end
        if block
          @blocks.merge(emptied(path, node))
          @block_writes.merge(emptied(path, node, any: true))
        end
        node.compact_child_nodes.each { |child| pending << [child, block, in_class, object, within] unless child.equal?(on) && on.is_a?(Prism::SelfNode) }
      end
    end

    # Whether a def does no more with a parameter than to write it into a
    # sentence, so a name that it is given stays a word: `"no #{what} here"`.
    # @rbs node: Prism::DefNode
    # @rbs at: Integer
    #: (Prism::DefNode, Integer) -> bool
    def shows_alone?(node, at)
      taken = node.parameters&.requireds&.at(at)
      return false unless taken.is_a?(Prism::RequiredParameterNode)

      nodes = parts(node)
      sentences = nodes.filter_map { |each| each if each.is_a?(Prism::InterpolatedStringNode) && each.parts.any? { |part| part.is_a?(Prism::StringNode) && part.unescaped.include?(" ") } }
      shown = Set.new.compare_by_identity #: Set[Prism::Node]
      sentences.each { |each| each.parts.each { |part| shown.merge(part.statements&.body || []) if part.is_a?(Prism::EmbeddedStatementsNode) } }
      nodes.none? do |each|
        case each
        when Prism::LocalVariableReadNode then each.name == taken.name && !shown.include?(each)
        when Prism::ForwardingSuperNode then true
        when Prism::CallNode then each.name == :binding || each.name.end_with?("eval")
        else false
        end
      end
    end

    # The node and all below it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def parts(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
    end

    # Whether the node names what holds the response of a controller, or
    # what asks for it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def revives?(node)
      case node
      when Prism::CallNode, Prism::CallTargetNode then node.name == :response_body=
      when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then node.write_name == :response_body=
      when Prism::DefNode then %i[performed? response_body response_body=].include?(node.name)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableAndWriteNode then node.name == :@_response_body
      when Prism::SymbolNode, Prism::StringNode then %w[performed? response_body response_body= @_response_body].include?(node.unescaped)
      else false
      end
    end

    # The names that a call on a receiver runs, and whether it makes a
    # controller.
    # @rbs node: Prism::CallNode
    # @rbs on: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> void
    def called(node, on)
      names = [node.name.to_s, *(literals(node).take(1) if SENDS.include?(node.name))] #: Array[String]
      @called.merge(names)
      return unless on.slice.scrub.match?(/controller\w*(?:\(\))?\z/i)

      @asked.merge(names)
      @made = true if %i[new allocate].include?(node.name)
    end

    # Whether the node names the controller of a page, `controller` or
    # `view.controller`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def holder?(node)
      case node
      when Prism::CallNode then node.name == :controller && node.arguments.nil? && node.block.nil?
      when Prism::InstanceVariableReadNode then HOLDERS.include?(node.name)
      else false
      end
    end

    # Keeps what a call on `controller` runs.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def sent(node)
      @sent << node.name.to_s
      @passed = true if HANDS.include?(node.name)
      @any = true if node.block
      return unless SENDS.include?(node.name)

      first = node.arguments&.arguments&.first
      first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? @sent << first.unescaped : @any = true
    end

    # @rbs text: String
    #: (String) -> void
    def spelled(text)
      name = text.scrub
      # The text of a page, as `render_to_string(inline: "...")` takes.
      @sent.merge(name.split(/[^\w?!=]+/)) if name.match?(/controller\W/)
      if name.match?(NAME) then @spoken << name
      elsif name.start_with?("@") then @variables << name
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def literals(node) = (node.arguments&.arguments || []).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }

    # The variables that the node itself may leave without a value.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs any: bool -- whether a write of another value counts too
    #: (String, Prism::Node, ?any: bool) -> Array[String]
    def emptied(path, node, any: false)
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
           Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        name = node.name.to_s
        !any && @written.include?([path, node.location.start_line, name]) ? [] : [name]
      else []
      end
    end

    # Whether a method that may empty the variable can be called on the object
    # from elsewhere.
    # @rbs owner: String
    # @rbs name: String
    # @rbs any: bool
    #: (String, String, bool) -> bool
    def reached?(owner, name, any)
      defs = own_defs(owner)
      emptying = emptying(defs, name, any)
      if alone?(owner, own_classes(owner))
        return true if @any && defs.any? { emptying.include?(_1.node.name.to_s) }

        return emptying.intersect?(@helpers) || emptying.intersect?(@sent) || (@passed && emptying.intersect?(@spoken))
      end

      return true if @published && defs.any? { emptying.include?(_1.node.name.to_s) && _1.visibility == :public }

      emptying.intersect?(@spoken) || emptying.any? { RubyCalls.may_call?(_1.to_sym) }
    end

    # @rbs owner: String
    #: (String) -> Array[Assigned::Body]
    def own_classes(owner) = (@code.family(owner) | @code.chain(owner)).filter_map { @code.classes.fetch(_1, nil) }

    # @rbs owner: String
    #: (String) -> Array[Assigned::Def]
    def own_defs(owner) = own_classes(owner).flat_map { _1.defs.values } + @module_defs

    # The names of the methods that may empty the variable, themselves or
    # through a call on self.
    # @rbs defs: Array[Assigned::Def]
    # @rbs name: String
    # @rbs any: bool
    #: (Array[Assigned::Def], String, bool) -> Set[String]
    def emptying(defs, name, any)
      emptying = Set["#{name.delete_prefix("@")}="] #: Set[String]
      calls = {} #: Hash[Assigned::Def, Set[String]]
      defs.each do |found|
        nodes = parts(found.node)
        # Nothing holds the object before initialize ends but what it is
        # handed to, and no read of another method comes ahead of that.
        emptying << found.node.name.to_s if found.node.name != :initialize && nodes.any? { emptied(found.path, _1, any:).include?(name) }
        calls[found] = nodes.filter_map { |node| node.name.to_s if node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) }.to_set
      end
      loop do
        size = emptying.size
        calls.each { |found, names| emptying << found.node.name.to_s if emptying.intersect?(names) }
        break if emptying.size == size
      end
      emptying
    end

    # Whether the objects are all controllers whose code hands self to nobody.
    # @rbs owner: String
    # @rbs classes: Array[Assigned::Body]
    #: (String, Array[Assigned::Body]) -> bool
    def alone?(owner, classes)
      return false unless @code.family(owner).all? { @controllers.include?(_1) }

      own = classes.flat_map { _1.defs.values }
      # A block outside of a def may run on the objects of the class that its
      # file writes, and one in a module on those of any class. A def of a
      # module, or at the top of a file, counts by itself: the rest of its file
      # may be about other objects.
      return false if @handed.include?([nil, nil]) || own.any? { @handed.include?([_1.path, nil]) }
      return false if (@code.family(owner) | @code.chain(owner)).any? { @handed.include?([_1[/\w+\z/], 0]) }

      (own + @module_defs).none? { @handed.include?([_1.path, _1.node.location.start_offset]) }
    end
  end
end
