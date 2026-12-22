# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # The names of the calls that may replace a method or write an instance
  # variable where the text does not settle it, which every rule that asks
  # whether a method or a variable is closed reads from here. A rule that
  # keeps its own list answers the same question with another list, and
  # the place where the lists disagree is a hole in one of them, so each
  # list here is the union of what the rules read. It reads texts and knows
  # no checker and no file.
  #
  # For a method it answers through Redefined, which reads how the texts
  # define each name. No proof stands behind that answer yet: that the def
  # the texts show is the one that answers is a premise of every type
  # written from a def body (METHOD_PREMISE), recorded as such.
  module ClosedWorld
    # What a type from a def body takes for granted where the texts show no
    # other definition of the name on its owner. Its second half is what
    # lets Redefined read a require of a path the code computes as a
    # library's file or one of the texts, read where it is: a file the
    # program writes and then requires is code outside the texts.
    METHOD_PREMISE = "a def that no other definition in the checked texts may replace is the method a call reaches, " \
                     "and every file the program requires is one of the checked texts or a library's file" #: String

    # Calls that run their first argument as a method name on the receiver.
    SENDS = %i[send public_send __send__].freeze #: Array[Symbol]
    # Active Support's calls that do so where the receiver has the method, or
    # run their block where they take no argument.
    TRIES = %i[try try!].freeze #: Array[Symbol]
    # Calls that return a callable of the method they name, which may be
    # called or bound anywhere: Module#public_instance_method hands out
    # the same UnboundMethod as instance_method.
    METHOD_OBJECTS = %i[method public_method instance_method public_instance_method singleton_method].freeze #: Array[Symbol]
    # Whether a call of one of METHOD_OBJECTS with these arguments can hand
    # out a callable: each takes the name it holds as its one argument and
    # raises without it, so a call with none, as an HTTP request's own
    # `request.method`, is another method of the receiver or an error.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.method_object?(arguments) = !arguments.empty?

    # Calls whose block runs with the receiver as self, as a class body.
    BODIES = %i[class_eval module_eval class_exec module_exec instance_eval instance_exec].freeze #: Array[Symbol]
    # Calls that run a string as Ruby, with the receiver as self where
    # there is one.
    STRING_EVALS = %i[class_eval module_eval instance_eval eval].freeze #: Array[Symbol]

    # The defs of the texts that another definition may replace, by path and
    # line, each with the reason. A def not listed is closed under
    # METHOD_PREMISE.
    # With static, under the static hypothesis (Redefined.places).
    # @rbs texts: Hash[String, String]
    # @rbs static: bool
    #: (Hash[String, String], ?static: bool) -> Hash[[String, Integer], String]
    def self.replaceable_defs(texts, static: false) = Redefined.places(texts, static:)

    # Whether a definition of the texts, by a def or another way, on any
    # owner and either side, may give the name a body of the texts own,
    # as one of instance_variable_set may send a write elsewhere.
    # A caller that asks about many names hands the definitions it read once.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], String, ?definitions: Array[Redefined::Definition]) -> bool
    def self.may_define?(texts, name, definitions: Redefined.definitions(texts))
      definitions.any? { _1.names.nil? || gives?(_1, name) }
    end

    # Whether the definition's text gives the name: as one it defines, or
    # as one that an interpolated name it defines may be.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    #: (Redefined::Definition, String) -> bool
    def self.gives?(definition, name)
      (definition.names || []).any? { |each| each.is_a?(Regexp) ? each.match?(name) : each == name }
    end

    # Whether a definition may give the name in sight, for a library's type.
    # One whose name or code the text computes counts where its text spells
    # the name; one that mixes in a module, or runs a block, that the text
    # does not show may hold any.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    # @rbs text: String
    #: (Redefined::Definition, String, String) -> bool
    def self.gives_in_sight?(definition, name, text)
      names = definition.names
      return true if names&.include?(name) || (names.nil? && definition.label.match?(UNSEEN_BODY))
      return false unless names.nil? || gives?(definition, name)
      return true if names&.any? { |each| each.is_a?(Regexp) && each.match?(name) && each.source.gsub(/\\[Az]|\.\*/, "").match?(/\w/) }

      !Outline.spelled_names(Prism.parse(text).value, [name]).empty?
    end

    # The labels of the definitions that hand on a module or a block.
    UNSEEN_BODY = /\A(?:prepend|extend)|of a block it is passed\z/ #: Regexp

    # The iterators, as "Class#name", that the class answers with Ruby's
    # own method: no definition of the texts may give the name a body on
    # the class, where one whose owner the texts do not settle may, and a
    # prepend puts its module's names ahead.
    # @rbs texts: Hash[String, String]
    # @rbs iterators: Hash[String, Array[String]]
    #: (Hash[String, String], Hash[String, Array[String]]) -> Array[String]
    def self.core_answers(texts, iterators)
      definitions = Redefined.definitions(texts)
      refined = refined_classes(texts)
      iterators.flat_map do |owner, names|
        # A refinement of the class may give any of its names a body in the
        # files that use it.
        next [] if refined.nil? || refined.include?(owner)

        names.reject do |name|
          definitions.any? do |definition|
            listed = definition.names
            named = listed.nil? || listed.any? { |each| each.is_a?(Regexp) ? each.match?(name) : each == name }
            owners = definition.owners
            named && definition.singleton != true && (owners.nil? || owners.any? { _1.delete_prefix("::") == owner })
          end
        end.map { "#{owner}##{_1}" }
      end
    end

    # The classes the texts refine, or nil where a refine names a class the
    # text does not write as a constant, or a `using` names a module no
    # text defines, whose refinements the texts do not show.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[String]?
    def self.refined_classes(texts)
      found = [] #: Array[String]
      used = [] #: Array[String?]
      modules = Set.new #: Set[String]
      texts.each_value do |text|
        result = Prism.parse(text)
        next unless result.success?

        nodes = [result.value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          modules << node.constant_path.slice.split("::").last.to_s if node.is_a?(Prism::ModuleNode)
          next unless node.is_a?(Prism::CallNode) && %i[refine using].include?(node.name)

          written = (first = node.arguments&.arguments&.first) && Outline.written(first)
          if node.name == :using
            used << written
            next
          end
          return nil unless written

          found << written.delete_prefix("::")
        end
      end
      return nil if used.any? { _1.nil? || !modules.include?(_1.split("::").last.to_s) }

      found
    end

    # The calls Ruby's own mixing calls make in turn. Each mixes its receiver
    # into its argument, where the others mix their arguments into their
    # receiver.
    MIXES_INTO = %i[extend_object append_features prepend_features].freeze #: Array[Symbol]

    # Calls that put a module's methods ahead of a class's own.
    MIXERS = [:include, :prepend, :extend, *MIXES_INTO].freeze #: Array[Symbol]

    # Whether, after the app booted, something in the texts may answer the
    # name ahead of the method a library defines: a definition of the name
    # the texts make (may_define?), or a mixin the boot may not have run
    # (late_mixins), whose module may define any name. What the booted app
    # held at boot, Reflect reads; this covers what runs later.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> bool
    def self.may_answer_ahead?(texts, name) = may_define?(texts, name) || !late_mixins(texts).empty?

    # Blocks that Rails runs while the app boots, or when a class body that
    # runs at boot includes the concern: a mixin there is in what Reflect
    # reads.
    BOOT_BLOCKS = %i[included prepended class_methods on_load to_prepare after_initialize before_initialize configure].freeze #: Array[Symbol]
    # Calls whose block runs before the call returns, where it is written:
    # a mixin in the block runs when the code around the call does.
    IMMEDIATE_BLOCKS = [*BODIES, :each, :each_with_index, :map, :tap, :then, :times, :new].freeze #: Array[Symbol]

    # Each place ("path:line") of a mixin that may run after the boot: a
    # mixer called, sent, or taken as a method object inside a def or a
    # block other than BOOT_BLOCKS, which runs when it is called (a block
    # of IMMEDIATE_BLOCKS runs where the code around it does), and a send
    # there of a name the text does not give with an argument after the
    # name, which may be a mixer. A class body runs at boot, so what it
    # mixes in, by any argument, is in what Reflect reads. A mixin on self
    # in the block of Module.new or Class.new changes only the module it
    # makes, which reaches a class only by a mixin of its own. in_sight
    # asks for a library's type, which takes it for granted that no code
    # hides what it replaces: a computed name is a mixer's only where its
    # text spells one.
    # @rbs texts: Hash[String, String]
    # @rbs in_sight: bool
    #: (Hash[String, String], ?in_sight: bool) -> Array[String]
    def self.late_mixins(texts, in_sight: false)
      texts.sort.flat_map do |path, text|
        found = late_calls(path, text).select { |node, own| !own && late_mixin?(node) }.map(&:first)
        hidden = in_sight && found.any? { computed_name?(_1) } && Outline.spelled_names(Prism.parse(text).value, MIXERS.map(&:to_s)).empty?
        found.reject { hidden && computed_name?(_1) }.map { "#{path}:#{_1.location.start_line}" }
      end
    end

    # Whether the call takes the name of the method it runs, and no literal
    # gives it.
    #: (Prism::CallNode) -> bool
    def self.computed_name?(node)
      first = node.arguments&.arguments&.first
      (SENDS.include?(node.name) || METHOD_OBJECTS.include?(node.name)) && !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode)
    end
    private_class_method :computed_name?

    # The last names of the modules that code run after the boot mixes in or
    # prepends, on anything: each constant that a def, a lambda, a block
    # that may run later, or a statement that the boot may have skipped
    # (may_skip?, leaves?) hands to a mixer, by its name or through a send,
    # and the receiver of append_features and its kin. A file that the boot
    # loaded may be loaded again, by its path or in the next process, and
    # run then what it skipped. In a file that ran does not name, which the
    # boot did not load, all code is such code. nil where a mixer there is
    # handed something else, such as a splat or a local, or a constant that
    # a text writes, as `Other = Odd` and `Odd = Module.new` do: it may be
    # any module. A send of a name the text does not give is no mixer in
    # sight, and does not count. held names the classes of the booted app,
    # by their last names: a class statement of another name, in a file the
    # boot did not load, makes a class of its own, and what its body mixes
    # in changes no object of the library's. hooks names the load hooks that
    # the boot ran.
    # @rbs texts: Hash[String, String]
    # @rbs ran: Set[String]
    # @rbs held: Set[String]
    # @rbs hooks: Set[String]
    #: (Hash[String, String], ran: Set[String], held: Set[String], ?hooks: Set[String]) -> Set[String]?
    def self.mixed_later(texts, ran:, held:, hooks: Set.new)
      found = Set.new #: Set[String]
      texts.each do |path, text|
        next unless text.match?(/\b(?:#{MIXERS.join("|")})\b/)

        late_calls(path, text, held: (held unless ran.include?(path)), hooks:).each do |node, own|
          # `include` with no receiver in a spec is RSpec's matcher.
          next if own || (node.receiver.nil? && spec?(path))

          (handed_modules(node) || []).each do |each|
            return nil unless each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode)

            found << each.slice.split("::").last.to_s
          end
        end
      end
      naming = texts.each_value.select { |text| found.any? { text.include?(_1) } }
      found unless naming.any? { |text| Outline.constant_writes(text).any? { found.include?(_1.to_s) } }
    end

    # What a call hands to a mixer, nil standing for self and for the
    # argument that a method object of a mixer gets later, or nil where the
    # call names no mixer. A literal that is never a module is left out.
    #: (Prism::CallNode) -> Array[Prism::Node?]?
    def self.handed_modules(node)
      given = node.arguments&.arguments || []
      mixer = node.name
      if SENDS.include?(mixer) || METHOD_OBJECTS.include?(mixer)
        first = given.first
        name = first.unescaped if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
        mixer = MIXERS.find { _1.name == name }
        return [nil] if mixer && METHOD_OBJECTS.include?(node.name)

        given = given.drop(1)
      end
      return unless mixer && MIXERS.include?(mixer)

      %i[append_features prepend_features extend_object].include?(mixer) ? [node.receiver] : given.reject { |each| NOT_MODULES.any? { each.is_a?(_1) } }
    end
    private_class_method :handed_modules

    # Each call that may run after the boot: one in a def, in a lambda, or
    # in a block other than BOOT_BLOCKS, which runs when it is called (a
    # block of IMMEDIATE_BLOCKS runs where the code around it does), with
    # whether it is one with no receiver on a module that the block around
    # it makes, or on an example of RSpec's, which is none. Given the load
    # hooks that the boot ran, a call that the boot may have skipped counts
    # too: only what runs whenever the file does is left out. Every call
    # counts where held is given: the boot did not run the file, and a class
    # statement there of a name that held lacks makes a class.
    # @rbs path: String
    # @rbs text: String
    # @rbs held: Set[String]?
    # @rbs hooks: Set[String]?
    #: (String, String, ?held: Set[String]?, ?hooks: Set[String]?) -> Array[[Prism::CallNode, bool]]
    def self.late_calls(path, text, held: nil, hooks: nil)
      spec = spec?(path)
      late = [] #: Array[[Prism::CallNode, bool]]
      pending = [[Prism.parse(text).value, !held.nil?, false]] #: Array[[Prism::Node, bool, bool]]
      until pending.empty?
        node, deferred, fresh = pending.pop || break
        late << [node, fresh && node.receiver.nil?] if node.is_a?(Prism::CallNode) && (deferred || (hooks && node.safe_navigation?))
        fresh = !held.include?(node.name.to_s) if held && node.is_a?(Prism::ClassNode)
        fresh &&= node.expression.is_a?(Prism::SelfNode) if node.is_a?(Prism::SingletonClassNode)
        block = (node.block if node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode))
        if block && node.is_a?(Prism::CallNode)
          made = node.name == :new && %w[Module Class].include?(node.receiver&.slice&.delete_prefix("::"))
          made ||= spec && spec_self?(node)
          # A block that runs where it is written with the self around it
          # keeps what self is there.
          made ||= fresh && LEXICAL_BLOCKS.include?(node.name)
        end
        parts(node, hooks).each do |part, left|
          pending << [part, deferred || left, block ? part.equal?(block) && made == true : fresh && !node.is_a?(Prism::DefNode)]
        end
      end
      late
    end
    private_class_method :late_calls

    # The parts of a text, as ranges of bytes, that the boot may have left
    # out when it ran the file: the bodies of its defs and lambdas, the
    # blocks that may run later, and the statements that may be skipped.
    # hooks names the load hooks that the boot ran.
    # @rbs text: String
    # @rbs hooks: Set[String]
    #: (String, Set[String]) -> Array[Range[Integer]]
    def self.skipped(text, hooks)
      found = [] #: Array[Range[Integer]]
      pending = [Prism.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        found << (node.location.start_offset...node.location.end_offset) if node.is_a?(Prism::CallNode) && node.safe_navigation?
        parts(node, hooks).each do |part, left|
          next pending << part unless left

          # The body of a def with a rescue has the place of the def itself.
          inside = part.is_a?(Prism::BeginNode) && part.begin_keyword_loc.nil? ? part.compact_child_nodes : [part]
          inside.each { found << (_1.location.start_offset...part.location.end_offset) }
        end
      end
      found
    end

    # Each part of a node, with whether the node may leave it out where it
    # runs itself: the body of a def or a lambda, and a block that may run
    # later. Given the load hooks that the boot ran, what a condition, a
    # loop, a rescue, or a statement that leaves early may skip is one too.
    #: (Prism::Node, Set[String]?) -> Array[[Prism::Node, bool]]
    def self.parts(node, hooks)
      left = node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode) || (!hooks.nil? && may_skip?(node))
      block = node.block if node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode)
      later = block && node.is_a?(Prism::CallNode) && !(hooks ? runs_block?(node, hooks) : (BOOT_BLOCKS + IMMEDIATE_BLOCKS).include?(node.name))
      node.compact_child_nodes.map do |child|
        part = [child, left || (later == true && child.equal?(block))] #: [Prism::Node, bool]
        left ||= !hooks.nil? && node.is_a?(Prism::StatementsNode) && leaves?(child)
        part
      end
    end
    private_class_method :parts

    # Whether the code inside a node may be left out when the node runs. The
    # nodes that always run all of it are listed, so a branch, a loop, a
    # rescue, an `||=`, and whatever Ruby adds next may skip it.
    #: (Prism::Node) -> bool
    def self.may_skip?(node)
      return true if node.is_a?(Prism::BeginNode) && node.rescue_clause
      return node.safe_navigation? if node.is_a?(Prism::CallNode)

      RUNS_WHOLE.none? { node.is_a?(_1) }
    end
    private_class_method :may_skip?

    RUNS_WHOLE = [
      Prism::ProgramNode, Prism::StatementsNode, Prism::BeginNode, Prism::EnsureNode, Prism::ParenthesesNode, Prism::PreExecutionNode, Prism::BlockNode,
      Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ArgumentsNode, Prism::BlockArgumentNode, Prism::SplatNode,
      Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::AssocSplatNode, Prism::ConstantPathNode,
      Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::GlobalVariableWriteNode, Prism::ConstantWriteNode, Prism::ConstantPathWriteNode, Prism::MultiWriteNode,
      Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::EmbeddedStatementsNode
    ].freeze #: Array[singleton(Prism::Node)]

    # Calls whose block runs once, whenever the call does, or whenever the
    # app boots.
    SURE_BLOCKS = [*BODIES, :tap, :then, :to_prepare, :after_initialize, :before_initialize].freeze #: Array[Symbol]

    # Whether the boot ran the block of a call that it ran: one of
    # SURE_BLOCKS, one that makes a class or a module, the app's own
    # `configure`, and a load hook that the boot ran. An `each` runs its
    # block for no element of an empty list, and a load hook of a class that
    # the boot did not load runs its block later, if ever.
    #: (Prism::CallNode, Set[String]) -> bool
    def self.runs_block?(call, hooks)
      receiver = call.receiver&.slice.to_s.delete_prefix("::")
      case call.name
      when :new then %w[Module Class Struct].include?(receiver)
      when :configure then receiver == "Rails.application"
      when :on_load
        named = call.arguments&.arguments&.first
        receiver == "ActiveSupport" && named.is_a?(Prism::SymbolNode) && hooks.include?(named.unescaped)
      else SURE_BLOCKS.include?(call.name)
      end
    end
    private_class_method :runs_block?

    # Whether a statement may end the code around it before the next one runs:
    # one with a return, a next, a throw, or a raise outside every def in it.
    #: (Prism::Node) -> bool
    def self.leaves?(statement)
      pending = [statement] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if JUMPS.any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && LEAVING_CALLS.include?(node.name))

        pending.concat(node.compact_child_nodes) unless node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)
      end
      false
    end
    private_class_method :leaves?

    JUMPS = [Prism::ReturnNode, Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]
    LEAVING_CALLS = %i[raise fail throw exit exit! abort].freeze #: Array[Symbol]

    #: (String) -> bool
    def self.spec?(path) = path.start_with?("spec/") || path.include?("/spec/") || path.end_with?("_spec.rb")
    private_class_method :spec?

    # The first place ("path:line") where a text spells the name of a
    # library's constant or method for a call to write: a symbol or a string
    # of it, whoever takes it, since a list of the calls that write a name is
    # never whole, or an assignment to the constant. A `def` of a method's
    # name is Redefined's to read, and a name that a text computes is outside
    # what a library's type stands on (Contracts::LIBRARY_VALUES).
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> String?
    def self.spelled(texts, name)
      inside, last = ["", *name.split("::")].last(2)
      texts.sort.each do |path, text|
        next unless last && text.include?(last)

        nodes = [[Prism.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
        nodes.each do |node, around|
          case node
          when Prism::SymbolNode, Prism::StringNode
            return "#{path}:#{node.location.start_line}" if node.unescaped.scrub.split("::").last == last
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode
            return "#{path}:#{node.location.start_line}" if node.name.to_s == last && around == inside
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
            return "#{path}:#{node.location.start_line}" if written_path?(node.target, inside, last)
          when Prism::ConstantPathTargetNode
            return "#{path}:#{node.location.start_line}" if written_path?(node, inside, last)
          when Prism::ClassNode, Prism::ModuleNode
            around = node.constant_path.slice.split("::").last
          end
          node.compact_child_nodes.each { nodes << [_1, around] }
        end
      end
      nil
    end

    # Whether a path may be the constant's: one that ends in its name, after
    # its module or after what is no constant.
    #: (Prism::ConstantPathNode | Prism::ConstantPathTargetNode, String?, String?) -> bool
    def self.written_path?(node, inside, last)
      return false unless node.name.to_s == last

      case parent = node.parent
      when Prism::ConstantReadNode, Prism::ConstantPathNode then parent.name.to_s == inside
      when nil then false
      else true
      end
    end
    private_class_method :written_path?

    # RSpec's blocks, in a spec file: a group's block is the body of a new
    # example group class, and an example's or a hook's block runs on an
    # example, which is no module, so a mixer with no receiver there is
    # the group's own mixin or one of RSpec's matchers.
    SPEC_GROUPS = %i[describe context feature shared_examples shared_examples_for shared_context example_group xdescribe fdescribe xcontext fcontext].freeze #: Array[Symbol]
    SPEC_EXAMPLES = %i[it specify example scenario its xit fit before after around let let! subject prepend_before append_before].freeze #: Array[Symbol]
    # Blocks that run with the self around them.
    LEXICAL_BLOCKS = %i[each each_with_index map tap then times].freeze #: Array[Symbol]

    #: (Prism::CallNode) -> bool
    def self.spec_self?(node)
      receiver = node.receiver
      return false unless receiver.nil? || receiver.slice.delete_prefix("::") == "RSpec"

      SPEC_GROUPS.include?(node.name) || (receiver.nil? && SPEC_EXAMPLES.include?(node.name))
    end
    private_class_method :spec_self?

    # Literals that are never a module, so a mixer handed only those raises
    # and mixes in nothing.
    NOT_MODULES = [Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode,
                   Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode].freeze #: Array[singleton(Prism::Node)]

    #: (Prism::CallNode) -> bool
    def self.late_mixin?(node)
      arguments = node.arguments&.arguments || []
      return false if MIXERS.include?(node.name) && !arguments.empty? && arguments.all? { |each| NOT_MODULES.any? { each.is_a?(_1) } }
      first = arguments.first
      # Compared as text: a literal of bytes that are not UTF-8 names no
      # mixer, and to_sym would raise on it.
      named = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
      return MIXERS.include?(node.name) unless SENDS.include?(node.name) || METHOD_OBJECTS.include?(node.name)
      return MIXERS.any? { _1.name == named } if named

      METHOD_OBJECTS.include?(node.name) || arguments.size > 1 || arguments.any?(Prism::SplatNode)
    end
    private_class_method :late_mixin?

    # For a plain project, whose skeleton comes from the texts alone, the
    # calls whose method a dynamic definition between the receiver and the
    # ancestor the checker chose may answer instead (PlainShadows#affected).
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Hash[String, String], Receivers::Hierarchy) -> PlainShadows
    def self.shadowed_calls(texts, hierarchy) = PlainShadows.new(texts, hierarchy)
  end
end

# Redefined and PlainShadows read these lists at load, so they come after them.
require_relative "redefined"
require_relative "plain_shadows"
