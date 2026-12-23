# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "given_names"

module Sigfactory
  # Pure: the app's Ruby texts in, the methods whose value no code reads,
  # out. `-> void` says that much and no more: it names no class, and it
  # takes the place of an untyped result alone.
  #
  # The rule is an allowlist (SIGFACTORY_VOID_RESULTS=1, off by default),
  # over each place that names the method, on any receiver. The value is
  # dropped where the call is a statement with another after it, where it is
  # what a def gives whose own value is dropped, and where the method is a
  # plain symbol of a callback macro of Rails. Every other place reads it:
  # a condition, an argument, a variable, the end of a block, a string or a
  # symbol of the name, a template. A name that is computed may be any
  # method that the call can run, by its class, its arguments, and whether
  # it is private, but for a parameter whose callers all spell it.
  #
  # Rails drops what an action gives, so an action needs no caller, and only
  # the places that can reach it on the controller itself count, since
  # `create` and `update` are names that every app reads somewhere. It asks
  # the caller for the methods and for which owners share an object, and
  # knows Prism and nothing of Steep or files.
  class VoidResults
    # A place that names a method. how is "dropped", "read", "given" (it is
    # what the def at line gives), or "symbol". owner is the class self is
    # of there, or the one the checker gave the receiver, NONE for a value
    # that is no object of the app's, and ANY where nothing shows it. counts
    # is how many positional arguments the call may pass, nil where that is
    # not shown, and open says that it reaches public methods alone.
    Place = Data.define(
      :name, #: String
      :how, #: String
      :path, #: String
      :line, #: Integer?
      :owner, #: String?
      :counts, #: Array[Integer]?
      :open #: bool
    )

    # A method the caller asks about: where its defs open, whether it may be
    # void as far as its types and its family go, whether it is private or
    # protected, and whether Rails runs it as an action, and inside which
    # around callbacks.
    Asked = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :places, #: Array[[String, Integer]]
      :hidden, #: bool
      :action, #: bool
      :arounds #: Array[String]
    )

    # The macros of Rails that run each symbol they take and drop its value,
    # by the module that a class holds where they are Rails' own.
    ACTION = "AbstractController::Callbacks" #: String
    RECORD = "ActiveRecord::Callbacks" #: String
    JOB = "ActiveJob::Callbacks" #: String
    MACROS = {
      ACTION => %w[before_action after_action around_action prepend_before_action prepend_after_action prepend_around_action
                   append_before_action append_after_action append_around_action],
      RECORD => %w[before_validation after_validation before_save around_save after_save before_create around_create after_create
                   before_update around_update after_update before_destroy around_destroy after_destroy after_initialize after_find after_touch
                   before_commit after_commit after_create_commit after_update_commit after_destroy_commit after_save_commit after_rollback validate],
      JOB => %w[before_enqueue around_enqueue after_enqueue before_perform around_perform after_perform]
    }.freeze #: Hash[String, Array[String]]
    HOSTS = MACROS.flat_map { |host, names| names.map { [_1, host] } }.to_h.freeze #: Hash[String, String]

    # The options of those macros that name actions and run nothing.
    ACTIONS = %w[only except].freeze #: Array[String]
    # The calls whose first argument names a template or an action.
    RENDERS = %w[render redirect_to].freeze #: Array[String]
    SENDS = %w[send __send__ public_send try try! method public_method instance_method public_instance_method].freeze #: Array[String]
    ANY = "*" #: String
    NONE = "-" #: String
    # Of those, the ones that reach no private method.
    OPEN = %w[public_send try try! public_method public_instance_method].freeze #: Array[String]
    # More arguments than a call writes.
    MANY = 1_000_000 #: Integer
    # Those that hand the method on, to be called with any arguments.
    HANDED = %w[method public_method instance_method public_instance_method alias_method].freeze #: Array[String]
    # The classes that say nothing of an object.
    ROOTS = %w[::Object ::BasicObject ::Kernel].freeze #: Array[String]
    EVALS = %w[eval class_eval module_eval instance_eval].freeze #: Array[String]
    # The calls whose block runs on another self.
    MOVES = %w[instance_eval instance_exec class_eval class_exec module_eval module_exec].freeze #: Array[String]
    # The methods of a library that take a method's name besides the sends.
    NAMED = [*SENDS, *EVALS, *HOSTS.keys, "alias_method", "alias_attribute", "define_method", "define_singleton_method", "delegate", "delegate_missing_to",
             "def_delegator", "def_delegators", "def_instance_delegator", "def_instance_delegators", "helper_method", "set_callback", "tap", "then"].freeze #: Array[String]

    # What the walk is in: the class or module written around it, the line
    # of the def, its name, the def, whether it is directly in a class body, and
    # whether a block is around it in the def.
    Frame = Data.define(
      :owner, #: String?
      :line, #: Integer?
      :name, #: String?
      :node, #: Prism::DefNode?
      :body, #: bool
      :block #: bool
    )

    TOP = Frame.new(owner: nil, line: nil, name: nil, node: nil, body: false, block: false) #: Frame

    # @rbs @path: String
    # @rbs @found: Array[Place]
    # @rbs @kept: Set[Integer]
    # @rbs @defined: Set[String]
    # @rbs @computed: Array[Place]
    # @rbs @parts: Set[Regexp]
    # @rbs @texts: Hash[String, String]
    # @rbs @holds: ^(String, String) -> bool
    # @rbs @types: Hash[[String, Integer, String], Array[String]]
    # @rbs @shapes: Hash[[String, Integer], Range[Integer]]
    # @rbs @calls: Hash[String, Array[Prism::CallNode]]
    # @rbs @words: Set[String]
    # @rbs @prose: Set[String]
    # @rbs @spelled: Array[[Prism::DefNode, String?, Place]]
    # @rbs @opened: Hash[[String, Integer], Integer]
    # @rbs @jobs: Array[String]
    # @rbs @named: Hash[String, Array[Place]]
    # @rbs @yields: Hash[String, Array[String]]
    # @rbs @above: Hash[String, String?]

    # texts are the app's Ruby, checked or not; pages the Ruby that its
    # templates compile to; words the texts that are not read as code; holds says whether a class of the app
    # holds a module of Rails.
    # @rbs texts: Hash[String, String]
    # @rbs pages: Hash[String, String]
    # @rbs words: Array[String]
    # @rbs holds: ^(String, String) -> bool
    # @rbs types: Hash[[String, Integer, String], Array[String]] -- by the path, line, and name of a call, what the checker gave its receivers
    #: (Hash[String, String], Hash[String, String], Array[String], ^(String, String) -> bool, ?Hash[[String, Integer, String], Array[String]]) -> void
    def initialize(texts, pages, words, holds, types = {})
      @texts = texts
      @holds = holds
      @types = types
      @shapes = {}
      @calls = {}
      @words = Set.new
      @prose = Set.new
      @spelled = []
      @opened = Hash.new(0)
      @jobs = []
      @path = ""
      @found = []
      @computed = []
      @kept = Set.new
      @parts = Set.new
      @yields = {}
      @above = {}
      trees = texts.transform_values { Prism.parse(_1).value }
      @defined = Set.new
      trees.each { |path, tree| defined_in(path, tree) }
      trees.each do |path, tree|
        @path = path
        @kept = Set.new
        walk(tree, "dropped", TOP)
      end
      # Action View may take what a template ends with for its text.
      pages.each do |path, text|
        @path = path
        @kept = Set.new
        walk(Prism.parse(text).value.statements, "read", TOP)
      end
      words.each do |text|
        text.scan(/[a-zA-Z_]\w*[?!]?/).uniq.each do |word|
          @prose << word.to_s
          note(word.to_s, "read", nil, TOP)
        end
      end
      @named = @found.group_by(&:name)
    end

    # The methods whose value nobody reads: the largest set in which each
    # one is only read by another of the set, since a ring of methods that
    # give each other's value gives it to nobody.
    # @rbs asked: Array[Asked]
    # @rbs related: ^(String?, String) -> bool
    #: (Array[Asked], ^(String?, String) -> bool) -> Array[Asked]
    def dropped(asked, related)
      unspelled(related)
      left = asked.select { |method| candidate?(method, related) }
      loop do
        lines = left.flat_map(&:places).to_set
        kept = left.select { |method| places(method, related).all? { |place| place.how != "given" || lines.include?([place.path, place.line]) } }
        return kept if kept.size == left.size

        left = kept
      end
    end

    private

    # Whether every place but those at the end of a def drops the value.
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    #: (Asked, ^(String?, String) -> bool) -> bool
    def candidate?(method, related)
      return false if method.places.empty? || built?(method.name) || method.places.any? { @opened[_1] > 1 }
      return false if method.name == "perform" && !@jobs.all? { handed?(_1) }
      return false if method.action && !(method.arounds.all? { handed?(_1) } && %w[process_action send_action].all? { |name| !@defined.include?(name) || passed?(name) })

      found = places(method, related)
      return false if !method.action && found.none? { reaches?(_1.owner, method.owner, related) }
      return false if found.any? { !%w[dropped given].include?(_1.how) }

      # A computed name may be any method of its receiver.
      @computed.none? { |place| (!method.action || at_home?(place)) && takes?(method, place) && reaches?(place.owner, method.owner, related) }
    end

    # Takes the names that a def's callers spell away where a computed name
    # may call that def too, with another name.
    # @rbs related: ^(String?, String) -> bool
    #: (^(String?, String) -> bool) -> void
    def unspelled(related)
      loop do
        lost, @spelled = @spelled.partition do |method, owner, _|
          shape = shape(method)
          built?(method.name.to_s) || @prose.include?(method.name.to_s) ||
            @computed.any? { |other| (other.counts.nil? || other.counts.any? { shape.cover?(_1) }) && (owner.nil? || reaches?(other.owner, owner, related)) }
        end
        return if lost.empty?

        @computed.concat(lost.map(&:last))
      end
    end

    # Whether the call may run the method: a call with a receiver runs no
    # private one, and Ruby raises where the arguments are too many or few.
    # @rbs method: Asked
    # @rbs place: Place
    #: (Asked, Place) -> bool
    def takes?(method, place)
      return false if place.open && method.hidden

      counts = place.counts
      counts.nil? || method.places.any? { |at| (shape = @shapes[at]).nil? || counts.any? { shape.cover?(_1) } }
    end

    # How many positional arguments a def takes.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Range[Integer]
    def shape(node)
      parameters = node.parameters
      return 0..0 if parameters.nil?

      least = parameters.requireds.size + parameters.posts.size
      return least..MANY if parameters.rest || parameters.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      least..(least + parameters.optionals.size)
    end

    # The places that may be a call of the method. Those of an action are
    # the ones where an object of its class may stand,
    # super in a def under it, and the symbols there: what an order answers
    # by the name `create` says nothing of it.
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    #: (Asked, ^(String?, String) -> bool) -> Array[Place]
    def places(method, related)
      found = @named.fetch(method.name, []).select { takes?(method, _1) }
      return found unless method.action

      found.select { |place| at_home?(place) && !place.owner.to_s.start_with?("singleton(") && reaches?(place.owner, method.owner, related) }
    end

    # Whether self may be a controller at the place: outside every class and
    # def, and in a template, it is none.
    # @rbs place: Place
    #: (Place) -> bool
    def at_home?(place) = !place.owner.nil? || !place.line.nil?

    # Whether self may answer with the owner's methods in the class or
    # module named. One that the caller does not know, as in a test, may
    # where the class it is written under does.
    # @rbs name: String?
    # @rbs owner: String
    # @rbs related: ^(String?, String) -> bool
    # @rbs seen: Array[String]
    #: (String?, String, ^(String?, String) -> bool, ?Array[String]) -> bool
    def reaches?(name, owner, related, seen = [])
      return true if name.nil? || name == ANY || seen.include?(name)
      return false if name == NONE

      name = name.delete_prefix("singleton(").delete_suffix(")")
      return related.call(name, owner) unless @above.key?(name) && !related.call(name, name)

      above = @above[name]
      above ? reaches?(above, owner, related, [*seen, name]) : false
    end

    # Whether an around callback of the app drops what the action gives it,
    # or gives it back to Rails, which drops it.
    # @rbs name: String
    #: (String) -> bool
    def handed?(name) = @defined.include?(name) && !@yields.fetch(name, []).include?("read")

    # The same of an override of Rails' own method that runs an action.
    # @rbs name: String
    #: (String) -> bool
    def passed?(name) = @named.fetch(name, []).all? { _1.how != "read" && _1.how != "symbol" }

    # Whether a text makes a method's name out of parts, as
    # a prefix and a value, that may give this one.
    # @rbs name: String
    #: (String) -> bool
    def built?(name) = @parts.any? { |part| name.match?(part) }

    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> void
    def defined_in(path, node)
      queue = [node] #: Array[Prism::Node]
      while (part = queue.shift)
        queue.concat(part.compact_child_nodes)
        case part
        when Prism::DefNode
          @defined << part.name.to_s
          @opened[[path, part.location.start_line]] += 1
          @shapes[[path, part.location.start_line]] = shape(part)
          # super may hand on another name than the callers write.
          @words << part.name.to_s if GivenNames.super?(part)
        when Prism::CallNode then (@calls[part.name.to_s] ||= []) << part
        when Prism::SymbolNode, Prism::StringNode then @words << part.unescaped.scrub
        end
      end
    end

    # @rbs name: String
    # @rbs how: String
    # @rbs line: Integer?
    # @rbs frame: Frame
    # @rbs counts: Array[Integer]?
    # @rbs open: bool
    #: (String, String, Integer?, Frame, ?counts: Array[Integer]?, ?open: bool) -> void
    def note(name, how, line, frame, counts: nil, open: false)
      # Two defs on a line cannot be told apart.
      how = "read" if how == "given" && line && @opened[[@path, line]] > 1
      @found << Place.new(name: name, how: how, path: @path, line: line, owner: frame.owner, counts: counts, open: open)
    end

    # Reads a node whose value has the fate that how says.
    # @rbs node: Prism::Node?
    # @rbs how: String
    # @rbs frame: Frame
    #: (Prism::Node?, String, Frame) -> void
    def walk(node, how, frame)
      case node
      when nil then nil
      when Prism::ProgramNode then all(node.statements.body, "dropped", frame)
      when Prism::StatementsNode
        all(node.body[...-1] || [], "dropped", frame)
        walk(node.body.last, how, frame)
      when Prism::ParenthesesNode then walk(node.body, how, frame)
      when Prism::ClassNode, Prism::ModuleNode
        walk(node.superclass, "read", frame) if node.is_a?(Prism::ClassNode)
        name = node.constant_path.slice
        inner = name.start_with?("::") || frame.owner.nil? ? "::#{name.delete_prefix("::")}" : "#{frame.owner}::#{name}"
        # A module may be mixed into any class, so it is not in the list.
        @above[inner] = node.superclass&.slice&.then { "::#{_1.delete_prefix("::")}" } if node.is_a?(Prism::ClassNode) && (node.superclass || !@above.key?(inner))
        body(node.body, Frame.new(owner: inner, line: nil, name: nil, node: nil, body: true, block: false))
      when Prism::SingletonClassNode
        walk(node.expression, "read", frame)
        body(node.body, frame.with(line: nil, name: nil, node: nil, body: false, block: false))
      when Prism::DefNode
        inner = frame.with(line: node.location.start_line, name: node.name.to_s, node: node, body: false, block: false)
        walk(node.receiver, "read", frame)
        # A block with a name can be called, kept, and handed on.
        (@yields[node.name.to_s] ||= []) << "read" if node.parameters&.block
        walk(node.parameters, "read", inner)
        # Ruby gives the new object and never what initialize gives.
        walk(node.body, node.name == :initialize ? "dropped" : "given", inner)
      when Prism::ReturnNode
        values = node.arguments&.arguments || []
        # A block may become a method or a lambda, and then its return gives
        # the value to whoever runs it.
        fate = "read"
        fate = frame.name == "initialize" ? "dropped" : "given" if frame.line && !frame.block
        values.size == 1 ? walk(values.first, fate, frame) : all(values, "read", frame)
      when Prism::IfNode
        walk(node.predicate, "read", frame)
        walk(node.statements, how, frame)
        walk(node.subsequent, how, frame)
      when Prism::UnlessNode
        walk(node.predicate, "read", frame)
        walk(node.statements, how, frame)
        walk(node.else_clause, how, frame)
      when Prism::ElseNode then walk(node.statements, how, frame)
      when Prism::CaseNode, Prism::CaseMatchNode
        walk(node.predicate, "read", frame)
        node.conditions.each do |each|
          statements = each.is_a?(Prism::WhenNode) || each.is_a?(Prism::InNode) ? each.statements : nil
          all(each.compact_child_nodes - [statements].compact, "read", frame)
          walk(statements, how, frame)
        end
        walk(node.else_clause, how, frame)
      when Prism::BeginNode
        walk(node.statements, node.else_clause ? "dropped" : how, frame)
        walk(node.rescue_clause, how, frame)
        walk(node.else_clause, how, frame)
        body(node.ensure_clause&.statements, frame)
      when Prism::RescueNode
        all(node.exceptions, "read", frame)
        walk(node.reference, "read", frame)
        walk(node.statements, how, frame)
        walk(node.subsequent, how, frame)
      when Prism::RescueModifierNode
        walk(node.expression, how, frame)
        walk(node.rescue_expression, how, frame)
      when Prism::WhileNode, Prism::UntilNode
        walk(node.predicate, "read", frame)
        body(node.statements, frame)
      when Prism::LambdaNode
        all(node.compact_child_nodes, "read", frame.with(body: false, block: true))
      when Prism::BlockNode then all(node.compact_child_nodes, "read", frame.with(body: false, block: true))
      when Prism::SuperNode, Prism::ForwardingSuperNode
        frame.name ? note(frame.name, how, frame.line, frame) : @computed << Place.new(name: "super", how: how, path: @path, line: nil, owner: frame.owner, counts: nil, open: false)
        all(node.compact_child_nodes, "read", frame)
      when Prism::YieldNode
        (@yields[frame.name.to_s] ||= []) << how
        walk(node.arguments, "read", frame)
      when Prism::CallNode then call(node, how, frame)
      when Prism::SymbolNode then literal(node.unescaped, frame)
      when Prism::StringNode
        text = node.unescaped.scrub
        literal(text, frame) if text.match?(/\A[a-zA-Z_]\w*[?!=]?\z/)
      when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        made(node) unless @kept.include?(node.location.start_offset)
        # A string written in pieces side by side is one string.
        node.parts.each { @kept << _1.location.start_offset if _1.is_a?(Prism::InterpolatedStringNode) }
        all(node.compact_child_nodes, "read", frame)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
        places_of(node.receiver, node.read_name.to_s, node.location.start_line, frame).each { note(node.read_name.to_s, "read", nil, _1) }
        all(node.compact_child_nodes, "read", frame)
      else all(node.compact_child_nodes, "read", frame.with(body: false))
      end
    end

    # A name written as a symbol or a string, in a class or a def, may be
    # sent to an object of any class.
    # @rbs name: String
    # @rbs frame: Frame
    #: (String, Frame) -> void
    def literal(name, frame) = note(name, "symbol", nil, frame.owner || frame.line ? frame.with(owner: ANY) : frame)

    # @rbs nodes: Array[Prism::Node]
    # @rbs how: String
    # @rbs frame: Frame
    #: (Array[Prism::Node], String, Frame) -> void
    def all(nodes, how, frame) = nodes.each { walk(_1, how, frame) }

    # The statements of a body whose value nobody takes.
    # @rbs node: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> void
    def body(node, frame) = walk(node, "dropped", frame)

    # @rbs node: Prism::CallNode
    # @rbs how: String
    # @rbs frame: Frame
    #: (Prism::CallNode, String, Frame) -> void
    def call(node, how, frame)
      name = node.name.to_s
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      given = node.arguments&.arguments || []
      kept(node, given) if (own || constant?(node.receiver)) && !frame.body
      on = places_of(node.receiver, name, node.location.start_line, frame)
      counts = counted(given)
      on.each do |place|
        note(name, how, frame.line, place, counts: counts, open: !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode))
        # perform_now gives what perform gives.
        note("perform", how, frame.line, place) if name == "perform_now"
      end
      walk(node.receiver, "read", frame)
      chosen = name == "alias_method" ? given[1] : (given.first if SENDS.include?(name))
      if chosen && (how != "dropped" || name == "alias_method")
        named(chosen, on, HANDED.include?(name) ? nil : counts&.map { _1 - 1 }, OPEN.include?(name), frame)
      end
      made(node) if name == "+" && !@kept.include?(node.location.start_offset)
      run(given.first, frame) if EVALS.include?(name) || (name == "new" && node.receiver&.slice.to_s.delete_prefix("::") == "ERB")
      @jobs.concat(node.block ? [""] : given.grep_v(Prism::KeywordHashNode).map { _1.is_a?(Prism::SymbolNode) ? _1.unescaped : "" }) if name == "around_perform"
      if own && callbacks?(name, frame)
        given.each { registered(_1, frame) }
      elsif own && RENDERS.include?(name) && !@defined.include?(name)
        first = given.first
        given = given.drop(1) if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
        given.each { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.each { |pair| option(pair, ["action"], frame) } : walk(part, "read", frame.with(body: false)) }
      elsif own && name == "rescue_from" && frame.body && holds?(frame, ACTION)
        given.each { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.each { |pair| option(pair, ["with"], frame) } : walk(part, "read", frame) }
      elsif own && frame.body && holds?(frame, ACTION)
        # `only:` and `except:` name actions to a macro of the app or a gem
        # too, as `rate_limit only: :create`.
        given.each { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.each { |pair| option(pair, ACTIONS, frame) } : walk(part, "read", frame.with(body: false)) }
      else
        all(given, "read", frame.with(body: false))
      end
      # The block of a concern's `included` runs in the body of each class
      # that includes it.
      block = node.block
      if own && name == "included" && given.empty? && frame.body && block.is_a?(Prism::BlockNode) && block.parameters.nil? && !@defined.include?(name)
        body(block.body, frame)
      else
        walk(block, "read", MOVES.include?(name) ? frame.with(owner: ANY, body: false) : frame.with(body: false))
      end
    end

    # The frames that say whose method a call by the name may run: self's,
    # one for each class the checker gave the receivers of that name on the
    # line, or ANY.
    # @rbs receiver: Prism::Node?
    # @rbs name: String
    # @rbs line: Integer
    # @rbs frame: Frame
    #: (Prism::Node?, String, Integer, Frame) -> Array[Frame]
    def places_of(receiver, name, line, frame)
      return [frame] if receiver.nil? || receiver.is_a?(Prism::SelfNode)

      @types.fetch([@path, line, name], [ANY]).flat_map { classes(_1) }.uniq.map { frame.with(owner: _1) }
    end

    # The classes a type names, ANY for one that may be an object of any.
    # @rbs type: String
    #: (String) -> Array[String]
    def classes(type)
      plain = type.dup
      nil while plain.gsub!(/\[[^\[\]]*\]/, "")
      plain = plain[1...-1].to_s if plain.start_with?("(")
      plain.split(" | ").map do |arm|
        case arm
        when *ROOTS then ANY
        when /\A(?:::[A-Z]\w*)+\z/, /\Asingleton\((?:::[A-Z]\w*)+\)\z/ then arm
        when "nil", "bool", "true", "false", "", /\A(?::[^:]|["\d-])/ then NONE
        else ANY
        end
      end
    end

    # A name that is no plain symbol or string, given to a send. One with a
    # part that the text writes may be any that fits it, on any object, and
    # another any method of the receiver.
    # @rbs node: Prism::Node
    # @rbs on: Array[Frame]
    # @rbs counts: Array[Integer]?
    # @rbs open: bool
    # @rbs frame: Frame
    #: (Prism::Node, Array[Frame], Array[Integer]?, bool, Frame) -> void
    def named(node, on, counts, open, frame)
      return if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

      text = pieces(node)
      return @parts << /\A#{text}\z/ if text.match?(/\w/)

      places = on.map { Place.new(name: "", how: "read", path: @path, line: _1.line, owner: _1.owner, counts: counts, open: open) }
      names = spelled(node, frame)
      return @computed.concat(places) if names.nil?

      names.each { |name| on.each { |at| note(name, "read", nil, at, counts: counts, open: open) } }
      method = frame.node
      places.each { @spelled << [method, frame.owner, _1] } if method
    end

    # How many positional arguments a call may pass: keywords are one where
    # the method takes none, and nil where a splat is among them.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Integer]?
    def counted(given)
      return nil if given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      given.last.is_a?(Prism::KeywordHashNode) ? [given.size - 1, given.size] : [given.size]
    end

    # The names that a parameter holds where each call of its def in the
    # texts, on any receiver, spells one as a symbol, and nothing else names
    # the def. nil for any other value.
    # @rbs node: Prism::Node
    # @rbs frame: Frame
    #: (Prism::Node, Frame) -> Array[String]?
    def spelled(node, frame)
      method = frame.node
      return nil if method.nil? || !node.is_a?(Prism::LocalVariableReadNode) || GivenNames.bindings(method, node.name) != 1

      name = method.name.to_s
      parameters = method.parameters
      return nil if parameters.nil? || GivenNames.rubys?(method.name) || @words.include?(name)

      calls = @calls.fetch(name, [])
      index = [*parameters.requireds, *parameters.optionals].index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == node.name }
      key = parameters.keywords.any? { _1.is_a?(Prism::RequiredKeywordParameterNode) && _1.name == node.name }
      return nil if calls.empty? || (index.nil? && !key)

      names = calls.map do |call|
        given = call.arguments&.arguments || []
        next if counted(given).nil?

        value = index ? given[index] : passed(given.last, node.name)
        value.unescaped if value.is_a?(Prism::SymbolNode)
      end
      names.include?(nil) ? nil : names.compact.uniq
    end

    # The value of a keyword of a call, nil where the text does not show it.
    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> Prism::Node?
    def passed(node, name)
      return nil if !node.is_a?(Prism::KeywordHashNode) || !node.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }

      found = node.elements.filter_map { |pair| pair.value if pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == name.to_s }
      found.size == 1 ? found.first : nil
    end

    # Reads each word of a text that is run as code as a call. One with a
    # part that its def's callers do not spell may call anything.
    # @rbs node: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> void
    def run(node, frame)
      return if node.nil?

      any = Place.new(name: "", how: "read", path: @path, line: nil, owner: ANY, counts: nil, open: false)
      texts = written(node, frame)
      return @computed << any if texts.nil?

      texts.each { said(_1, TOP.with(owner: ANY)) }
      return if node.is_a?(Prism::StringNode)

      # The names of its parts are read here, so they are no pattern.
      @kept << node.location.start_offset
      method = frame.node
      @spelled << [method, frame.owner, any] if method
    end

    # Every text that a string can be, nil where the code does not show it.
    # @rbs node: Prism::Node
    # @rbs frame: Frame
    #: (Prism::Node, Frame) -> Array[String]?
    def written(node, frame)
      return [node.unescaped.scrub] if node.is_a?(Prism::StringNode)
      return nil unless node.is_a?(Prism::InterpolatedStringNode)

      texts = [""] #: Array[String]
      node.parts.each do |part|
        inner = part.is_a?(Prism::EmbeddedStatementsNode) ? part.statements&.body : nil
        value = inner&.first
        names = part.is_a?(Prism::StringNode) ? [part.unescaped.scrub] : (spelled(value, frame) if value && inner&.size == 1)
        return nil if names.nil? || texts.size * names.size > 1000

        texts = texts.product(names).map(&:join)
      end
      texts
    end

    # @rbs text: String
    # @rbs frame: Frame
    #: (String, Frame) -> void
    def said(text, frame) = text.scan(/[a-zA-Z_]\w*[?!]?/) { |word| note(word.to_s, "read", nil, frame) }

    # The pattern of a text that is put together, with `.*` for each part
    # that the code computes.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String
    def pieces(node)
      case node
      when Prism::StringNode, Prism::SymbolNode then Regexp.escape(node.unescaped.scrub)
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then node.parts.map { pieces(_1) }.join
      when Prism::ParenthesesNode
        inner = node.body
        inner.is_a?(Prism::StatementsNode) && inner.body.size == 1 ? pieces(inner.body.first) : ".*"
      when Prism::CallNode
        return pieces(node.receiver) + pieces(node.arguments&.arguments&.first) if node.name == :+
        return pieces(node.receiver) if %i[to_sym to_s freeze].include?(node.name) && node.receiver

        ".*"
      else ".*"
      end
    end

    # Whether the call is Rails' own macro, in a class or in a def that a
    # class runs, as a concern's `allow_everyone`. No object of those classes
    # answers the names but `validate`, which takes no method.
    # @rbs name: String
    # @rbs frame: Frame
    #: (String, Frame) -> bool
    def callbacks?(name, frame)
      host = HOSTS.fetch(name.delete_prefix("skip_"), nil)
      !host.nil? && !@defined.include?(name) && holds?(frame, host)
    end

    # @rbs frame: Frame
    # @rbs host: String
    #: (Frame, String) -> bool
    def holds?(frame, host)
      owner = frame.owner
      !owner.nil? && @holds.call(owner, host)
    end

    # @rbs node: Prism::Node
    # @rbs frame: Frame
    #: (Prism::Node, Frame) -> void
    def registered(node, frame)
      case node
      when Prism::SymbolNode then note(node.unescaped, "dropped", nil, frame)
      when Prism::KeywordHashNode then node.elements.each { option(_1, ACTIONS, frame) }
      else walk(node, "read", frame.with(body: false))
      end
    end

    # An option of a macro. A symbol of one that names an action or a
    # handler is no place that reads a value.
    # @rbs node: Prism::Node
    # @rbs quiet: Array[String]
    # @rbs frame: Frame
    #: (Prism::Node, Array[String], Frame) -> void
    def option(node, quiet, frame)
      key = node.is_a?(Prism::AssocNode) ? node.key : nil
      return walk(node, "read", frame.with(body: false)) unless node.is_a?(Prism::AssocNode) && key.is_a?(Prism::SymbolNode) && quiet.include?(key.unescaped)

      value = node.value
      case value
      when Prism::SymbolNode then note(value.unescaped, "dropped", nil, frame) if key.unescaped == "with"
      when Prism::StringNode then nil
      when Prism::ArrayNode then all(value.elements.reject { _1.is_a?(Prism::SymbolNode) }, "read", frame)
      else walk(value, "read", frame)
      end
    end

    # Notes the strings put together that a method of a library takes for
    # its text, as `create!(name: "#{a}_#{b}")`: it runs no method by them.
    # A send does, a method of the app may, and so may a macro in the body
    # of a class. `[]` and `Array` give what they take back.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> void
    def kept(node, given)
      name = node.name.to_s
      return if !name.match?(/\A[a-z_]/) || NAMED.include?(name) || @defined.include?(name)

      values = given.flat_map { |part| part.is_a?(Prism::KeywordHashNode) || part.is_a?(Prism::HashNode) ? part.elements.grep(Prism::AssocNode).map(&:value) : [part] }
      values.each { @kept << _1.location.start_offset if _1.is_a?(Prism::InterpolatedStringNode) || (_1.is_a?(Prism::CallNode) && _1.name == :+) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # The names that a text put together may spell. One with a space or a
    # mark in a fixed part is no name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def made(node)
      text = pieces(node)
      # A mark stands at the end of a name alone.
      @parts << /\A#{text}\z/ if text.match?(/\A(?:\w|\.\*)*(?:\\?[?!=])?\z/) && text.match?(/\w|[?!=]\z/)
    end
  end
end
