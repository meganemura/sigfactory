# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "names/computed_names"
require_relative "names/held_constants"
require_relative "facts"
require_relative "assigned"
require_relative "checker/implements"
require_relative "parameters"
require_relative "route_reach"
require_relative "rails/record_mails"
require_relative "trees"

module Sigfactory
  # What self is in the defs of a view helper that a class includes too,
  # as `ApplicationHelper` in a controller. The views and that class share
  # no class but Object, so RBS can give the module no self type, and the
  # checker refuses `image_tag` in a def that only a view ever calls.
  #
  # A def gets one of three notes. Where a call on the class and one on a
  # view may reach it, self is a union of every class that holds the module
  # and of the view: the checker answers a call on a union only where each
  # member answers it, so `image_tag` there stays refused, as it fails on the
  # controller. Where nothing outside the views names the def, self is the
  # view alone. Where only the class does, as a callback that redirects, self
  # is the classes alone.
  #
  # The last two say that no call was missed, so they are asked by the
  # name and not by a list of ways to call: any mention of the name that is
  # not a call with no receiver in code that runs on a view counts as a
  # call on the class. So does a call by a computed name that may land on
  # such an object, a name a signature declares, which a library may call,
  # and a route's action. The tests are read for who includes the module,
  # and their calls are not callers: a test of a helper runs in no request.
  #
  # A module that the texts hand to anything but `include`, `prepend`, or
  # `helper` gets no note, since its holders are then not all known.
  #
  # It is pure: the texts, and what the facts and signatures say of each
  # module in; the notes out. It knows Prism and nothing of Steep, files,
  # or Rails beyond the names of those calls.
  module HelperSelf
    # A module that views mix in and a class includes. view is the type of
    # self in a view. holders are the app's classes that include it, and
    # mixers every class and module of the app that has it among its
    # ancestors. methods holds each instance method by name, with its
    # parameters. selves are the classes and modules whose own code may run
    # on an object of a holder: a holder, what inherits from it, and what
    # each of those has among its ancestors. own are the classes whose every
    # object holds the module, and records the models: an object of either
    # stands for no view, as one that delegates may. called are the names a
    # library may call on a holder.
    Mixed = Data.define(
      :name, #: String
      :view, #: String
      :holders, #: Array[String]
      :mixers, #: Set[String]
      :methods, #: Hash[String, Array[Facts::Parameter]]
      :selves, #: Set[String]
      :own, #: Set[String]
      :records, #: Set[String]
      :called #: Set[String]
    )

    # A note for the checker: at the end of a line of a def, the type of
    # self there. alone says that only views reach the def.
    Note = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String
      :method, #: String
      :type, #: String
      :alone #: bool
    )

    # The texts to read. checked are the files the checker reads, others
    # the app's files with Ruby it does not read, views the Ruby each
    # template compiles to, and unread the texts of templates and files
    # that give no Ruby.
    Texts = Data.define(
      :checked, #: Hash[String, String]
      :others, #: Hash[String, String]
      :views, #: Hash[String, String]
      :unread #: Array[String]
    )

    # A call by a name the text does not give: the class it is written in
    # when it runs on self there, nil for any other receiver, how many
    # arguments the method gets, nil when that is not plain, and what it runs
    # on: :any object, a :view, or a :mailer.
    Computed = Data.define(
      :owner, #: String?
      :passes, #: Integer?
      :on #: Symbol
    )

    # The calls in a class body whose symbols name methods that Rails runs on
    # an object of that class.
    CALLBACKS = /\A(?:prepend_|append_|skip_)?(?:before|after|around)_[a-z_]+\z/ #: Regexp

    # The class above every mailer. A call on a mailer's class runs a method
    # of an object of it.
    MAILER = "ActionMailer::Base" #: String

    # The ways to name a method whose name a computed argument may hold.
    # ComputedNames knows the others, such as a block value and a fold.
    NAMING = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS + %i[alias_method]).freeze #: Array[Symbol]

    # Calls on the module itself that hand out its methods or run code on
    # it, so its name before them says nothing of who runs its defs.
    OPENS = (ClosedWorld::METHOD_OBJECTS + ClosedWorld::BODIES + ClosedWorld::SENDS + %i[extend module_function include? itself then tap dup clone]).freeze #: Array[Symbol]

    # Calls whose block, or whose string, runs on another self. The name
    # alone, as in `method(:instance_eval)`, may reach a caller the text
    # does not show, and with it any code.
    ELSEWHERE = (ClosedWorld::BODIES + ClosedWorld::STRING_EVALS).to_set(&:to_s).freeze #: Set[String]

    # Calls whose block is a method of another object, or of every object
    # of a class.
    DEFINES = %i[define_method define_singleton_method].freeze #: Array[Symbol]

    # The routes whose action the facts do not fix.
    OPEN_ROUTES = ["the controller is not fixed", "the action is not fixed"].freeze #: Array[String]

    # @rbs modules: Array[Mixed]
    # @rbs texts: Texts
    # @rbs routes: Array[Facts::Route]
    # @rbs views: Set[String]
    # @rbs known: ^(String) -> bool
    #: (Array[Mixed], Texts, Array[Facts::Route], Set[String], ^(String) -> bool) -> Array[Note]
    def self.notes(modules, texts, routes, views, known)
      return [] if modules.empty?

      Reach.new(modules, texts, routes, views, known).notes
    end

    # Whether a path holds a test.
    #: (String) -> bool
    def self.test?(path) = path.start_with?("test/", "spec/")

    # The mentions of the texts, and which defs they reach.
    class Reach
      # @rbs @modules: Hash[String, Mixed]
      # @rbs @texts: Texts
      # @rbs @views: Set[String]
      # @rbs @known: ^(String) -> bool
      # @rbs @outside: Set[String]
      # @rbs @within: Hash[[String, String], Set[String]]
      # @rbs @computed: Array[Computed]
      # @rbs @handed: Set[String]
      # @rbs @added: Hash[String, Set[String]]
      # @rbs @defs: Array[[String, String, Prism::DefNode]]
      # @rbs @viewed: Set[String]
      # @rbs @mails: Set[Integer]
      # @rbs @open: bool
      # @rbs @ran: Set[String]
      # @rbs @held: HeldConstants
      # @rbs @mailer: bool
      # @rbs @names: ComputedNames

      # @rbs modules: Array[Mixed]
      # @rbs texts: Texts
      # @rbs routes: Array[Facts::Route]
      # @rbs views: Set[String]
      # @rbs known: ^(String) -> bool
      #: (Array[Mixed], Texts, Array[Facts::Route], Set[String], ^(String) -> bool) -> void
      def initialize(modules, texts, routes, views, known)
        @modules = modules.to_h { [_1.name, _1] }
        @texts = texts
        @views = views
        @known = known
        @outside = routes.to_set(&:action)
        @viewed = Set.new
        @mails = Set.new
        @ran = Set.new
        @mailer = true
        @within = Hash.new { |all, key| all[key] = Set.new }
        @computed = []
        @handed = Set.new
        @added = Hash.new { |all, key| all[key] = Set.new }
        @defs = []
        named = [*texts.checked.values, *texts.others.values].flat_map { Assigned::Code.defined_names(Trees.parse(_1).value) }.to_set
        @names = ComputedNames.new(Set.new, named)
        code = (texts.checked.to_a + texts.others.to_a).reject { |path, _| HelperSelf.test?(path) }.to_h
        @open = routes.any? { OPEN_ROUTES.include?(_1.reason) }
        trees = code.each_value.map { Trees.parse(_1).value }
        trees.each { @ran.merge(RouteReach.run_directly(_1)) }
        @held = HeldConstants.new(trees)
      end

      #: () -> Array[Note]
      def notes
        read
        reached = reach(false)
        viewed = reach(true)
        @defs.filter_map do |path, owner, node|
          mixed = @modules.fetch(owner)
          next if @handed.include?(owner) || (mixed.holders.empty? && @added[owner].empty?)

          line = Implements.note_line(node) or next
          name = node.name.to_s
          alone = !reached.include?([owner, name])
          holders = mixed.holders.map { "::#{_1}" } + (@added[owner].to_a - mixed.holders).sort.map { "(::#{_1} & ::#{owner})" }
          type = if alone then mixed.view
                 elsif viewed.include?([owner, name]) then [*holders, "(#{mixed.view})"].join(" | ")
                 else holders.join(" | ")
                 end
          Note.new(path:, line:, owner:, method: name, type:, alone:)
        end
      end

      private

      #: () -> void
      def read
        @texts.checked.each { |path, text| start(Trees.parse(text).value, path, text, HelperSelf.test?(path) ? :test : :code, checked: true) }
        @texts.others.each do |path, text|
          tree = Trees.parse(text)
          # A template or a configuration file whose Ruby nothing gives.
          next words(text) if path.end_with?(".erb", ".haml", ".slim", ".yml", ".yaml") || !tree.success?

          start(tree.value, path, text, HelperSelf.test?(path) ? :test : :code)
        end
        @texts.views.each { |path, text| start(Trees.parse(text).value, path, text, :view) }
        @texts.unread.each { words(_1) }
      end

      # @rbs tree: Prism::Node
      # @rbs path: String
      # @rbs text: String
      # @rbs kind: Symbol
      # @rbs checked: bool
      #: (Prism::Node, String, String, Symbol, ?checked: bool) -> void
      def start(tree, path, text, kind, checked: false)
        outer = @mails
        @mails = RecordMails.sends(text).to_set(&:offset)
        # A name computed another way than by a send may be any, on any
        # object. A test calls nothing on a class of the app.
        @names.places(tree).each { any } unless kind == :test
        walk(tree, Place.new(path:, kind:, checked:, nesting: [], method: nil, rebound: kind == :run, callback: false))
        @mails = outer
      end

      # The defs a call on an object of a holder may reach, or with view a
      # call on a view, by module and name. A def that is reached reaches what
      # it calls with no receiver.
      #: (bool) -> Set[[String, String]]
      def reach(view)
        all = @modules.values.flat_map { |mixed| mixed.methods.keys.map { [mixed, _1] } } #: Array[[Mixed, String]]
        reached = all.select { |mixed, name| (!view && every?(mixed)) || mixed.called.include?(name) || computed?(mixed, name, view) }.to_set { |mixed, name| [mixed.name, name] } #: Set[[String, String]]
        keys = all.map { |mixed, name| [mixed.name, name] } #: Array[[String, String]]
        names = (view ? @viewed : @outside).dup
        reached.each { names.merge(@within[_1]) }
        loop do
          fresh = keys.select { |key| names.include?(key.last) && reached.add?(key) }
          return reached if fresh.empty?

          fresh.each { names.merge(@within[_1]) }
        end
      end

      # Whether a request, or code that starts one by itself, may run any
      # method of a holder as an action. Such code names the class, or a
      # constant that a text writes, which may hold it.
      #: (Mixed) -> bool
      def every?(mixed)
        @open || @ran.any? do |written|
          last = written.split("::").last.to_s
          @held.held?(written) || @held.writes.key?(last) || mixed.selves.any? { _1.split("::").last == last }
        end
      end

      # Whether a call by a computed name may run the method on an object
      # of a holder, or with view on a view.
      #: (Mixed, String, bool) -> bool
      def computed?(mixed, name, view)
        method = Parameters::Method.new(owner: mixed.name, name:, parameters: mixed.methods.fetch(name), callers: [mixed.name], open: nil, forwarders: [mixed.name], above: [], unfollowed: {}, unasked: nil, stops: nil, mixed: false)
        @computed.any? do |call|
          owner = call.owner
          next false if call.on == :mailer && @mailer && (view || !mixed.selves.include?(MAILER))
          next false if call.on == :view && !view
          next false if owner && @known.(owner) && (view ? mixed.own.include?(owner) || mixed.records.include?(owner) : !mixed.selves.include?(owner))

          Parameters.accepts?(method, call.passes)
        end
      end

      # Every word of a text that gives no Ruby.
      #: (String) -> void
      def words(text)
        text.scan(/[a-zA-Z_][a-zA-Z0-9_]*[?!]?/) { |word| both(word.to_s) }
        @modules.each_key { |name| @handed << name if text.include?(name.split("::").last.to_s) }
      end

      # A name that a class and a view may both be asked.
      #: (String) -> void
      def both(name)
        @outside << name
        @viewed << name
      end

      # A name that code of a class asks of its own object. An object of a
      # class that is no holder may stand for a view, as a SimpleDelegator
      # over one does, and so may one that has a module of a holder.
      #: (String, String?) -> void
      def asked(name, owner)
        @outside << name
        @viewed << name unless owner && @modules.each_value.select { _1.methods.key?(name) }.all? { _1.own.include?(owner) || _1.records.include?(owner) }
      end

      # Where a node stands: its file, whether a request runs that code,
      # the class or module around it, the def's name, whether a block around
      # it, or a string, runs on another self, and whether it is an argument
      # of a callback of the class around it.
      Place = Data.define(
        :path, #: String
        :kind, #: Symbol
        :checked, #: bool
        :nesting, #: Array[String]
        :method, #: String?
        :rebound, #: bool
        :callback #: bool
      )

      class Place
        #: () -> String?
        def owner = nesting.empty? ? nil : nesting.join("::")
      end

      # @rbs node: Prism::Node
      # @rbs place: Place
      #: (Prism::Node, Place) -> void
      def walk(node, place)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          walk(node.superclass, place) if node.is_a?(Prism::ClassNode) && node.superclass
          inner = place.with(nesting: [*place.nesting, node.constant_path.slice.delete_prefix("::")], method: nil, rebound: false)
          walk(node.body, inner) if node.body
          return
        when Prism::SingletonClassNode
          walk(node.expression, place)
          # A def there runs on the class or module, and on no view.
          walk(node.body, place.with(nesting: [*place.nesting, "<singleton>"], method: nil)) if node.body
          return
        when Prism::DefNode then return define(node, place)
        when Prism::AssocNode
          # The key of a hash or a keyword calls nothing.
          walk(node.key, place) unless node.key.is_a?(Prism::SymbolNode)
          key = node.key
          template(node.value, place) if key.is_a?(Prism::SymbolNode) && key.unescaped == "inline"
          walk(node.value, place)
          return
        when Prism::SymbolNode, Prism::StringNode
          return if place.kind == :test

          @mailer = false if node.unescaped == "devise_mailer"
          place.callback ? asked(node.unescaped, place.owner) : both(node.unescaped)
          hand(node.unescaped)
          template(node, place) if node.unescaped.include?("<%")
          any if ELSEWHERE.include?(node.unescaped)
        when Prism::InterpolatedStringNode
          template(node, place) if node.slice.include?("<%")
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          hand(node.slice.delete_prefix("::"))
          # `ERB.new` is read where it is called.
          any if node.slice.delete_prefix("::") == "ERB" && place.kind != :test
          walk(node.parent, place) if node.is_a?(Prism::ConstantPathNode) && node.parent && !constant?(node.parent)
          return
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          both(node.read_name.to_s)
          both(node.write_name.to_s)
        when Prism::CallNode then return called(node, place)
        when Prism::LambdaNode then place = place.with(callback: false)
        end
        node.compact_child_nodes.each { walk(_1, place) }
      end

      # A template that a text holds: a view runs what its words say.
      # @rbs node: Prism::Node
      # @rbs place: Place
      #: (Prism::Node, Place) -> void
      def template(node, place)
        Trees.nodes(node).each { words(_1.unescaped) if _1.is_a?(Prism::StringNode) } unless place.kind == :test
      end

      # @rbs node: Prism::DefNode
      # @rbs place: Place
      #: (Prism::DefNode, Place) -> void
      def define(node, place)
        name = node.name.to_s
        owner = place.owner
        @mailer = false if name == "devise_mailer"
        if owner && @modules.key?(owner) && node.receiver.nil? && place.method.nil?
          @defs << [place.path, owner, node] if place.checked
        elsif place.kind != :test
          # A def of the name elsewhere may stand ahead of the module's and
          # reach it with super.
          asked(name, owner)
        end
        place = place.with(method: node.receiver ? "self.#{name}" : name, rebound: place.rebound || !place.method.nil?)
        node.compact_child_nodes.each { walk(_1, place) }
      end

      # @rbs node: Prism::CallNode
      # @rbs place: Place
      #: (Prism::CallNode, Place) -> void
      def called(node, place)
        place = place.with(callback: false)
        receiver = node.receiver
        own = receiver.nil? || receiver.is_a?(Prism::SelfNode)
        mention(node.name.to_s, own, receiver, place)
        by_name(node, own, place)
        mixes(node, place)
        walk(receiver, place) if receiver && !(constant?(receiver) && !OPENS.include?(node.name))
        given = callback?(node, place) ? place.with(callback: true) : place
        node.arguments&.arguments&.each { walk(_1, given) unless mixed_in?(node, _1, place) }
        body = node.block or return
        # The block of instance_eval runs on another self, and so does one
        # that is made a method of another object.
        away = ClosedWorld::BODIES.include?(node.name) || (DEFINES.include?(node.name) && (!receiver.nil? || !place.method.nil?))
        place = place.with(rebound: true) if body.is_a?(Prism::BlockNode) && away
        # A block written elsewhere may call any name there.
        any if away && body.is_a?(Prism::BlockArgumentNode) && !body.expression.is_a?(Prism::SymbolNode) && place.kind != :test
        walk(body, place)
      end

      # Whether the call is a callback macro in the body of a class or module
      # that no view mixes in.
      # @rbs node: Prism::CallNode
      # @rbs place: Place
      #: (Prism::CallNode, Place) -> bool
      def callback?(node, place)
        owner = place.owner
        node.receiver.nil? && node.name.match?(CALLBACKS) && place.kind == :code && place.method.nil? && !place.rebound && !owner.nil? &&
          !@views.include?(owner) && !@modules.key?(owner)
      end

      # @rbs name: String
      # @rbs own: bool
      # @rbs receiver: Prism::Node?
      # @rbs place: Place
      #: (String, bool, Prism::Node?, Place) -> void
      def mention(name, own, receiver, place)
        return if place.kind == :test

        owner = place.owner
        if !own || place.rebound then both(name)
        elsif place.kind == :view && owner.nil? then @viewed << name
        elsif owner.nil? || place.method.nil? || place.method.to_s.start_with?("self.") then both(name)
        elsif @modules.key?(owner) then @within[[owner, place.method.to_s]] << name
        elsif @views.include?(owner) then @viewed << name
        else asked(name, owner)
        end
      end

      # A call that runs a method by a name it is given.
      # @rbs node: Prism::CallNode
      # @rbs own: bool
      # @rbs place: Place
      #: (Prism::CallNode, bool, Place) -> void
      def by_name(node, own, place)
        return if place.kind == :test

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        if ClosedWorld::STRING_EVALS.include?(node.name)
          return run(given.first, place) unless given.empty?
          # Code compiled before, as an instruction sequence's.
          return any if node.block.nil?
        end
        # A template written in the call calls what its words say.
        named = given.first
        return words(named.unescaped) if node.name == :new && named.is_a?(Prism::StringNode) && node.receiver&.slice&.delete_prefix("::") == "ERB"
        return if !NAMING.include?(node.name) || given.empty?

        return if named?(named)

        # A view runs its own computed names on itself.
        on = own && !place.rebound && (place.kind == :view || @views.include?(place.owner.to_s)) ? :view : :any
        on = :mailer if @mails.include?(node.location.start_offset)
        plain = (ClosedWorld::SENDS + ClosedWorld::TRIES).include?(node.name) && !named.is_a?(Prism::SymbolNode) && !named.is_a?(Prism::StringNode) &&
                given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        @computed << Computed.new(owner: own && !place.rebound && on == :any ? place.owner : nil, passes: plain ? given.size - 1 : nil, on:)
      end

      # A string that runs as Ruby: the code it spells, on a self the text
      # does not follow. With an interpolation, or where it is no Ruby by
      # itself, it may call any name.
      # @rbs node: Prism::Node?
      # @rbs place: Place
      #: (Prism::Node?, Place) -> void
      def run(node, place)
        text = node.unescaped if node.is_a?(Prism::StringNode)
        code = Trees.parse(text) if text
        return any unless text && code&.success?

        start(code.value, place.path, text, :run)
      end

      # Counts a call by any name on any object.
      #: () -> void
      def any
        @computed << Computed.new(owner: nil, passes: nil, on: :any)
      end

      # Whether the node spells a method's name, and not that of another
      # call by a name, whose own argument may be computed.
      #: (Prism::Node?) -> bool
      def named?(node)
        (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && !NAMING.include?(node.unescaped.to_sym)
      end

      # Classes a text mixes a module into by name, as a gem's class whose
      # objects then run its defs too.
      # @rbs node: Prism::CallNode
      # @rbs place: Place
      #: (Prism::CallNode, Place) -> void
      def mixes(node, place)
        receiver = node.receiver
        if %i[extend module_function].include?(node.name) && (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && @modules.key?(place.owner.to_s)
          @handed << place.owner.to_s
        end
        return unless %i[include prepend].include?(node.name) && receiver && constant?(receiver)

        target = receiver.slice.delete_prefix("::")
        node.arguments&.arguments&.each do |given|
          next unless constant?(given)

          @modules.each_key { |name| @added[name] << target if name == given.slice.delete_prefix("::") && @known.(target) }
        end
      end

      # Whether an argument names a module in a call that says who holds
      # it: an include in a class or module the facts know, an include in a
      # class the texts name, or a `helper` line.
      # @rbs call: Prism::CallNode
      # @rbs given: Prism::Node
      # @rbs place: Place
      #: (Prism::CallNode, Prism::Node, Place) -> bool
      def mixed_in?(call, given, place)
        return false unless constant?(given)

        name = given.slice.delete_prefix("::")
        receiver = call.receiver
        return true if receiver.nil? && call.name == :helper && place.method.nil?
        return true if place.kind == :test && call.name == :describe
        return false unless %i[include prepend].include?(call.name)
        return @added.fetch(name, Set.new).include?(receiver.slice.delete_prefix("::")) if receiver && constant?(receiver)

        mixed = @modules.values.find { ends?(_1.name, name) } or return false
        receiver.nil? && place.method.nil? && !place.rebound && mixed.mixers.include?(place.owner.to_s)
      end

      # A module's name as a value: whatever takes it may mix it in.
      #: (String) -> void
      def hand(written)
        @modules.each_key { |name| @handed << name if ends?(name, written) }
      end

      # Whether a constant as written may be the module of the full name.
      #: (String, String) -> bool
      def ends?(name, written) = name == written || name.end_with?("::#{written}")

      #: (Prism::Node?) -> bool
      def constant?(node)
        node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && (node.parent.nil? || constant?(node.parent)))
      end
    end
  end
end
