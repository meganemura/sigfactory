# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # What else than the views of the booted app may hold a helper module of
  # theirs: a test that includes it, and a method that code which the boot did
  # not run defines under a name that a view answers, since an object with such
  # a method answers a call in the helper in the place of the view's own.
  # Where nothing else does, the signatures may say that the classes behind the
  # interface of the helper are the views alone, and a tool that renames a
  # method follows its calls in the helpers.
  #
  # Boundary: pure. It reads what ClosedWorld found of the mixins and what
  # Redefined found of the definitions, and knows nothing of files or Steep.
  module ViewHolders
    KEY = "what may hold a helper beside the views" #: String
    ANY = "*" #: String
    # The test cases of Rails that hold no helper of the app.
    PLAIN_TESTS = %w[ActiveSupport::TestCase ActionDispatch::IntegrationTest ActionDispatch::SystemTestCase ActionController::TestCase ActiveJob::TestCase ActionMailer::TestCase ActionCable::TestCase ActionCable::Channel::TestCase ActionCable::Connection::TestCase].freeze #: Array[String]

    # The words of the answer: "Host<Helper" for a module that something takes,
    # with ANY for a host or a helper that no text shows, "::Host<Helper" with
    # the whole name of a class or module whose own body takes it, and a plain
    # name for a method that code may put ahead of a view's after the boot.
    # Empty where nothing does.
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String] -- every text of the app by its path
    # @rbs mixed: Array[[String?, String]]? -- what ClosedWorld.mixins_later gives
    # @rbs rebound: Set[String] -- the modules whose methods code binds to another object
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs ran: Set[String] -- the files that the boot ran
    # @rbs helped: String? -- where code may give the views another module after the boot, as `self.class.helper(Loud)` does (ViewWrites)
    #: (Facts, Hash[String, String], mixed: Array[[String?, String]]?, rebound: Set[String], definitions: Array[Redefined::Definition], ran: Set[String], ?helped: String?) -> Array[String]
    def self.found(facts, texts, mixed:, rebound:, definitions:, ran:, helped: nil)
      held = facts.views.flat_map(&:helpers).to_set
      return [] if held.empty?
      return ["#{ANY}<#{ANY}"] if mixed.nil? || helped

      lasts = held.to_set { last(_1) }
      taken = mixed.filter_map { |host, name| "#{host || ANY}<#{name}" if lasts.include?(name) }
      taken += rebound.filter_map { |name| "#{ANY}<#{name}" if name == ANY || lasts.include?(name) }
      late = texts.reject { |path, _| ran.include?(path) }.values
      bodies = late.flat_map { Outline.of(_1) }
      # What else a file of the boot holds than the statements of its classes may
      # run later, or ran on an object, which the facts do not list.
      settled = texts.slice(*ran.to_a).transform_values { statements(Trees.of(_1).value) }
      taken += bodies.flat_map { |body| parts(body).filter_map { "::#{body.name}<#{_1}" if lasts.include?(_1) } }

      spaces = facts.namespaces + (facts.outside || []).map(&:namespace)
      modules = kits(held, bodies, spaces)
      taken += texts.each_value.flat_map { |text| mentioned(Trees.of(text).value, modules.keys.to_set).flat_map { |name| modules.fetch(name).map { "#{ANY}<#{_1}" } } }
      own = facts.namespaces.flat_map { |space| space.defined_methods.map(&:name) }.to_set
      answered = facts.views.flat_map { |view| view.helper_methods.map(&:name) }.to_set & own
      # A name that libraries alone give is none that a rename may change, and
      # a test may have its own of it, as it has of `cookies`.
      facts.namespaces.each { |space| answered.merge(space.defined_methods.map(&:name)) if held.include?(space.name) }
      written = late.flat_map { |text| mixers(Trees.of(text).value, false) } + settled.flat_map { |path, kept| mixers(Trees.of(texts.fetch(path)).value, false, kept) }
      taken += written.flat_map { |host, name| modules.fetch(last(name), []).map { "#{host}<#{_1}" } }
      holding = holders(bodies, written, lasts | takers(held, spaces))
      apart = tests(bodies, holding)
      offsets = settled.transform_values { |kept| kept.map { _1.location.start_offset }.to_set }
      booted = facts.namespaces.to_set(&:name) - takers(held, spaces, whole: true)
      named = definitions.reject { |each| settled_definition?(each, offsets[each.path], booted) || (!(owners = each.owners || []).empty? && owners.all? { apart.include?(_1.delete_prefix("::")) }) }.flat_map { _1.names.to_a.map(&:to_s) }
      above = holding.flat_map { |body| (body.includes + body.extends + [body.superclass].compact).map(&:path) } + written.map(&:last) + mixed.filter_map { |host, name| name unless host }
      named += brought(above.reject { lasts.include?(last(_1)) }, spaces)
      (taken + named.select { answered.include?(_1) }).uniq.sort
    end

    # The classes and modules whose objects may have a helper: what takes one
    # in its body or by a call, a test of Action View, which Rails gives the
    # helper of its name, and what inherits from one of these or takes one. An
    # object of another class answers no call in a helper, whatever it has.
    # A call whose host no text shows may give it to any of them.
    # @rbs bodies: Array[Outline::Namespace]
    # @rbs written: Array[[String, String]] -- what calls mix in, after the host
    # @rbs helpers: Set[String] -- the last names of the helpers and of what holds one in the booted app
    #: (Array[Outline::Namespace], Array[[String, String]], Set[String]) -> Array[Outline::Namespace]
    def self.holders(bodies, written, helpers)
      held = helpers | ["TestCase"]
      loop do
        given = written.filter_map { |host, name| host if held.include?(last(name)) }
        return bodies if given.include?(ANY)

        more = held | given
        bodies.each { |body| more << key(body.name) if (parts(body) + [body.superclass].compact.map { key(_1.path) }).any? { held.include?(_1) } }
        return bodies.select { held.include?(key(_1.name)) } if more == held

        held = more
      end
    end
    private_class_method :holders

    # The last names of the classes and modules of the booted app that hold a
    # helper, by themselves or from above.
    # @rbs helpers: Set[String]
    # @rbs spaces: Array[Facts::Namespace]
    # @rbs whole: bool -- their whole names
    #: (Set[String], Array[Facts::Namespace], ?whole: bool) -> Set[String]
    def self.takers(helpers, spaces, whole: false)
      held = helpers.dup
      loop do
        more = held | spaces.select { |space| (space.includes + space.prepends + space.extends + [space.superclass].compact).any? { held.include?(_1) } }.map(&:name)
        return whole ? held : held.to_set { last(_1) } if more == held

        held = more
      end
    end
    private_class_method :takers

    # The tests that hold no helper and that nothing which may hold one
    # inherits from. What such a test defines is on its own objects alone.
    # @rbs bodies: Array[Outline::Namespace]
    # @rbs holding: Array[Outline::Namespace]
    #: (Array[Outline::Namespace], Array[Outline::Namespace]) -> Set[String]
    def self.tests(bodies, holding)
      parents = bodies.filter_map(&:superclass).to_set { last(_1.path) }
      held = holding.to_set { last(_1.name) }
      bodies.select { |body| (above = body.superclass) && PLAIN_TESTS.include?(key(above.path)) && !(parents | held).include?(last(body.name)) }.to_set(&:name)
    end
    private_class_method :tests

    # The last name of a class, and the whole one for the test cases of Rails
    # that hold no helper, which a text may open to take one.
    # @rbs path: String
    #: (String) -> String
    def self.key(path) = PLAIN_TESTS.find { _1 == path.delete_prefix("::") } || last(path)
    private_class_method :key

    # Each module, as written, that a call below the node mixes into something,
    # after the last name of what takes it, but for the `include` and `extend`
    # that stand in a body themselves, which its outline holds. A `prepend`
    # puts the module ahead of what the signatures give the class.
    # @rbs node: Prism::Node
    # @rbs body: bool -- whether the node is a statement of a class or module
    # @rbs settled: Set[Prism::Node] -- the statements whose effect the facts hold
    #: (Prism::Node, bool, ?Set[Prism::Node]) -> Array[[String, String]]
    def self.mixers(node, body, settled = Set.new)
      found = [] #: Array[[String, String]]
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        statements = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
        return statements.flat_map { mixers(_1, true, settled) }
      end
      if node.is_a?(Prism::CallNode) && Outline::MIXERS.include?(node.name) && !settled.include?(node) && !(body && node.receiver.nil? && node.name != :prepend)
        receiver = node.receiver
        host = constant?(receiver) ? last(receiver&.slice.to_s) : ANY
        found = (node.arguments&.arguments || []).filter_map { |given| [host, given.slice] if constant?(given) } #: Array[[String, String]]
      end
      found + node.compact_child_nodes.flat_map { mixers(_1, false, settled) }
    end
    private_class_method :mixers

    # The statements of the classes and modules of a file, which the boot ran
    # once as they stand there, with a def that one of them hands to a macro,
    # as `private def` does. A statement at the top of the file, in a block, or
    # in a def is none.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[Prism::Node]
    def self.statements(tree)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      queue = tree.is_a?(Prism::ProgramNode) ? tree.statements.body.dup : [] #: Array[Prism::Node]
      while (space = queue.shift)
        next unless space.is_a?(Prism::ClassNode) || space.is_a?(Prism::ModuleNode)

        inner = space.body.is_a?(Prism::StatementsNode) ? space.body.body : [space.body].compact
        inner.each do |node|
          queue << node
          found.merge(with_handed(node))
        end
      end
      found
    end
    private_class_method :statements

    # A call on self, as `private helper_method def label`, with the calls and
    # the def that it is handed first.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.with_handed(node)
      return [node] if node.is_a?(Prism::DefNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      return [] unless node.is_a?(Prism::CallNode) && node.receiver.nil?

      first = node.arguments&.arguments&.first
      [node, *(first ? with_handed(first) : [])]
    end
    private_class_method :with_handed

    # Whether the facts hold what the definition did, or it is one of a class
    # or module of the booted app that no helper reaches.
    # @rbs each: Redefined::Definition
    # @rbs offsets: Set[Integer]? -- the statements of its file, for one that the boot ran
    # @rbs booted: Set[String] -- the classes and modules of the app that hold no helper
    #: (Redefined::Definition, Set[Integer]?, Set[String]) -> bool
    def self.settled_definition?(each, offsets, booted)
      return false unless offsets

      offsets.include?(each.offset) || (!(owners = each.owners || []).empty? && owners.all? { booted.include?(_1.delete_prefix("::")) })
    end
    private_class_method :settled_definition?

    # The last name of each helper, and of each module that holds one, with the
    # last names of the helpers it gives to what takes it.
    # @rbs helpers: Set[String]
    # @rbs bodies: Array[Outline::Namespace]
    # @rbs spaces: Array[Facts::Namespace]
    #: (Set[String], Array[Outline::Namespace], Array[Facts::Namespace]) -> Hash[String, Set[String]]
    def self.kits(helpers, bodies, spaces)
      found = helpers.to_h { [last(_1), Set[last(_1)]] } #: Hash[String, Set[String]]
      takes = spaces.select { _1.kind == "module" }.map { |space| [last(space.name), (space.includes + space.prepends).map { last(_1) }] } + bodies.map { [last(_1.name), parts(_1)] } #: Array[[String, Array[String]]]
      loop do
        before = found.sum { _2.size }
        takes.each { |name, above| above.each { |one| (given = found[one]) && (found[name] = found.fetch(name, Set.new) | given) } }
        return found if found.sum { _2.size } == before
      end
    end
    private_class_method :kits

    # The calls that only ask a module, or that say what a test is about.
    ASKS = %i[name to_s inspect instance_methods public_instance_methods method_defined? instance_method? public_method_defined? == === equal? respond_to?].freeze #: Array[Symbol]
    TAKES = %i[include extend prepend helper tests].freeze #: Array[Symbol]

    # The modules of the names that the code has in hand, as a value that it
    # may give another name, copy the methods of, or mix into an object. What
    # a body takes, what opens the module, and a call of a method of its own
    # are no such places. A string that spells the whole name is one.
    # @rbs node: Prism::Node
    # @rbs names: Set[String]
    #: (Prism::Node, Set[String]) -> Array[String]
    def self.mentioned(node, names)
      return [] if names.empty?

      found = [] #: Array[String]
      queue = [node] #: Array[Prism::Node]
      while (each = queue.shift)
        case each
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          found << last(each.slice) if names.include?(last(each.slice))
          queue << each.parent if each.is_a?(Prism::ConstantPathNode) && each.parent && !constant?(each.parent)
          next
        when Prism::StringNode, Prism::SymbolNode
          text = each.unescaped.scrub
          found << last(text) if text.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/) && names.include?(last(text))
          next
        when Prism::ClassNode, Prism::ModuleNode
          queue.concat([each.is_a?(Prism::ClassNode) ? each.superclass : nil, each.body].compact)
          next
        when Prism::CallNode
          left = each.receiver
          # A mixer with a constant is one of mixers', and a body's one of the outline's.
          apart = TAKES.include?(each.name) ? (each.arguments&.arguments || []).select { constant?(_1) } : [] #: Array[Prism::Node]
          apart << left if left && constant?(left) && !copies?(each)
          queue.concat(each.compact_child_nodes.reject { |child| apart.include?(child) || child.is_a?(Prism::ArgumentsNode) } + (each.arguments&.arguments || []) - apart)
          next
        end
        queue.concat(each.compact_child_nodes)
      end
      found
    end
    private_class_method :mentioned

    # Whether a call on a module may give its methods, or the module, away: any
    # of Ruby's own on Module that is not on the list of those that only ask.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.copies?(call) = !ASKS.include?(call.name) && (Module.method_defined?(call.name) || Module.private_method_defined?(call.name))
    private_class_method :copies?

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # The modules that the body takes, by their last names.
    # @rbs body: Outline::Namespace
    #: (Outline::Namespace) -> Array[String]
    def self.parts(body) = (body.includes + body.extends).map { last(_1.path) }
    private_class_method :parts

    # The names of the methods that the classes and modules give, with what
    # those inherit and include: a test that holds a helper may take a method
    # of a view's name from a concern of the app. A name that a text writes
    # may be any whose end it is, and the booted app gives the others in full.
    # @rbs written: Array[String]
    # @rbs spaces: Array[Facts::Namespace]
    #: (Array[String], Array[Facts::Namespace]) -> Array[String]
    def self.brought(written, spaces)
      ends = written.to_set { _1.delete_prefix("::") }
      by_name = spaces.group_by(&:name)
      seen = Set.new #: Set[String]
      queue = by_name.keys.select { |name| parts = name.split("::"); parts.each_index.any? { ends.include?(parts.drop(_1).join("::")) } }
      while (name = queue.shift)
        next unless seen.add?(name)

        by_name.fetch(name, []).each { |space| queue.concat(space.includes + space.prepends + [space.superclass].compact) }
      end
      seen.flat_map { by_name.fetch(_1, []) }.flat_map { |space| space.defined_methods.map(&:name) }
    end
    private_class_method :brought

    # Whether the views are all that may answer in the helper module's place,
    # or the signatures show what else holds it: each object of a test that
    # holds it answers every method of the interface with the body the views
    # have, or not at all.
    # @rbs words: Array[String]
    # @rbs helper: String
    # @rbs methods: Array[String] -- the methods of the interface
    # @rbs tests: Array[String] -- the last names of the tests of Action View
    # @rbs shown: ^(String) -> bool -- whether the signatures say that the class or module holds the helper
    #: (Array[String], String, methods: Array[String], tests: Array[String], shown: ^(String) -> bool) -> bool
    def self.views_alone?(words, helper, methods:, tests:, shown:)
      hosts = words.filter_map { |word| word.split("<", 2).then { |host, name| host if name && [ANY, last(helper)].include?(name) } }
      hosts.all? { |host| host.start_with?("::") ? shown.(host.delete_prefix("::")) : tests.include?(host) } && !words.intersect?(methods)
    end

    # @rbs name: String
    #: (String) -> String
    def self.last(name) = name.split("::").last.to_s
    private_class_method :last
  end
end
