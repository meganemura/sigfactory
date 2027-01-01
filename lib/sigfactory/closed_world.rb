# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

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

    # The half of METHOD_PREMISE that no text can show, as a person reads it:
    # `sigfactory assumed` prints it with the number of the types from bodies,
    # which all stand on it, and `Sigfactory.does_not_hold` takes them back.
    # A user of a gem can open one of its classes again whether or not the gem
    # has a line that runs the user's file, so a `load` of a path that no text
    # settles is read as a require is (Redefined.from_bodies). Code that a
    # string holds as it is written still counts for its names (WrittenCode);
    # what a program makes of its strings before it runs them is taken here.
    OUTSIDE = "outside code: no code that the texts of the project do not hold as a whole, such as the code of a gem's user, a file that the project runs " \
              "by a path that it computes, or code that it puts together from strings, gives a method of the project another type, by replacing it or by overriding it in a class or on an object of its own, " \
              "or puts a value of another type into its variables" #: String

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
    # With static, under the static hypothesis (Redefined.places). among has
    # the definitions that count, where other files hold some too.
    # @rbs texts: Hash[String, String]
    # @rbs static: bool
    # @rbs among: Array[Redefined::Definition]?
    #: (Hash[String, String], ?static: bool, ?among: Array[Redefined::Definition]?) -> Hash[[String, Integer], String]
    def self.replaceable_defs(texts, static: false, among: nil) = Redefined.places(texts, static:, among:)

    # Whether a definition of the texts, by a def or another way, on any
    # owner and either side, may give the name a body of the texts own,
    # as one of instance_variable_set may send a write elsewhere.
    # A caller that asks about many names hands the definitions it read once.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], String, ?definitions: Array[Redefined::Definition]) -> bool
    def self.may_define?(texts, name, definitions: Redefined.definitions(texts))
      definitions.any? { hits?(_1, name) }
    end

    # Whether a definition of the texts may give the name a body in place of
    # Ruby's own or a library's, while the app runs: one that gives the name, or one
    # whose name the text does not say, as `define_method("ra" + "nd")`. A
    # prepend is none by itself, as for `directive`, nor is a load of a path
    # the text does not say: the texts hold every file of the app, and what a
    # file defines is read there.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> bool
    def self.may_replace?(texts, name)
      Redefined.definitions(texts).any? { _1.names.nil? ? !_1.label.start_with?("prepend", "load of a computed path") : gives?(_1, name) }
    end

    #: (Prism::Node?) -> Prism::CallNode?
    def self.reader_method(node)
      return unless node.is_a?(Prism::CallNode)
      return reader_method(node.receiver) if node.name == :to_proc

      node if METHOD_OBJECTS.include?(node.name)
    end

    # A method captured from a different class can share the helper name.
    # Keep unknown receivers in play, since a local may refer to self.
    #: (Prism::Node?, Symbol, Array[String]) -> bool
    def self.reader_capture?(node, name, nested)
      capture = reader_method(node)
      return false unless capture && Outline.spelled(capture.arguments&.arguments&.first) == name.to_s

      target = capture.receiver
      !target.is_a?(Prism::ConstantReadNode) || !nested.include?(target.name.to_s)
    end

    # In Box.method(:install).call(...), Box supplies the helper.
    #: (Prism::CallNode) -> Prism::Node?
    def self.reader_target(call)
      capture = reader_method(call.receiver) if %i[call []].include?(call.name)
      capture && %i[method public_method singleton_method].include?(capture.name) ? capture.receiver : call.receiver
    end

    # At top level a constant path can name the helper's class across files.
    # A nested class of the same short name need not be a reopening.
    #: (Hash[String, String], String) -> Array[Prism::CallNode]
    def self.reader_calls(texts, owner)
      calls = [] #: Array[Prism::CallNode]
      last = owner.split("::").last.to_s
      texts.each_value do |text|
        next unless text.include?(last)
        root = Trees.of(text).value

        root.statements.body.each do |node|
          if node.is_a?(Prism::CallNode)
            calls << node if Outline.written(reader_target(node))&.delete_prefix("::") == owner
          elsif node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            next unless Outline.written(node.constant_path)&.delete_prefix("::") == owner
            body = node.body
            next unless body.is_a?(Prism::StatementsNode)

            body.body.each do |call|
              next unless call.is_a?(Prism::CallNode)
              target = reader_target(call)
              calls << call if target.nil? || target.is_a?(Prism::SelfNode)
            end
          end
        end
      end
      calls
    end

    # A class can install a reader through a helper it defines on itself.
    # Match a direct parameter of define_method to the literal in a call
    # in the same body or a top-level call on the same class.
    #: (Prism::Node, Array[String], ?Hash[String, String]) -> Hash[Integer, Array[String]]
    def self.installed_readers(root, names, texts = {})
      calls = {} #: Hash[String, Array[Prism::CallNode]]
      found = {} #: Hash[Integer, Array[String]]
      nodes = [root] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)

        body = node.body
        next unless body.is_a?(Prism::StatementsNode)

        nested = body.body.filter_map { _1.constant_path.slice if _1.is_a?(Prism::ClassNode) || _1.is_a?(Prism::ModuleNode) }
        body.body.each do |helper|
          next unless helper.is_a?(Prism::DefNode) && helper.receiver.is_a?(Prism::SelfNode)
          statements = helper.body
          next unless statements.is_a?(Prism::StatementsNode)

          statements.body.each do |writer|
            next unless writer.is_a?(Prism::CallNode) && writer.name == :define_method
            next unless writer.receiver.nil? || writer.receiver.is_a?(Prism::SelfNode)
            key = writer.arguments&.arguments&.first
            next unless key.is_a?(Prism::LocalVariableReadNode)
            index = helper.parameters&.requireds&.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == key.name }
            next unless index

            readers = [] #: Array[String]
            owner = Outline.written(node.constant_path)&.delete_prefix("::") if root.is_a?(Prism::ProgramNode) && root.statements.body.include?(node)
            extra = owner ? (calls[owner] ||= reader_calls(texts, owner)) : [] #: Array[Prism::CallNode]
            extra = extra.select { _1.name == helper.name || SENDS.include?(_1.name) || %i[call []].include?(_1.name) }
            (body.body | extra).each do |call|
              next unless call.is_a?(Prism::CallNode)
              receiver = call.receiver
              block = call.block
              local = receiver.nil? || receiver.is_a?(Prism::SelfNode) || (!receiver.is_a?(Prism::CallNode) && extra.include?(call))
              args = (call.arguments&.arguments || []).flat_map do |arg|
                arg.is_a?(Prism::SplatNode) && (list = arg.expression).is_a?(Prism::ArrayNode) ? list.elements : [arg]
              end
              argument = if local && call.name == helper.name
                           args[index]
                         elsif local && SENDS.include?(call.name) && Outline.spelled(args.first) == helper.name.to_s
                           args[index + 1]
                         elsif %i[call []].include?(call.name) && reader_capture?(receiver, helper.name, nested)
                           args[index]
                         elsif block.is_a?(Prism::BlockArgumentNode) && reader_capture?(block.expression, helper.name, nested)
                           # An iterator can pass a name to a captured Method.
                           receiver
                         end
              if (literal = Outline.spelled(argument))
                readers << literal
              elsif argument
                readers.concat(Outline.spelled_names(argument, names))
              end
            end
            found[writer.location.start_offset] = readers
          end
        end
      end
      found
    end

    # Whether the definition's text gives the name: as one it defines, or
    # as one that an interpolated name it defines may be.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    #: (Redefined::Definition, String) -> bool
    def self.gives?(definition, name)
      (definition.names || []).any? { |each| each.is_a?(Regexp) ? each.match?(name) : each == name }
    end

    # Does a possible definition reach a method this rule reads? Without
    # a particular def to protect the read covers both sides of every owner.
    # An unknown write dimension covers every value of that dimension.
    # This checks definition replacement only. It says nothing about values
    # passed to the method or other writes by the same expression.
    # @rbs definition: Redefined::Definition
    # @rbs name: String | Regexp | nil
    # @rbs read: Redefined::Definition?
    #: (Redefined::Definition, String | Regexp | nil, ?Redefined::Definition?) -> bool
    def self.hits?(definition, name, read = nil)
      return false if read && !definition.singleton.nil? && read.singleton != definition.singleton
      return false unless definition.names.nil? || (name.is_a?(String) && gives?(definition, name))
      return true unless read && (owners = definition.owners)

      (read.owners || []).any? { owners.include?(_1) }
    end

    # Whether a definition may give the name in sight, for a library's type.
    # One whose name or code the text computes counts where its text spells
    # the name; one that mixes in a module, or runs a block, that the text
    # does not show may hold any. spelled is the names its text spells
    # (Outline.spelled_names), asked for only here: a caller with many names
    # reads a text once for all of them.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    # @rbs &spelled: () -> Set[String]
    #: (Redefined::Definition, String) { () -> Set[String] } -> bool
    def self.gives_in_sight?(definition, name, &spelled)
      names = definition.names
      return true if names&.include?(name) || (names.nil? && definition.label.match?(UNSEEN_BODY))
      return false unless names.nil? || gives?(definition, name)
      return true if names&.any? { |each| each.is_a?(Regexp) && each.match?(name) && each.source.gsub(/\\[Az]|\.\*/, "").match?(/\w/) }

      spelled.call.include?(name)
    end

    # For each of the names that a definition of the texts may give, the
    # first place ("path:line") of one, on whatever object. One whose name
    # or code the text computes counts where its text holds the name in a
    # symbol or a string. A module that one mixes in is read where its own
    # defs stand.
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs texts: Hash[String, String]
    # @rbs names: Array[String]
    #: (Array[Redefined::Definition], Hash[String, String], Array[String]) -> Hash[String, String]
    def self.defined_names(definitions, texts, names)
      spelled = Hash.new do |found, path|
        found[path] = Outline.words(Trees.of(texts.fetch(path)).value, names).to_set
      end #: Hash[String, Set[String]]
      found = {} #: Hash[String, String]
      # What such a definition may give hangs on its text alone.
      definitions = first_unnamed(definitions, &:path)
      names.each do |name|
        given = definitions.find { |each| gives?(each, name) || (each.names.nil? && texts.fetch(each.path, "").include?(name) && spelled[each.path].include?(name)) }
        found[name] = "#{given.path}:#{given.line}" if given
      end
      found
    end

    # The definitions without those that say their name nowhere and are
    # another of a kind that an earlier one has: a rule that asks for the
    # first place and tells them by their kind alone never comes to one.
    # Where any call of the app may define a method, each call is one of
    # them, and a rule that asks for each name read them all each time.
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs &kind: (Redefined::Definition) -> untyped
    #: (Array[Redefined::Definition]) { (Redefined::Definition) -> untyped } -> Array[Redefined::Definition]
    def self.first_unnamed(definitions, &kind)
      seen = Set.new #: Set[untyped]
      definitions.select { |each| each.names || seen.add?(kind.call(each)) }
    end

    # The labels of the definitions that hand on a module or a block.
    UNSEEN_BODY = /\A(?:prepend|extend)|of a block it is passed\z/ #: Regexp

    # The label of a definition that prepends a module of this name.
    PREPENDED = /\Aprepend of ([A-Z:][\w:]*)\z/ #: Regexp

    # The calls of a class body that make a method private: calls of the
    # class like any other, which a method of the app may answer in place of
    # Ruby's own and leave the method public.
    DIRECTIVES = %w[private private_class_method protected module_function].freeze #: Array[String]

    # The place that may give one of DIRECTIVES a body of the app's own, as
    # "path:line", or nil where every private method of the texts is private.
    # A prepend is no such place: a module brings a name only where a text
    # defines the name in it, which is a definition of its own here. Neither
    # is a load of a path that the text does not say, as for `may_replace?`.
    # A class body asks the class, which an instance method of a class does
    # not answer for. No other owner is told apart, since a module or a
    # superclass brings the name as well.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.directive(texts)
      places = Redefined.definitions(texts).select do |definition|
        # On the class of a mailer, whose own bodies ran while the app booted.
        next false if definition.label.end_with?(Redefined::TO_MAILER)
        next !definition.label.start_with?("prepend", Redefined::COMPUTED_LOAD) if definition.names.nil?

        DIRECTIVES.any? { gives?(definition, _1) }
      end
      return if places.empty?

      plain = Redefined.plain_classes(texts.values.map { Trees.of(_1) }.select(&:success?).map(&:value))
      place = places.find { |each| each.singleton != false || each.owners.nil? || each.owners.empty? || each.owners.any? { !plain.include?(_1.delete_prefix("::")) } }
      place && "#{place.path}:#{place.line}"
    end

    # The iterators, as "Class#name", that the class answers with Ruby's
    # own method: no definition of the texts may give the name a body on
    # the class, where one whose owner the texts do not settle may, and a
    # prepend puts its module's names ahead.
    # @rbs texts: Hash[String, String]
    # @rbs iterators: Hash[String, Array[String]]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Hash[String, Array[String]], ?definitions: Array[Redefined::Definition]) -> Array[String]
    def self.core_answers(texts, iterators, definitions: Redefined.definitions(texts))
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
        result = Trees.of(text)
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
    # A text with none of these words mixes nothing in.
    MIXING = /\b(?:#{[*MIXERS, *SENDS, *METHOD_OBJECTS].join("|")})\b/ #: Regexp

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
    # text spells one. A caller that reads what a module holds elsewhere
    # says so in the block, of its name as written, the text's path, and the
    # place, and such a mixin is left out.
    # @rbs texts: Hash[String, String]
    # @rbs in_sight: bool
    # @rbs &shown: ? (String, String, Integer) -> bool
    #: (Hash[String, String], ?in_sight: bool) ?{ (String, String, Integer) -> bool } -> Array[String]
    def self.late_mixins(texts, in_sight: false, &shown)
      texts.sort.flat_map do |path, text|
        given = GivenNames.names_in(path, text)
        mails = GivenNames.mails_in(path, text)
        found = late_calls(path, text).select { |node, own| !own && !mails.include?(node.location.start_offset) && late_mixin?(node, given) }.map(&:first)
        # A name that every caller writes is no hidden one.
        hidden = found.select { computed_name?(_1) && !given.key?(_1.arguments&.arguments&.first&.location&.start_offset || -1) }
        hidden.clear unless hidden.empty? || (in_sight && Outline.spelled_names(Trees.of(text).value, MIXERS.map(&:to_s)).empty?)
        if shown
          found = found.reject do |node|
            modules = handed_modules(node) || [] #: Array[Prism::Node?]
            modules.any? && modules.all? { |each| (each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode)) && shown.call(each.slice, path, each.location.start_offset) }
          end
        end
        (found - hidden).map { "#{path}:#{_1.location.start_line}" }
      end
    end

    # Whether a place of the text is in no class or module body: a constant
    # written there is Object's own, where one in a body may be one of that
    # body's, or of what it inherits from, which the text need not show.
    # @rbs text: String
    # @rbs offset: Integer
    #: (String, Integer) -> bool
    def self.outside_bodies?(text, offset)
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      until nodes.empty?
        node = nodes.pop || break
        next unless node.location.start_offset <= offset && offset < node.location.end_offset
        return false if [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].any? { node.is_a?(_1) }

        nodes.concat(node.compact_child_nodes)
      end
      true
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
    # sight, and does not count. It is nil too where a mixer that the boot
    # ran may be handed another module when its file is loaded again
    # (one_module?). held names the classes of the booted app,
    # by their last names: a class statement of another name, in a file the
    # boot did not load, makes a class of its own, and what its body mixes
    # in changes no object of the library's.
    # @rbs texts: Hash[String, String]
    # @rbs ran: Set[String]
    # @rbs held: Set[String]
    # @rbs boot: Boot
    #: (Hash[String, String], ran: Set[String], held: Set[String], boot: Boot) -> Set[String]?
    def self.mixed_later(texts, ran:, held:, boot:) = mixins_later(texts, ran:, held:, boot:)&.to_set(&:last)

    # The same with what each module goes into, by its last name too: the
    # class or module whose body mixes it in, or the constant that the mixer
    # is called on, and nil where the text does not show which one it is.
    # With unnamed, a module that the text does not name (`include
    # Retry.new(limit: 6)`) is UNNAMED beside what it goes into, for a caller
    # who asks about some classes alone, and the answer is not nil for it.
    # @rbs texts: Hash[String, String]
    # @rbs ran: Set[String]
    # @rbs held: Set[String]
    # @rbs boot: Boot
    # @rbs unnamed: bool
    #: (Hash[String, String], ran: Set[String], held: Set[String], boot: Boot, ?unnamed: bool) -> Array[[String?, String]]?
    def self.mixins_later(texts, ran:, held:, boot:, unnamed: false)
      found = Set.new #: Set[String]
      into = Set.new #: Set[[String?, String]]
      once = Set.new #: Set[String]
      texts.each do |path, text|
        next unless text.match?(/\b(?:#{MIXERS.join("|")})\b/)

        hosts = nil #: Hash[[Integer, Integer], String]?
        calls(path, text, held: (held unless ran.include?(path)), boot:).each do |node, own, later|
          next if own

          (handed_modules(node) || []).each do |each|
            constant = each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode)
            unless constant || (!later && one_module?(each, boot, each.is_a?(Prism::LocalVariableReadNode) ? locals(text) : {}))
              return nil unless unnamed

              into << [(hosts ||= hosts(text))[[node.location.start_offset, node.location.end_offset]], UNNAMED]
              next
            end

            next unless constant && each

            name = each.slice.split("::").last.to_s
            (later ? found : once) << name
            into << [(hosts ||= hosts(text))[[node.location.start_offset, node.location.end_offset]], name] if later
          end
        end
      end
      naming = texts.each_value.select { |text| found.any? { text.include?(_1) } }
      return nil if naming.any? { |text| Outline.constant_writes(text).any? { found.include?(_1.to_s) } }

      return nil if once.any? && swapped?(texts, once, boot)

      renamed = into.empty? ? Set.new : texts.each_value.flat_map { Outline.constant_writes(_1) }.to_set(&:to_s) #: Set[String]
      # A text that opens RSpec may give it another `configure`.
      renamed << GROUPS if renamed.include?("RSpec") || texts.each_value.any? { _1.match?(/\b(?:module|class)\s+(?:::)?RSpec\b(?!::)/) }
      into.map { |host, name| [(host unless renamed.include?(host.to_s)), name] }
    end

    # Stands for a module that a text mixes in without its name.
    UNNAMED = "*" #: String

    # What stands for RSpec's example groups in the place of a last name. No
    # constant has it.
    GROUPS = "RSpec::Core::ExampleGroup" #: String

    # The calls that mix a module into RSpec's example groups alone, as
    # `config.include Signing` in `RSpec.configure do |config|`, by their
    # places: RSpec runs them on groups that match, and a group is a class
    # that RSpec makes itself. The block is at the top of the text, and the
    # call is on its own parameter, which nothing writes, in a loop too.
    # `config.extend` puts its module on the classes themselves, which are
    # values of any class, so it counts as one that may go anywhere.
    # @rbs program: Prism::ProgramNode
    #: (Prism::ProgramNode) -> Hash[[Integer, Integer], String]
    def self.grouped(program)
      found = {} #: Hash[[Integer, Integer], String]
      program.statements.body.each do |node|
        next unless Specs.configure?(node) && node.is_a?(Prism::CallNode)

        block = node.block
        next unless block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::BlockParametersNode)

        parameters = block.parameters.parameters
        config = parameters&.requireds&.first
        next unless config.is_a?(Prism::RequiredParameterNode) && !written?(block, config.name)

        pending = [[block.body, 0]] #: Array[[Prism::Node?, Integer]]
        while (part, depth = pending.pop)
          next if part.nil? || part.is_a?(Prism::DefNode)

          if part.is_a?(Prism::CallNode) && %i[include prepend].include?(part.name)
            receiver = part.receiver
            found[[part.location.start_offset, part.location.end_offset]] = GROUPS if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == config.name && receiver.depth == depth
          end
          inside = part.is_a?(Prism::BlockNode) || part.is_a?(Prism::LambdaNode) ? depth + 1 : depth
          part.compact_child_nodes.each { pending << [_1, inside] }
        end
      end
      found
    end
    private_class_method :grouped

    # Whether something in the node writes the local.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.written?(node, name)
      pending = [node] #: Array[Prism::Node]
      while (each = pending.pop)
        case each
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          return true if each.name == name
        end
        pending.concat(each.compact_child_nodes)
      end
      false
    end
    private_class_method :written?

    # What each call of the text would mix into, by its last name, where the
    # text shows it: at its top, into Object, and GROUPS for RSpec's groups. A call is known by its place: a short text is parsed
    # anew each time it is asked for.
    # @rbs text: String
    #: (String) -> Hash[[Integer, Integer], String]
    def self.hosts(text)
      program = Trees.of(text).value
      groups = text.include?("RSpec") ? grouped(program) : {} #: Hash[[Integer, Integer], String]
      found = {} #: Hash[[Integer, Integer], String]
      pending = [[program, "Object", true]] #: Array[[Prism::Node, String?, bool]]
      until pending.empty?
        node, around, top = pending.pop || break
        case node
        when Prism::ClassNode, Prism::ModuleNode
          around = node.name.to_s
          top = false
        when Prism::SingletonClassNode then around = nil unless node.expression.is_a?(Prism::SelfNode) && around != "Object"
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then around = nil
        when Prism::CallNode
          receiver = node.receiver
          # Late looks at a class's own line too, so its singleton class goes
          # by the name of the class.
          single = receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class && receiver.arguments.nil?
          receiver = receiver.receiver if single && receiver.is_a?(Prism::CallNode)
          own = !single && (receiver.nil? || receiver.is_a?(Prism::SelfNode))
          host = own ? around : (receiver.name.to_s if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode))
          # A module that Object is extended with stands on every class. At
          # the top of a text it goes on the main object alone.
          host = nil if host == "Object" && (single || node.name != :include) && !(own && top)
          found[[node.location.start_offset, node.location.end_offset]] = host if host && !turned?(node)
        end
        node.compact_child_nodes.each { pending << [_1, around, top] }
      end
      found.merge(groups)
    end
    private_class_method :hosts

    # Whether the call mixes into something else than its receiver, itself or
    # by a send: `Loud.append_features(Low)` goes into Low, and so may a
    # method object, which `bind` gives another receiver.
    #: (Prism::CallNode) -> bool
    def self.turned?(node)
      return true if METHOD_OBJECTS.include?(node.name)

      first = node.arguments&.arguments&.first if SENDS.include?(node.name)
      name = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped.to_sym : node.name
      MIXES_INTO.include?(name)
    end
    private_class_method :turned?

    # The last names of the classes that a text puts below another, and of
    # the ones that it mixes a module into.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.joined(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        hosts = nil #: Hash[[Integer, Integer], String]?
        pending = [Trees.of(text).value] #: Array[Prism::Node]
        while (node = pending.pop)
          found << node.name.to_s if node.is_a?(Prism::ClassNode) && node.superclass
          if node.is_a?(Prism::CallNode) && handed_modules(node)
            host = (hosts ||= hosts(text))[[node.location.start_offset, node.location.end_offset]]
            found << host if host
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      found
    end

    # The last names of the modules that the texts give to relations, by
    # `extending` and by the `extend:` of an association, nil for any.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[String?]
    def self.extending(texts)
      found = Set.new #: Set[String?]
      texts.each_value do |text|
        next unless text.match?(/\bextending\b|\bextend\b *(?::|=>)/)

        pending = [Trees.of(text).value] #: Array[Prism::Node]
        while (node = pending.pop)
          given = [] #: Array[Prism::Node]
          given = node.arguments&.arguments || [] if node.is_a?(Prism::CallNode) && node.name == :extending
          given = [node.value] if node.is_a?(Prism::AssocNode) && node.key.is_a?(Prism::SymbolNode) && node.key.unescaped == "extend"
          given.flat_map { _1.is_a?(Prism::ArrayNode) ? _1.elements : [_1] }.each do |each|
            found << (each.name.to_s if each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode))
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      found.to_a
    end

    # An unbound method of a module can run on an object that does not
    # include it. The lookup and the binding can be in different files.
    # Only the receiver lists on the interfaces need this question.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.rebound(texts)
      found = Set.new #: Set[String]
      return found unless texts.each_value.any? { _1.match?(/\bbind(?:_call)?\b/) }

      looked_up = Set.new #: Set[String]
      dynamic = false
      sources = Set.new #: Set[String]
      texts.each do |path, text|
        next unless text.include?("instance_method")

        calls(path, text).each do |node, _, _|
          name = node.name.to_s
          if SENDS.include?(node.name)
            first = node.arguments&.arguments&.first
            name = first.unescaped if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          end
          next unless %w[instance_method public_instance_method].include?(name)

          # A local or another constant can hold the module. A literal
          # method name still identifies the definitions it can supply.
          argument = node.arguments&.arguments&.at(SENDS.include?(node.name) ? 1 : 0)
          if argument.is_a?(Prism::SymbolNode) || argument.is_a?(Prism::StringNode)
            looked_up << argument.unescaped
          else
            dynamic = true
          end
          on = node.receiver
          found << on.name.to_s if on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)
        end
      end
      # A helper in another file can supply the module and construct
      # the method name. The constant naming the module then matters
      # even where nothing spells the method. A declaration or a plain
      # inclusion on its own does not hand the module on as a value.
      if dynamic
        texts.each_value do |text|
          structural = Set.new #: Set[Prism::Node]
          Trees.nodes(Trees.of(text).value).each do |part|
            case part
            when Prism::ModuleNode, Prism::ClassNode then structural << part.constant_path
            when Prism::CallNode
              receiver = part.receiver
              if %i[instance_method public_instance_method included_modules ancestors].include?(part.name) &&
                 (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode))
                sources << receiver.name.to_s
              end
              if part.receiver.nil? && %i[include prepend extend].include?(part.name)
                structural.merge(part.arguments&.arguments || [])
              end
            when Prism::ConstantReadNode, Prism::ConstantPathNode
              found << part.name.to_s unless structural.include?(part)
            when Prism::SymbolNode, Prism::StringNode
              looked_up << part.unescaped
              found << part.unescaped.split("::").last.to_s if part.unescaped.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
            end
          end
        end
      end
      # A class can supply the module through the owner of an inherited
      # method, or by letting a caller search its included modules.
      unless sources.empty?
        texts.each do |path, text|
          next unless text.include?("include") || text.include?("prepend")

          Outline.of(text, path: path).each do |space|
            next unless sources.include?(space.name.split("::").last.to_s)

            space.includes.each { |ref| found << ref.path.split("::").last.to_s }
          end
        end
      end
      unless looked_up.empty?
        lengths = dynamic ? looked_up.map(&:bytesize).uniq.sort : [] #: Array[Integer]
        Redefined.definitions(texts).each do |place|
          named = place.names&.any? do |key|
            key.is_a?(String) ? assembled?(key, looked_up, lengths) : looked_up.any? { key.match?(_1) }
          end
          place.owners&.each do |owner|
            last = owner.split("::").last.to_s
            found << last if named || (dynamic && assembled?(last, looked_up, lengths))
          end
        end
      end
      found
    end

    # A dynamic lookup can join literal pieces of either name. Keep
    # reachable offsets so overlapping pieces need no backtracking.
    #: (String, Set[String], Array[Integer]) -> bool
    def self.assembled?(name, pieces, lengths)
      return true if pieces.include?(name)
      return false if lengths.empty? || name.empty?

      offsets = Set[0]
      name.bytesize.times do |start|
        next unless offsets.include?(start)

        lengths.each do |size|
          break if start + size > name.bytesize

          offsets << start + size if size.positive? && pieces.include?(name.byteslice(start, size).to_s)
        end
      end
      offsets.include?(name.bytesize)
    end
    private_class_method :assembled?

    # The key of variables_written that says which modules code run after the
    # boot mixes in (mixed_later): their last names, or ANY_MODULE.
    MIXED = "modules mixed in after the boot" #: String
    ANY_MODULE = "*" #: String

    # What an example of RSpec's begins an expectation with. An example
    # answers it, and no class does.
    EXPECTING = %i[expect is_expected].freeze #: Array[Symbol]

    # What the boot ran of the blocks that a text hands to a call: the load
    # hooks it ran, each with the one class it ran on or nil for several,
    # and the names of the calls with a block and of the constants, of those
    # that this module knows as Ruby's or Rails', that a text defines
    # itself, so a call of the name says nothing. made names the methods of
    # the app's own that make a module ("Search.[]").
    Boot = Data.define(
      :hooks, #: Hash[String, String?]
      :own, #: Set[String]
      :made #: Set[String]
    )

    # @rbs texts: Hash[String, String]
    # @rbs hooks: Hash[String, String?]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Hash[String, String?], Array[Redefined::Definition]) -> Boot
    def self.boot(texts, hooks, definitions)
      asked = [*BODIES, *BOOT_CALLS, :new, :configure, :on_load, :singleton_class, :each, *EXPECTING].map(&:to_s)
      own = asked.select { |name| definitions.any? { gives?(_1, name) && (name != "new" || (_1.owners || []).any? { |owner| MAKERS.include?(owner.split("::").last) }) } }
      constants = MAKERS.select { |name| texts.each_value.any? { _1.match?(/\b(?:class|module)\s+(?:\w+::)*#{name}\b|\b#{name}\s*(?:\|\|)?=[^=~]/) } }
      Boot.new(hooks:, own: [*own, *constants].to_set, made: made(texts, definitions))
    end

    # The statements that run on an object the text settles though the text
    # does not name its class: each statement of a concern's `included` and
    # `class_methods` blocks, with the concern's last name and the offset of
    # the call, since it runs where the concern is mixed in, and each of a
    # body on Rails.application, with nil. Keyed by the path and the offset,
    # as a definition is.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> Hash[[String, Integer], [String, Integer]?]
    def self.hosted(texts, definitions)
      found = {} #: Hash[[String, Integer], [String, Integer]?]
      texts.each do |path, text|
        next unless text.match?(/\bincluded\b|\bclass_methods\b|Rails\.application\b/)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ModuleNode
            concern = node.name.to_s
            statements_of(node.body).each do |call|
              next unless call.is_a?(Prism::CallNode) && %i[included class_methods].include?(call.name) && call.receiver.nil? && call.arguments.nil?
              # Another method of the name may run the block on another object.
              next if definitions.any? { |one| gives?(one, call.name.to_s) && (one.owners.nil? || one.owners.any? { [concern, Redefined::ANY, *CONCERNED].include?(_1.split("::").last) }) }

              block = call.block
              statements_of(block.is_a?(Prism::BlockNode) ? block.body : nil).each { found[[path, _1.location.start_offset]] = [concern, call.location.start_offset] }
            end
          when Prism::SingletonClassNode
            statements_of(node.body).each { found[[path, _1.location.start_offset]] = nil } if node.expression.slice == "Rails.application"
          when Prism::DefNode
            found[[path, node.location.start_offset]] = nil if node.receiver&.slice == "Rails.application"
          end
        end
      end
      found
    end

    # The last names of what a module gets `included` and `class_methods` from.
    CONCERNED = %w[Concern Module Object Kernel BasicObject].freeze #: Array[String]

    #: (Prism::Node?) -> Array[Prism::Node]
    def self.statements_of(body) = body.is_a?(Prism::StatementsNode) ? body.body : []
    private_class_method :statements_of

    # The methods on a constant that end with a Module.new and leave nowhere
    # else, as "Search.[]", by the constant's last name, where nothing else
    # in the texts may answer the name there.
    #: (Hash[String, String], Array[Redefined::Definition]) -> Set[String]
    def self.made(texts, definitions)
      making = texts.select { |_, text| text.include?("Module.new") }.flat_map do |path, text|
        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each { |node| nodes.concat(node.compact_child_nodes) }
        nodes.filter_map { |node| [path, node.location.start_line] if node.is_a?(Prism::DefNode) && makes_module?(node) }
      end.to_set
      named = definitions.select { making.include?([_1.path, _1.line]) && _1.singleton }
      named.flat_map do |definition|
        (definition.owners || []).product(definition.names || []).filter_map do |owner, name|
          next unless name.is_a?(String)

          last = owner.split("::").last
          others = definitions.select { |each| gives?(each, name) && (each.owners.nil? || each.owners.any? { |other| other == Redefined::ANY || other.split("::").last == last }) }
          "#{last}.#{name}" if others.all? { named.include?(_1) }
        end
      end.to_set
    end
    private_class_method :made

    #: (Prism::DefNode) -> bool
    def self.makes_module?(node)
      body = node.body
      last = body.body.last if body.is_a?(Prism::StatementsNode)
      return false unless last.is_a?(Prism::CallNode) && last.name == :new && last.receiver&.slice == "Module"

      body.is_a?(Prism::StatementsNode) && body.body.none? { leaves?(_1) }
    end
    private_class_method :makes_module?

    # Whether an expression that a mixer gets gives one module however often
    # its file is loaded: self, a module that the call makes, and what a
    # call of a library's method on a constant gives, as
    # `Rails.application.routes.url_helpers` does, or a method of the app's
    # own that makes a module. A local is one where its text writes the name
    # once, with such a call (locals). One that picks, as a condition does,
    # may give another the next time.
    #: (Prism::Node?, Boot, ?Hash[Symbol, Array[Prism::Node?]]) -> bool
    def self.one_module?(node, boot, locals = {})
      case node
      when Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode then true
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? && one_module?(body.body.first, boot, locals)
      when Prism::LocalVariableReadNode
        written = locals.fetch(node.name, [])
        written.one? && written.first.is_a?(Prism::CallNode) && one_module?(written.first, boot)
      when Prism::CallNode
        return runs_block?(node, boot) if node.name == :new

        receiver = node.receiver
        return false if receiver.nil? || node.block || node.safe_navigation? || !one_module?(receiver, boot, locals)

        LIBRARY_MODULES.include?(node.name) && node.arguments.nil? || boot.made.include?("#{receiver.slice.split("::").last}.#{node.name}")
      else false
      end
    end
    private_class_method :one_module?

    # The methods of a library that give one module on each call.
    LIBRARY_MODULES = %i[application routes url_helpers mounted_helpers helpers singleton_class].freeze #: Array[Symbol]

    # Each local that a text names, with the values it writes to it: nil
    # stands for a parameter, or for a write of another form.
    #: (String) -> Hash[Symbol, Array[Prism::Node?]]
    def self.locals(text)
      found = {} #: Hash[Symbol, Array[Prism::Node?]]
      pending = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        pending.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode then (found[node.name] ||= []) << node.value
        when Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::BlockLocalVariableNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
          (found[node.name] ||= []) << nil
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
          (name = node.name) && (found[name] ||= []) << nil
        end
      end
      found
    end

    # Whether one of the constants, or a constant that one of them is
    # written as, may hold another module when a file is loaded again: a
    # text writes it with a value that is no such module, or in a statement
    # that the boot may have skipped.
    #: (Hash[String, String], Set[String], Boot) -> bool
    def self.swapped?(texts, names, boot)
      asked = names.dup
      writes = texts.each_value.flat_map { |text| text.match?(/[A-Z]\w*\s*(?:\|\||&&)?=[^=~>]/) ? constant_values(text, boot) : [] }.group_by(&:first)
      pending = names.to_a
      while (name = pending.pop)
        (writes[name] || []).each do |_, value|
          return true unless value && one_module?(value, boot)

          other = value.slice.split("::").last.to_s
          pending << other if (value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode)) && asked.add?(other)
        end
      end
      false
    end
    private_class_method :swapped?

    # Each constant that a text writes, by its last name, with its value, or
    # nil where the boot may have skipped the write, or where the write is
    # none of the two plain ones.
    #: (String, Boot) -> Array[[String, Prism::Node?]]
    def self.constant_values(text, boot)
      found = [] #: Array[[String, Prism::Node?]]
      left = skipped(text, boot)
      pending = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        pending.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantWriteNode then found << [node.name.to_s, left.none? { _1.cover?(node.location.start_offset) } ? node.value : nil]
        when Prism::ConstantPathWriteNode
          found << [node.target.name.to_s, left.none? { _1.cover?(node.location.start_offset) } ? node.value : nil]
        when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          found << [node.name.to_s, nil]
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          found << [node.target.name.to_s, nil]
        end
      end
      found
    end
    private_class_method :constant_values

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

    # Each call that may run after the boot: one in a def, in a lambda, or
    # in a block other than BOOT_BLOCKS, which runs when it is called (a
    # block of IMMEDIATE_BLOCKS runs where the code around it does), with
    # whether it is one with no receiver on a module that the block around
    # it makes, or on an example of RSpec's, which is none.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[[Prism::CallNode, bool]]
    def self.late_calls(path, text) = calls(path, text).filter_map { |node, own, later| [node, own] if later }
    private_class_method :late_calls

    # Each call of a text, with what late_calls says of it, and whether it
    # may run after the boot. Given what the boot ran, a call that the boot
    # may have skipped is one too: only what runs whenever the file does is
    # not. Every call is one where held is given: the boot did not run the
    # file, and a class statement there of a name that held lacks makes a
    # class.
    # @rbs path: String
    # @rbs text: String
    # @rbs held: Set[String]?
    # @rbs boot: Boot?
    #: (String, String, ?held: Set[String]?, ?boot: Boot?) -> Array[[Prism::CallNode, bool, bool]]
    def self.calls(path, text, held: nil, boot: nil)
      spec = spec?(path)
      late = [] #: Array[[Prism::CallNode, bool, bool]]
      root = Trees.of(text).value
      values = matchers(path, root)
      pending = [[root, !held.nil?, false]] #: Array[[Prism::Node, bool, bool]]
      until pending.empty?
        node, deferred, fresh = pending.pop || break
        late << [node, values.include?(node) || (fresh && node.receiver.nil?), deferred || (!boot.nil? && unsure?(node))] if node.is_a?(Prism::CallNode)
        fresh = !held.include?(node.name.to_s) if held && node.is_a?(Prism::ClassNode)
        fresh &&= node.expression.is_a?(Prism::SelfNode) if node.is_a?(Prism::SingletonClassNode)
        block = (node.block if node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode))
        if block && node.is_a?(Prism::CallNode)
          maker = (node.receiver&.slice&.delete_prefix("::") if node.name == :new)
          # A class made from another shares its objects' calls.
          made = maker == "Module" || (maker == "Class" && node.arguments.nil?)
          made ||= spec && spec_self?(node)
          # A block that runs where it is written with the self around it
          # keeps what self is there.
          made ||= fresh && LEXICAL_BLOCKS.include?(node.name)
        end
        parts(node, boot).each do |part, left|
          pending << [part, deferred || left, block ? part.equal?(block) && made == true : fresh && !node.is_a?(Prism::DefNode)]
        end
      end
      late
    end
    private_class_method :calls

    # Whether a call that its text reaches may not run: one with `&.`, and
    # one whose receiver or argument may leave the code around it.
    #: (Prism::CallNode) -> bool
    def self.unsure?(node) = node.safe_navigation? || [node.receiver, node.arguments].any? { !_1.nil? && leaves?(_1) }
    private_class_method :unsure?

    # The parts of a text, as ranges of bytes, that the boot may have left
    # out when it ran the file: the bodies of its defs and lambdas, the
    # blocks that may run later, and the statements that may be skipped.
    # @rbs text: String
    # @rbs boot: Boot
    #: (String, Boot) -> Array[Range[Integer]]
    def self.skipped(text, boot)
      found = [] #: Array[Range[Integer]]
      pending = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        found << (node.location.start_offset...node.location.end_offset) if node.is_a?(Prism::CallNode) && unsure?(node)
        parts(node, boot).each do |part, left|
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
    # later. Given what the boot ran, what a condition, a loop, or a rescue
    # may skip is one too, and so is what comes after a part that may leave.
    #: (Prism::Node, Boot?) -> Array[[Prism::Node, bool]]
    def self.parts(node, boot)
      left = node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode) || (!boot.nil? && may_skip?(node))
      block = node.block if node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode)
      later = block && node.is_a?(Prism::CallNode) && !(boot ? runs_block?(node, boot) : (BOOT_BLOCKS + IMMEDIATE_BLOCKS).include?(node.name))
      node.compact_child_nodes.flat_map do |child|
        next again(child, left) if child.is_a?(Prism::BlockNode) && child.equal?(block) && boot && node.is_a?(Prism::CallNode) && (named = hook(node, boot)) && boot.hooks.fetch(named).nil?

        part = [child, left || (later == true && child.equal?(block))] #: [Prism::Node, bool]
        left ||= !boot.nil? && leaves?(child)
        [part]
      end
    end
    private_class_method :parts

    # The statements of a block that the boot ran, and that runs again on
    # each further object it is for: `ActiveSupport.on_load` with a name that
    # several classes run. What it does to self is new each time. A class or
    # module statement there opens the one it opened before.
    #: (Prism::BlockNode, bool) -> Array[[Prism::Node, bool]]
    def self.again(block, left)
      body = block.body
      return [[block, true]] unless body.is_a?(Prism::StatementsNode)

      body.body.map do |statement|
        opens = (statement.is_a?(Prism::ClassNode) || statement.is_a?(Prism::ModuleNode)) && statement.constant_path.slice.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        part = [statement, left || !opens] #: [Prism::Node, bool]
        left ||= leaves?(statement)
        part
      end
    end
    private_class_method :again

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

    # The classes whose `new` runs its block at once.
    MAKERS = %w[Module Class Struct].freeze #: Array[String]
    # Rails' calls whose block runs whenever the app boots, on what Rails
    # answers them with.
    BOOT_CALLS = %i[to_prepare after_initialize before_initialize].freeze #: Array[Symbol]
    BOOT_RECEIVERS = %w[config Rails.application.config Rails.configuration Rails.application.reloader ActiveSupport::Reloader].freeze #: Array[String]

    # Whether the boot ran the block of a call that it ran, and ran it
    # whenever it runs the call: a body of a class or a module, or on self,
    # one that makes a class or a module, what Rails runs at each boot, the
    # app's own `configure`, and a load hook that the boot ran. A name that
    # a text defines is not Ruby's, and `tap` and `then` are left out, since
    # a library's object may have its own. An `each` runs its block for no
    # element of an empty list, so only one on a list that the text writes
    # with an element counts, and a load hook of a class that the boot did
    # not load runs its block later, if ever.
    #: (Prism::CallNode, Boot) -> bool
    def self.runs_block?(call, boot)
      return false if boot.own.include?(call.name.to_s) && call.name != :new

      given = call.receiver
      receiver = given.is_a?(Prism::LocalVariableReadNode) ? "" : given&.slice.to_s.delete_prefix("::")
      case call.name
      when :new then MAKERS.include?(receiver) && !boot.own.include?(receiver) && !boot.own.include?("new")
      when :configure then receiver == "Rails.application"
      when :each then given.is_a?(Prism::ArrayNode) && given.elements.any? { !_1.is_a?(Prism::SplatNode) }
      when :on_load
        named = hook(call, boot)
        !named.nil? && !boot.hooks.fetch(named).nil?
      else BOOT_CALLS.include?(call.name) ? BOOT_RECEIVERS.include?(receiver) : BODIES.include?(call.name) && body_of?(given, boot)
      end
    end
    private_class_method :runs_block?

    # The name of the load hook that a call gives its block to, where the
    # boot ran that hook, on one class or on several.
    #: (Prism::CallNode, Boot) -> String?
    def self.hook(call, boot)
      return unless call.name == :on_load && !boot.own.include?("on_load")

      named = call.arguments&.arguments&.first
      receiver = call.receiver&.slice.to_s.delete_prefix("::")
      name = case named
             when Prism::SymbolNode then named.unescaped if receiver == "ActiveSupport"
             when Prism::StringNode then named.unescaped if LoadedBlocks::LOADERS.include?(receiver)
             end
      name if name && boot.hooks.key?(name)
    end
    private_class_method :hook

    # Whether an expression is self, a constant, or the class of one's own
    # object, which answer class_eval and its kin with Ruby's own method.
    #: (Prism::Node?, Boot) -> bool
    def self.body_of?(node, boot)
      case node
      when nil, Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode then true
      when Prism::CallNode then node.name == :singleton_class && !boot.own.include?("singleton_class") && body_of?(node.receiver, boot)
      else false
      end
    end
    private_class_method :body_of?

    # Whether a statement may end the code around it before the next one runs:
    # one with a return, a next, a throw, or a raise outside every def in it.
    # A next, a break, or a redo in a block of the statement, as in
    # `validate { next if draft? }`, ends that block or the call that runs it.
    #: (Prism::Node) -> bool
    def self.leaves?(statement)
      pending = [[statement, false]] #: Array[[Prism::Node, bool]]
      while (entry = pending.pop)
        node, inside = entry
        return true if (inside ? JUMPS - OF_BLOCKS : JUMPS).any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && LEAVING_CALLS.include?(node.name))
        next if node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)

        inside ||= node.is_a?(Prism::BlockNode)
        node.compact_child_nodes.each { pending << [_1, inside] }
      end
      false
    end
    private_class_method :leaves?

    JUMPS = [Prism::ReturnNode, Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]
    # The jumps that end a block, not the code around it.
    OF_BLOCKS = [Prism::BreakNode, Prism::NextNode, Prism::RedoNode].freeze #: Array[singleton(Prism::Node)]
    LEAVING_CALLS = %i[raise fail throw exit exit! abort].freeze #: Array[Symbol]

    #: (String) -> bool
    def self.spec?(path) = path.start_with?("spec/") || path.include?("/spec/") || path.end_with?("_spec.rb")

    # An escape or adjacent literals can hide a complete name from a
    # substring search. Keep the decoded names once per tree, since every
    # constructor asks about the same files.
    #: (Prism::Node) -> Set[String]
    def self.literal_names(root)
      Trees.once(root, :closed_world_literal_names) do
        names = Set.new #: Set[String]
        Trees.nodes(root).each do |node|
          next unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ||
                      node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

          name = Outline.spelled(node)&.scrub&.split("::")&.last
          names << name if name
        end
        names
      end
    end
    private_class_method :literal_names

    # Minitest ignores a block. The signature cannot express all block
    # passes, including explicit nil, without losing the argument count.
    #: (String) -> bool
    def self.equality_block?(text)
      return false unless text.include?("assert_equal")

      Trees.nodes(Trees.of(text).value).any? do |node|
        node.is_a?(Prism::CallNode) && node.name == :assert_equal && !node.block.nil?
      end
    end

    # A proxy takes the method name first. The two RSpec entry points
    # take the object before the name. A Method or Proc may receive its
    # arguments in another file, so count a literal naming the API too.
    PROXY_STUBS = %i[add_stub add_simple_stub add_message_expectation add_simple_expectation].freeze #: Array[Symbol]
    MOCK_MESSAGES = %i[allow_message expect_message].freeze #: Array[Symbol]
    STUBS = (%w[stub stubs expects receive receive_messages receive_message_chain should_receive] +
             (PROXY_STUBS + MOCK_MESSAGES).map(&:to_s)).to_set.freeze #: Set[String]

    #: (String, String) -> bool
    def self.assertion_stub?(text, name)
      return false unless text.match?(/stub|expect|receive|allow_message/) || Outline.hides_name?(text)

      root = Trees.of(text).value
      return true if literal_names(root).intersect?(STUBS)

      Trees.nodes(root).any? do |node|
        next false unless node.is_a?(Prism::CallNode)
        next false unless MOCK_MESSAGES.include?(node.name) || PROXY_STUBS.include?(node.name)

        arguments = node.arguments&.arguments || []
        next true if arguments.any? { _1.is_a?(Prism::SplatNode) }

        target = Outline.spelled(arguments.at(MOCK_MESSAGES.include?(node.name) ? 1 : 0))
        !target || target == name
      end
    end

    # The first place ("path:line") where a text spells the name of a
    # library's constant or method for a call to write: a symbol or a string
    # of it, whoever takes it, since a list of the calls that write a name is
    # never whole, or an assignment to the constant. A `def` of a method's
    # name is Redefined's to read, and a name that a text computes is outside
    # what a library's type stands on (Contracts::LIBRARY_VALUES).
    # held names the classes that the booted app holds, where a
    # `delegate` is Active Support's in every text: a name that such a line
    # in their body gives is a method the boot made (delegated), so it is no
    # place here.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    # @rbs held: Set[String]
    #: (Hash[String, String], String, ?held: Set[String]) -> String?
    def self.spelled(texts, name, held: Set.new)
      inside, last = ["", *name.split("::")].last(2)
      texts.sort.each do |path, text|
        root = Trees.of(text).value
        next unless last && (text.include?(last) || literal_names(root).include?(last))

        given = delegated(root.statements, held)
        nodes = [[root, nil]] #: Array[[Prism::Node, String?]]
        nodes.each do |node, around|
          case node
          when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
            return "#{path}:#{node.location.start_line}" if Outline.spelled(node)&.scrub&.split("::")&.last == last && !given.key?(node)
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

    # Each class that a text puts below another, by its last name, with that
    # one as the text writes it. A class whose name a text takes for two may
    # have two parents, which an outline of the text keeps as one.
    # @rbs text: String
    #: (String) -> Array[[String, String]]
    def self.class_lines(text)
      found = [] #: Array[[String, String]]
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        found << [node.name.to_s, node.superclass&.slice.to_s.delete_prefix("::")] if node.is_a?(Prism::ClassNode) && node.superclass
        nodes.concat(node.compact_child_nodes)
      end
      found
    end

    # Which of the constants, each by its last name, a text may give a value
    # in another way than a class or module statement does: an assignment, or
    # a symbol or a string that a call such as const_set may take. A
    # const_set of a name that the text does not spell may give each.
    # @rbs texts: Array[String]
    # @rbs names: Array[String]
    # @rbs beside: bool -- whether a word counts only in a text that holds const_set
    #: (Array[String], Array[String], ?beside: bool) -> Array[String]
    def self.constants_given(texts, names, beside: false)
      word = /\b(?:const_set|#{Regexp.union(names)})\b/
      found = Set.new #: Set[String]
      texts.each do |text|
        next unless text.match?(word)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          case node
          when Prism::SymbolNode, Prism::StringNode
            found << node.unescaped.scrub.split("::").last.to_s if !beside || text.include?("const_set")
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode
            found << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
            found << node.target.name.to_s
          when Prism::ConstantPathTargetNode
            found << node.name.to_s
          when Prism::CallNode
            name = node.arguments&.arguments&.first
            return names if node.name == :const_set && !name.is_a?(Prism::SymbolNode) && !name.is_a?(Prism::StringNode)
          end
          nodes.concat(node.compact_child_nodes)
        end
      end
      names.select { found.include?(_1) }
    end

    # Read a literal selector or a pair of joined strings without evaluating app code.
    #: (Prism::Node?) -> Symbol?
    def self.namespace_selector(node)
      case node
      when Prism::SymbolNode, Prism::StringNode
        node.unescaped.scrub.to_sym
      when Prism::CallNode
        left = node.receiver
        right = node.arguments&.arguments&.first
        if node.name == :+ && left.is_a?(Prism::StringNode) && right.is_a?(Prism::StringNode)
          (left.unescaped.scrub + right.unescaped.scrub).to_sym
        end
      end
    end

    # A nested class or module can shadow the first constant of a path.
    # Opening a top-level namespace to extend it, as a Rails test helper
    # often opens ActiveSupport, leaves that first lookup alone.
    #: (String, String) -> bool
    def self.shadows_namespace?(text, name)
      return false unless text.include?(name) || text.match?(/\b(?:const_set|autoload|stub_const)\b/) || text.match?(MIXING)
      return true if constants_given([text], [name], beside: true).any?

      root = Trees.of(text).value
      invoked = {} #: Hash[Prism::Node, Prism::CallNode]
      nodes = [[root, false]] #: Array[[Prism::Node, bool]]
      nodes.each do |node, nested|
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          if (path.is_a?(Prism::ConstantReadNode) || path.is_a?(Prism::ConstantPathNode)) && path.name.to_s == name
            return true unless path.slice == "::#{name}" || (!nested && path.slice == name)
          end
        when Prism::CallNode
          receiver = node.receiver
          invoked[receiver] = node if receiver.is_a?(Prism::CallNode) && %i[call [] bind_call].include?(node.name)
          selector = node.name
          args = node.arguments&.arguments || []
          cursor = node
          while SENDS.include?(selector) || METHOD_OBJECTS.include?(selector)
            target = namespace_selector(args.first) or break
            if SENDS.include?(selector)
              args = args.drop(1)
            else
              # A captured writer can take any key unless called immediately.
              call = invoked.fetch(cursor, nil)
              return true if !call && %i[const_set autoload stub_const].include?(target)
              break unless call

              cursor = call
              args = call.arguments&.arguments || []
              args = args.drop(1) if call.name == :bind_call
            end
            selector = target
          end
          if %i[const_set autoload stub_const].include?(selector)
            key = args.first
            # Rails takes the scope and name separately, RSpec takes a path.
            if selector == :stub_const && args.size >= 3 && !key.is_a?(Prism::StringNode)
              key = args[1]
            end
            return true unless key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
            return true if key.unescaped.scrub.split("::").last == name
          end
        end
        inside = nested || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
        node.compact_child_nodes.each { nodes << [_1, inside] }
      end
      false
    end

    # Whether a text may give classes a `delegate` of the app's own: it
    # defines one, or it spells the name where a call may write it. The name
    # of Ruby's library, which `require` or a Steepfile's `library` takes,
    # is no such place.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> bool
    def self.own_delegate?(texts, definitions)
      return true if definitions.any? { _1.names&.include?("delegate") }

      texts.any? do |path, text|
        next false unless text.include?("delegate")

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.any? do |node|
          next true if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.scrub == "delegate"

          if node.is_a?(Prism::CallNode) && node.receiver.nil? && (node.name == :require || (node.name == :library && path == "Steepfile"))
            nodes.concat((node.arguments&.arguments || []).reject { _1.is_a?(Prism::StringNode) })
          else
            nodes.concat(node.compact_child_nodes)
          end
          false
        end
      end
    end

    # The symbols that a `delegate` line gives as the names of the methods
    # it makes, where it is a statement of the body of a class or module
    # that the booted app holds, written at the top of a text or in the body
    # of another such one. The boot ran that line, and the method it made is
    # in what the app answers of the name and in Redefined's definitions.
    # @rbs body: Prism::Node?
    # @rbs held: Set[String]
    # @rbs nesting: Array[String]
    #: (Prism::Node?, Set[String], ?Array[String]) -> Hash[Prism::Node, true]
    def self.delegated(body, held, nesting = [])
      found = {} #: Hash[Prism::Node, true]
      found.compare_by_identity
      return found if held.empty? || !body.is_a?(Prism::StatementsNode)

      body.body.each do |node|
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          found.merge!(delegated(node.body, held, [*nesting, path.slice])) if path.is_a?(Prism::ConstantReadNode) || (path.is_a?(Prism::ConstantPathNode) && path.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/))
        when Prism::CallNode
          next unless node.name == :delegate && node.receiver.nil? && node.block.nil? && held.include?(nesting.join("::"))

          given = node.arguments&.arguments || [] #: Array[Prism::Node]
          names = given.grep(Prism::SymbolNode)
          names.each { found[_1] = true } if given.last.is_a?(Prism::KeywordHashNode) && names.size == given.size - 1
        end
      end
      found
    end
    private_class_method :delegated

    # Every name that a text spells as a symbol or a string, as spelled
    # looks for one, for a caller that asks about many. The label of a
    # keyword argument, as in `before_action :find, only: :show`, names an
    # option and is left out.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.names_spelled(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          found << node.unescaped.scrub.split("::").last.to_s if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
          nodes.concat(node.is_a?(Prism::KeywordHashNode) ? options(node) : node.compact_child_nodes)
        end
      end
      found
    end

    # What the keyword arguments of a call hold, without the labels.
    # @rbs node: Prism::KeywordHashNode
    #: (Prism::KeywordHashNode) -> Array[Prism::Node]
    def self.options(node)
      node.elements.flat_map { |element| element.is_a?(Prism::AssocNode) && element.operator_loc.nil? ? [element.value] : element.compact_child_nodes }
    end
    private_class_method :options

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

    # The calls of RSpec's matcher `include` in a spec: the ones with no
    # receiver that stand for a value, as in `expect(names).to include("a")`
    # or `include(1).and include(2)`. As a statement, in a class's body or in
    # `Class.new { }`, it mixes in, and a spec may open a class of the app. A
    # class answers `include` itself, so in its body the value is what the
    # class gives after it took the module in.
    # @rbs path: String
    # @rbs root: Prism::Node
    #: (String, Prism::Node) -> Set[Prism::Node]
    def self.matchers(path, root)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      left = spec?(path) ? [[root, false]] : [] #: Array[[Prism::Node, bool]]
      while (node, inside = left.pop)
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then inside = true
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then inside = false
        end
        left.concat(node.compact_child_nodes.map { [_1, inside] })
        next if inside || !node.is_a?(Prism::CallNode)

        [node.receiver, *(node.arguments&.arguments || [])].each { |each| found << each if each.is_a?(Prism::CallNode) && each.name == :include && each.receiver.nil? }
      end
      found
    end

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

    # Literals that are never a module, so a mixer handed only those raises
    # and mixes in nothing.
    NOT_MODULES = [Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode,
                   Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode].freeze #: Array[singleton(Prism::Node)]

    #: (Prism::CallNode, Hash[Integer, Array[String]]) -> bool
    def self.late_mixin?(node, given)
      arguments = node.arguments&.arguments || []
      return false if MIXERS.include?(node.name) && !arguments.empty? && arguments.all? { |each| NOT_MODULES.any? { each.is_a?(_1) } }
      first = arguments.first
      # Compared as text: a literal of bytes that are not UTF-8 names no
      # mixer, and to_sym would raise on it.
      named = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
      return MIXERS.include?(node.name) unless SENDS.include?(node.name) || METHOD_OBJECTS.include?(node.name)
      return MIXERS.any? { _1.name == named } if named

      # An interpolated name can only mix in a module if the literal
      # boundaries fit a mixer. A nested send can still dispatch another name.
      if SENDS.include?(node.name) && (first.is_a?(Prism::InterpolatedStringNode) || first.is_a?(Prism::InterpolatedSymbolNode))
        left = first.parts.first
        right = first.parts.last
        prefix = left.is_a?(Prism::StringNode) ? left.unescaped.b : ""
        suffix = right.is_a?(Prism::StringNode) ? right.unescaped.b : ""
        return false unless [*MIXERS, *SENDS, *METHOD_OBJECTS].any? { _1.name.start_with?(prefix) && _1.name.end_with?(suffix) }
      end

      names = given[first.location.start_offset] if first && GivenNames.read?(first)
      return MIXERS.any? { names.include?(_1.name) } if names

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

# Redefined reads these lists at load, so it comes after them.
require_relative "names/loaded_blocks"
require_relative "redefined"
