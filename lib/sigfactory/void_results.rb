# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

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
  # symbol of the name, a template.
  #
  # Rails drops what an action gives, so an action needs no caller, and only
  # the places that can reach it on the controller itself count, since
  # `create` and `update` are names that every app reads somewhere. It asks
  # the caller for the methods and for which owners share an object, and
  # knows Prism and nothing of Steep or files.
  class VoidResults
    # A place that names a method. how is "dropped", "read", "given" (it is
    # what the def at line gives), or "symbol". own says that the call has
    # no receiver but self.
    Place = Data.define(
      :name, #: String
      :how, #: String
      :path, #: String
      :line, #: Integer?
      :owner, #: String?
      :own #: bool
    )

    # A method the caller asks about: where its defs open, whether it may be
    # void as far as its types and its family go, and whether Rails runs it
    # as an action, and inside which around callbacks.
    Asked = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :places, #: Array[[String, Integer]]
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
    # The owner of a place on a receiver that the text calls a controller, as
    # `controller.show` in a helper: it may be any.
    ANY = "*" #: String
    EVALS = %w[eval class_eval module_eval instance_eval].freeze #: Array[String]

    # What the walk is in: the class or module written around it, the line
    # of the def, its name, and whether it is directly in a class body.
    Frame = Data.define(
      :owner, #: String?
      :line, #: Integer?
      :name, #: String?
      :body #: bool
    )

    # @rbs @path: String
    # @rbs @found: Array[Place]
    # @rbs @kept: Set[Integer]
    # @rbs @defined: Set[String]
    # @rbs @computed: Array[Place]
    # @rbs @parts: Set[Regexp]
    # @rbs @texts: Hash[String, String]
    # @rbs @holds: ^(String, String) -> bool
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
    #: (Hash[String, String], Hash[String, String], Array[String], ^(String, String) -> bool) -> void
    def initialize(texts, pages, words, holds)
      @texts = texts
      @holds = holds
      @path = ""
      @found = []
      @computed = []
      @kept = Set.new
      @parts = Set.new
      @yields = {}
      @above = {}
      trees = texts.transform_values { Prism.parse(_1).value }
      @defined = Set.new
      trees.each_value { defined_in(_1) }
      trees.each do |path, tree|
        @path = path
        @kept = Set.new
        walk(tree, "dropped", Frame.new(owner: nil, line: nil, name: nil, body: false))
      end
      # Action View may take what a template ends with for its text.
      pages.each do |path, text|
        @path = path
        @kept = Set.new
        walk(Prism.parse(text).value.statements, "read", Frame.new(owner: nil, line: nil, name: nil, body: false))
      end
      words.each do |text|
        text.scan(/[a-zA-Z_]\w*[?!]?/).uniq.each { |word| note(word.to_s, "read", nil, Frame.new(owner: nil, line: nil, name: nil, body: false)) }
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
      return false if method.places.empty? || built?(method.name)
      return false if method.action && !(method.arounds.all? { handed?(_1) } && %w[process_action send_action].all? { |name| !@defined.include?(name) || passed?(name) })

      found = places(method, related)
      return false if found.empty? && !method.action
      return false if found.any? { !%w[dropped given].include?(_1.how) }

      # A name computed on self may be any method there.
      @computed.none? { |place| place.own && (!method.action || at_home?(place)) && reaches?(place.owner, method.owner, related) }
    end

    # The places that may be a call of the method. Those of an action are
    # the ones on self where an object of its class may stand, super in a
    # def under it, and the symbols there: what other objects answer by the
    # name `create` says nothing of it.
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    #: (Asked, ^(String?, String) -> bool) -> Array[Place]
    def places(method, related)
      found = @named.fetch(method.name, [])
      return found unless method.action

      found.select { |place| place.own && at_home?(place) && reaches?(place.owner, method.owner, related) }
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

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def defined_in(node)
      queue = [node] #: Array[Prism::Node]
      while (part = queue.shift)
        queue.concat(part.compact_child_nodes)
        @defined << part.name.to_s if part.is_a?(Prism::DefNode)
      end
    end

    # @rbs name: String
    # @rbs how: String
    # @rbs line: Integer?
    # @rbs frame: Frame
    # @rbs own: bool
    #: (String, String, Integer?, Frame, ?own: bool) -> void
    def note(name, how, line, frame, own: false)
      @found << Place.new(name: name, how: how, path: @path, line: line, owner: frame.owner, own: own)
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
        body(node.body, Frame.new(owner: inner, line: nil, name: nil, body: true))
      when Prism::SingletonClassNode
        walk(node.expression, "read", frame)
        body(node.body, frame.with(line: nil, name: nil, body: false))
      when Prism::DefNode
        inner = frame.with(line: node.location.start_line, name: node.name.to_s, body: false)
        walk(node.receiver, "read", frame)
        # A block with a name can be called, kept, and handed on.
        (@yields[node.name.to_s] ||= []) << "read" if node.parameters&.block
        walk(node.parameters, "read", inner)
        # Ruby gives the new object and never what initialize gives.
        walk(node.body, node.name == :initialize ? "dropped" : "given", inner)
      when Prism::ReturnNode
        values = node.arguments&.arguments || []
        fate = frame.line && frame.name != "initialize" ? "given" : "read"
        fate = "dropped" if frame.name == "initialize"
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
        # A return in a lambda, and in a block that becomes one, leaves the
        # block alone.
        all(node.compact_child_nodes, "read", frame.with(line: nil, body: false))
      when Prism::SuperNode, Prism::ForwardingSuperNode
        frame.name ? note(frame.name, how, frame.line, frame, own: true) : @computed << Place.new(name: "super", how: how, path: @path, line: nil, owner: frame.owner, own: true)
        all(node.compact_child_nodes, "read", frame)
      when Prism::YieldNode
        (@yields[frame.name.to_s] ||= []) << how
        walk(node.arguments, "read", frame)
      when Prism::CallNode then call(node, how, frame)
      when Prism::SymbolNode then note(node.unescaped, "symbol", nil, frame, own: true)
      when Prism::StringNode then note(node.unescaped, "symbol", nil, frame, own: true) if node.unescaped.valid_encoding? && node.unescaped.match?(/\A[a-zA-Z_]\w*[?!=]?\z/)
      when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        made(node) unless @kept.include?(node.location.start_offset)
        all(node.compact_child_nodes, "read", frame)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
        note(node.read_name.to_s, "read", nil, frame, own: node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        all(node.compact_child_nodes, "read", frame)
      else all(node.compact_child_nodes, "read", frame.with(body: false))
      end
    end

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
      any = !own && node.receiver&.slice.to_s.match?(/controller/i)
      given = node.arguments&.arguments || []
      kept(node, given) if (own || constant?(node.receiver)) && !frame.body
      note(name, how, frame.line, any ? frame.with(owner: ANY) : frame, own: own || any)
      # perform_now gives what perform gives.
      note("perform", how, frame.line, frame, own: own) if name == "perform_now"
      walk(node.receiver, "read", frame)
      if SENDS.include?(name) && !given.empty? && !given.first.is_a?(Prism::SymbolNode) && !given.first.is_a?(Prism::StringNode) && how != "dropped"
        @computed << Place.new(name: name, how: how, path: @path, line: frame.line, owner: any ? ANY : frame.owner, own: own || any)
      end
      if EVALS.include?(name)
        given.each { |text| text.unescaped.scrub.scan(/[a-zA-Z_]\w*[?!]?/) { |word| note(word.to_s, "read", nil, frame, own: true) } if text.is_a?(Prism::StringNode) }
      end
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
        walk(block, "read", frame.with(body: false))
      end
    end

    # Whether the call is Rails' own macro, on the class it is written in.
    # @rbs name: String
    # @rbs frame: Frame
    #: (String, Frame) -> bool
    def callbacks?(name, frame)
      host = HOSTS.fetch(name.delete_prefix("skip_"), nil)
      !host.nil? && frame.body && !@defined.include?(name) && holds?(frame, host)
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
      when Prism::SymbolNode then note(node.unescaped, "dropped", nil, frame, own: true)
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
      when Prism::SymbolNode then note(value.unescaped, "dropped", nil, frame, own: true) if key.unescaped == "with"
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
      return if !name.match?(/\A[a-z_]/) || SENDS.include?(name) || EVALS.include?(name) || @defined.include?(name)

      values = given.flat_map { |part| part.is_a?(Prism::KeywordHashNode) || part.is_a?(Prism::HashNode) ? part.elements.grep(Prism::AssocNode).map(&:value) : [part] }
      values.each { @kept << _1.location.start_offset if _1.is_a?(Prism::InterpolatedStringNode) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # The fixed parts of a name that is put together. A string with a space
    # or a mark in a part is no name.
    # @rbs node: Prism::InterpolatedSymbolNode | Prism::InterpolatedStringNode
    #: (Prism::InterpolatedSymbolNode | Prism::InterpolatedStringNode) -> void
    def made(node)
      parts = node.parts.filter_map { _1.unescaped.scrub if _1.is_a?(Prism::StringNode) }
      return unless parts.all? { _1.match?(/\A\w*[?!=]?\z/) } && parts.any? { !_1.empty? }

      @parts << /\A#{node.parts.map { |part| part.is_a?(Prism::StringNode) ? Regexp.escape(part.unescaped) : ".*" }.join}\z/
    end
  end
end
