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
    #: (Facts, Hash[String, String], mixed: Array[[String?, String]]?, rebound: Set[String], definitions: Array[Redefined::Definition], ran: Set[String]) -> Array[String]
    def self.found(facts, texts, mixed:, rebound:, definitions:, ran:)
      held = facts.views.flat_map(&:helpers).to_set
      return [] if held.empty?
      return ["#{ANY}<#{ANY}"] unless mixed

      lasts = held.to_set { last(_1) }
      taken = mixed.filter_map { |host, name| "#{host || ANY}<#{name}" if lasts.include?(name) }
      taken += rebound.filter_map { |name| "#{ANY}<#{name}" if name == ANY || lasts.include?(name) }
      late = texts.reject { |path, _| ran.include?(path) }.values
      bodies = late.flat_map { Outline.of(_1) }
      taken += bodies.flat_map { |body| parts(body).filter_map { "::#{body.name}<#{_1}" if lasts.include?(_1) } }

      answered = facts.views.flat_map { |view| view.helper_methods.map(&:name) }.to_set
      spaces = facts.namespaces + (facts.outside || []).map(&:namespace)
      spaces.each { |space| answered.merge(space.defined_methods.map(&:name)) if held.include?(space.name) }
      named = definitions.reject { ran.include?(_1.path) }.flat_map { _1.names.to_a.map(&:to_s) }
      written = late.flat_map { |text| mixers(Trees.of(text).value, false) }
      taken += written.filter_map { |host, name| "#{host}<#{name}" if lasts.include?(name) }
      above = (bodies.flat_map { |body| parts(body) + [body.superclass].compact.map { last(_1.path) } } + written.map(&:last)).to_set
      named += brought(above - lasts, spaces)
      (taken + named.select { answered.include?(_1) }).uniq.sort
    end

    # Each module that a call below the node mixes into something, after what
    # takes it, both by their last names, but for the `include` and `extend`
    # that stand in a body themselves, which its outline holds. A `prepend`
    # puts the module ahead of what the signatures give the class.
    # @rbs node: Prism::Node
    # @rbs body: bool -- whether the node is a statement of a class or module
    #: (Prism::Node, bool) -> Array[[String, String]]
    def self.mixers(node, body)
      found = [] #: Array[[String, String]]
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        statements = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
        return statements.flat_map { mixers(_1, true) }
      end
      if node.is_a?(Prism::CallNode) && Outline::MIXERS.include?(node.name) && !(body && node.receiver.nil? && node.name != :prepend)
        receiver = node.receiver
        host = constant?(receiver) ? last(receiver&.slice.to_s) : ANY
        found = (node.arguments&.arguments || []).filter_map { |given| [host, last(given.slice)] if constant?(given) } #: Array[[String, String]]
      end
      found + node.compact_child_nodes.flat_map { mixers(_1, false) }
    end
    private_class_method :mixers

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # The modules that the body takes, by their last names.
    # @rbs body: Outline::Namespace
    #: (Outline::Namespace) -> Array[String]
    def self.parts(body) = (body.includes + body.extends).map { last(_1.path) }
    private_class_method :parts

    # The names of the methods that the classes and modules give, by their last
    # names, with what those inherit and include: a test that holds a helper may
    # take a method of a view's name from a concern of the app.
    # @rbs names: Set[String]
    # @rbs spaces: Array[Facts::Namespace]
    #: (Set[String], Array[Facts::Namespace]) -> Array[String]
    def self.brought(names, spaces)
      by_last = spaces.group_by { last(_1.name) }
      seen = Set.new #: Set[String]
      queue = names.to_a
      while (name = queue.shift)
        next unless seen.add?(name)

        by_last.fetch(name, []).each { |space| queue.concat((space.includes + space.prepends + [space.superclass].compact).map { last(_1) }) }
      end
      seen.flat_map { by_last.fetch(_1, []) }.flat_map { |space| space.defined_methods.map(&:name) }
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
