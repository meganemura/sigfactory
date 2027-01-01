# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "literal"
require_relative "outline"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # The methods that a class below may answer with a body no namespace lists:
  # `Sub.class_eval { def title = 1 }`, `def Sub.title`, a def in the block of
  # `Class.new(Base)`, a def in a def. A call that the checker reads as
  # Base#title gets that body on such an object, so Base#title has no result
  # that holds for every call. Pure: texts and outlines in, the place of the
  # other body out. It knows Prism and nothing of Steep, Rails, or files; the
  # caller says which classes stand in one ancestry.
  #
  # A method that a namespace lists is not asked about here. The family of a
  # method (Signatures::Writer#own_methods) compares its body with the others.
  #
  # A file that the check leaves out, and that the boot does not load, may
  # still run later and make a class below one of the app's. No namespace
  # lists that class, so it is one of the unread here.
  class Overrides
    # RSpec's calls that define a method of the name they take.
    SPEC_DEFINERS = %i[let let! subject].freeze #: Array[Symbol]
    # A text without one of these words makes no such class and takes no method.
    HANDS = /\b(?:Struct|Data|include|extend|prepend|unbind|(?:public_)?instance_method|define_(?:singleton_)?method)\b/ #: Regexp

    # A text without one of these words mixes nothing in.
    MIXES = /\b(?:include|extend|prepend|import_methods|module_function|append_features|prepend_features|extend_object)\b/ #: Regexp

    # The calls that copy the methods of a module to another object.
    COPIERS = %w[import_methods module_function].freeze #: Array[String]
    COPIES = /\b(?:#{COPIERS.join("|")})\b/ #: Regexp

    # The calls that put a module ahead of the class itself.
    FIRST = %i[prepend prepend_features].to_set.freeze #: Set[Symbol]

    # A text without one of these words opens no class in a block.
    OPENS = /\bclass\b[^\n]*\n/ #: Regexp

    # The label of a prepend that names its module. Where a text defines the
    # module, its methods are definitions too.
    PREPENDED = /\Aprepend of (?:::)?[A-Z]/ #: Regexp

    # What a superclass is written as where it makes a new class of its own.
    MAKES = [["Struct", :new], ["Data", :define]].freeze #: Array[[String, Symbol]]

    # The same as an outline keeps it, which it does only where the call does
    # not spell every member.
    UNSPELLED = /\A(?:::)?(?:Struct\.new|Data\.define)\b/ #: Regexp

    # The superclasses that hand every call on to an object of any class:
    # Ruby's Delegator takes the methods of Object away.
    DELEGATORS = /\A(?:::)?(?:Simple)?Delegator\z/ #: Regexp

    # A name that a text writes for a class or a module.
    CONSTANT = /\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/ #: Regexp

    # The files that Ruby runs with its own main as self. A library may run a
    # config file, or a file of its own name as a Thorfile, on another object.
    RUN = %r{\A(?!(?:.*/)?config/).*\.(?:rb|rake)\z|(?:\A|/)(?:(?:bin|exe|scripts?)/(?:[^./]+/)*[^./]+|Rakefile)\z} #: Regexp

    # A class made in place with nothing above it.
    FRESH = /\A(?:::)?Class\.new(?:\(\))?\z/ #: Regexp

    # The classes whose methods a module answers.
    HOLDERS = %w[Module Object Kernel BasicObject].freeze #: Array[String]

    # What answers a mixer or `new` on main or on Class, or a word of RSpec's
    # configuration.
    MADE_BY = [*HOLDERS, "Class"].freeze #: Array[String]

    # What Ruby calls on a module to mix it in. A module with one of its own
    # may go anywhere from there.
    HOOKS = %w[append_features included extend_object extended].freeze #: Array[String]

    # A class or module that an unread text states: the last names of what it
    # stands below and of what it mixes in, and its methods with the side of
    # each.
    Space = Data.define(
      :name, #: String
      :path, #: String
      :parents, #: Array[String]
      :mixins, #: Array[String]
      :defined #: Set[[String, bool]]
    )

    # A class that a call makes and gives methods by name, as
    # `Tag = Struct.new(:title) { include Lab }` gives title. owner is the
    # constant it is written to, nil for one that no constant names, which may
    # stand below any module. names is nil where the call does not spell them.
    Made = Data.define(
      :owner, #: String?
      :names, #: Set[String]?
      :place, #: String
      # Whether the constant names a class below the one made. What that class
      # mixes in answers ahead of these names, and its calls still reach them.
      :above, #: bool
      # Whether no constant names the class and no block of the call mixes a
      # module in: its objects are of Struct or Data, and of no other class.
      :alone #: bool
    )

    # A module that a text mixes into a class or module where the outline does
    # not hold it: a prepend, and an include or extend that is no statement of
    # the body itself (`include M if big`, `x = include(M)`). host is the full
    # name where the call stands in the body, else the last name it is written
    # with, and mixed the last name of the module. how is the call. direct says
    # whether it is a prepend that is a statement of a class body itself, so
    # that no object of the class runs without it.
    Mixin = Data.define(
      :host, #: String
      :mixed, #: String
      :how, #: Symbol
      :direct #: bool
    )

    # A text that may run a string as code.
    CODED = /\b(?:#{Redefined::EVALS.join("|")})\b/ #: Regexp

    # The calls that take a method as an object which `bind` can run on an
    # object without the module.
    TAKES = %i[instance_method public_instance_method].to_set.freeze #: Set[Symbol]

    # The calls that give an object a method from one that is an object: Ruby
    # binds a method of a module to an object of any class.
    DEFINES = %i[define_method define_singleton_method].freeze #: Array[Symbol]

    # The names of those calls where a text spells one apart from a call.
    HANDED = %w[instance_method public_instance_method unbind].to_set.freeze #: Set[String]

    # The calls that run their block on an object of another class.
    MOVES = %i[class_eval class_exec module_eval module_exec instance_eval instance_exec define_method define_singleton_method new tap then].to_set.freeze #: Set[Symbol]

    # The classes and modules of the texts whose ancestry no text settles, by
    # name: each may stand below any class. In `class Sub < pick`, a call gives
    # the superclass, and in `Parent = Base` or `Sub = Class.new(Base)` a
    # constant does that is written with a value.
    attr_reader :loose #: Set[String]

    # The ones among them whose superclass no text settles.
    attr_reader :rootless #: Set[String]

    # The ones that mix in what no text names, which may give any method.
    attr_reader :carrying #: Set[String]

    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @unspelled: Hash[String, String]
    # @rbs @structs: Hash[String, String]
    # @rbs @unowned: Array[Redefined::Definition]
    # @rbs @named: Hash[String, Array[Redefined::Definition]]
    # @rbs @open: Array[Redefined::Definition]
    # @rbs @first_open: Array[Redefined::Definition]
    # @rbs @made: Array[Made]
    # @rbs @unnamed: String?

    # @rbs @spec_words: Set[String]
    # @rbs @matchers: Set[Prism::Node]
    # @rbs @taken: Hash[String, String]
    # @rbs @taken_any: String?
    # @rbs @spread: Hash[String?, String]
    # @rbs @fresh: Hash[String, String]
    # @rbs @class_known: bool
    # @rbs @hooked: Set[String]?
    # @rbs @replaced: Array[Redefined::Definition]
    # @rbs @main: bool
    # @rbs @hidden: Set[String]?
    # @rbs @rspec_known: bool
    # @rbs @spread_first: Set[String?]

    # The classes and modules of the unread texts.
    attr_reader :unread #: Array[Space]

    # What the texts mix in where no outline holds it, but for what goes into a
    # class or module whose ancestry the booted app gave.
    attr_reader :mixins #: Array[Mixin]

    # The modules that a text mixes into what no constant names, as
    # `low.include(Loud)` and `Class.new(Box) { include Loud }` do, by the last
    # name, each with the place. That class or object may be any. The key is
    # nil for a module that no constant names either.
    attr_reader :spread #: Hash[String?, String]

    # The one module that a text mixes into a class it has just made with
    # nothing above it, as `Class.new.include(Loud)` does, by the last name,
    # each with the place. No other class stands above that one but Object. What
    # the top of a text mixes in, as `include Loud` in a script does, is one too:
    # it goes into Object, behind the methods of every other class. An example
    # group that `RSpec.configure` gives a module to has none above it either.
    attr_reader :fresh #: Hash[String, String]

    # The ones among them that a text prepends. Such a module stands ahead of a
    # class that holds it already, where an include or an extend adds nothing.
    attr_reader :spread_first #: Set[String?]

    # The variables that an unread text writes, each with the place: by the
    # class and the name where the write is on self in a class statement, and
    # by the name alone where it may be on any object.
    attr_reader :written_on #: Hash[[String, String], String]
    attr_reader :written_anywhere #: Hash[String, String]

    # outlines are the namespaces of the texts, and settled the names of those
    # whose superclass the booted app gave. unread are the texts among them
    # that the outlines do not hold.
    # @rbs texts: Hash[String, String]
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs settled: Set[String]
    # @rbs unread: Hash[String, String]
    # @rbs hooks: Array[String]
    # @rbs pages: Hash[String, String] -- the Ruby of the templates, which may run a string as code too
    #: (Hash[String, String], Array[Outline::Namespace], Set[String], ?unread: Hash[String, String], ?hooks: Array[String], ?pages: Hash[String, String]) -> void
    def initialize(texts, outlines, settled, unread: {}, hooks: [], pages: {})
      @definitions = Redefined.definitions(texts)
      # A module made inside a method has no owner to index. Its named
      # definitions still count where a class mixes in an unknown value.
      @unowned = @definitions.select { _1.owners.nil? && !_1.settled && _1.names }
      @open, named = @definitions.reject { _1.owners.nil? }.partition { _1.names.nil? || _1.names.any?(Regexp) }
      @first_open = first_ones(@open)
      @named = {}
      named.each { |each| (each.names || []).each { |name| (@named[name.to_s] ||= []) << each } }
      written, any, stored = Overrides.given_constants(texts)
      stated = unread.flat_map { |path, text| Outline.of(text, hooks: hooks).map { |outline| [path, outline] } } #: Array[[String, Outline::Namespace]]
      outlines += stated.map(&:last)
      held = outlines.to_set { last(_1.name) }
      numbered = held | stored #: Set[String]
      copied = imported(texts)
      @rootless = outlines.reject { settled.include?(_1.name) }.select { rootless?(_1, written, held, numbered, any) }.to_set(&:name)
      @carrying = outlines.reject { settled.include?(_1.name) }.select { mixes_value?(_1, written) }.to_set(&:name)
      @loose = @rootless | @carrying
      @loose.merge(outlines.map(&:name).select { copied.nil? || copied.include?(last(_1)) })
      texts.each_value { |text| @carrying.merge(unnamed_mixins(Trees.of(text).value, []) - settled.to_a) if text.match?(MIXES) }
      @loose.merge(@carrying)
      known = settled.to_set { last(_1) }
      told = outlines.group_by(&:name).transform_values { |parts| { include: parts.flat_map(&:includes), extend: parts.flat_map(&:extends) }.transform_values { |each| each.to_set { |one| last(one.path) } } }
      trees = texts.select { |_, text| text.match?(MIXES) || text.match?(OPENS) }.transform_values { Trees.of(_1).value }
      @mixins = trees.each_value.flat_map { mixins_in(_1, [], false) }.uniq.reject do |each|
        settled.include?(each.host) || (!each.host.include?("::") && !held.include?(each.host) && known.include?(each.host)) || told.dig(each.host, each.how)&.include?(each.mixed)
      end
      @spread = {}
      @fresh = {}
      @class_known = !held.include?("Class") && !written.include?("Class")
      @replaced = @definitions.select { |each| each.owners.nil? ? each.names : each.owners.intersect?(MADE_BY) || each.owners.any?(/\A(?:::)?RSpec\b/) }
      hooks = @definitions.select { |each| each.names.nil? ? !each.owners.nil? : HOOKS.any? { |name| each.names.any? { _1 === name } } }
      # One that no module's own body holds is in reach of each of them.
      @hooked = hooks.any? { |each| each.owners.nil? || (!each.singleton && (each.names || each.owners.intersect?(HOLDERS))) } ? nil : hooks.select(&:singleton).flat_map { |each| each.owners.to_a.map { |owner| last(owner) } }.to_set
      @spread_first = Set.new
      @hidden = coded(pages.merge(texts), written | stored)&.merge(@mixins.map(&:mixed))
      @main = texts.each_value.none? { Redefined.runs_text?(_1) }
      @matchers = Set.new.compare_by_identity
      trees.each { |path, tree| @matchers.merge(ClosedWorld.matchers(path, tree)) }
      @rspec_known = !held.include?("RSpec") && !written.include?("RSpec")
      trees.each { |path, tree| spread_in(path, tree, nil, false, []) }
      # A constant that is written with a value names a class made there, or
      # another name of any.
      trees.each { |path, tree| mixins_in(tree, [], false).each { |each| @spread[each.mixed] ||= path if written.include?(last(each.host)) } }
      # The constant may hold any module.
      aliased = @mixins.select { written.include?(_1.mixed) }.to_set { last(_1.host) } #: Set[String]
      trees.each_value { aliased.merge(given_unnamed(_1)) }
      @carrying.merge(outlines.map(&:name).select { aliased.include?(last(_1)) && !settled.include?(_1) })
      @loose.merge(@carrying)
      # A class that a block opens stands in no outline.
      names = outlines.to_set(&:name) | settled
      hidden = trees.flat_map { |path, tree| opened_in(path, tree, []) }.reject { names.include?(_1.name) }
      @unread = stated.map { |path, outline| space(path, outline) } + hidden
      # A module that the text does not name may be any.
      @loose.merge(@unread.select { |each| each.mixins.any? { written.include?(_1) } }.map(&:name))
      @written_on = {}
      @written_anywhere = {}
      unread.each { |path, text| variables(path, Trees.of(text).value, [], true) }
      mix(texts)
      # The classes whose superclass may answer any name, each with it: a
      # struct with members that the call does not spell, and a delegator.
      @unspelled = outlines.filter_map { |each| (parent = each.superclass) && each.kind == "class" && (DELEGATORS.match?(parent.path) || (!settled.include?(each.name) && UNSPELLED.match?(parent.path))) ? [each.name, parent.path] : nil }.to_h
      @structs = trees.each_value.flat_map { structs_in(_1, []) }.to_h
      @made = []

      # RSpec's words that a text defines itself, as a macro that makes a class.
      # A group is a class, and what a module answers itself (`Alerts.context`)
      # no other object does.
      kinds = outlines.group_by(&:name).transform_values { |parts| parts.map(&:kind).uniq }
      macros = outlines.select { |outline| outline.kind == "module" || outline.name == "Object" }
      words = @named.select { |_, found| found.any? { |each| each.singleton != true || (owners = each.owners || []).empty? || owners.any? { kinds[_1.delete_prefix("::")] != ["module"] } } }.keys
      @spec_words = (macros.flat_map { |outline| outline.defined_methods.reject { _1.singleton && outline.kind == "module" }.map(&:name) } + words).to_set
      @taken = {}
      @taken_any = nil
      @unnamed = nil
      texts.each do |path, text|
        next unless text.match?(HANDS)

        root = Trees.of(text).value
        made(path, root, [], hands_on?(root))
        take(path, root)
      end
    end

    # The last names of the modules that the texts give to a class or module
    # where no outline says so, nil for any module: by a prepend, and by a
    # string that runs as code. The calls that the checker reads show neither.
    # Any constant that such a string names counts, since it may hand one on in
    # a form of its own (`[Stamped].each { include _1 }`).
    attr_reader :hidden #: Set[String]?

    # The place where a text takes a method of the name as an object, or takes
    # one whose name it does not spell. The method can then run on an object
    # that does not hold the module, where another body answers its calls.
    # @rbs name: String
    #: (String) -> String?
    def taken(name) = @taken[name] || @taken_any

    # The place of a body that no namespace lists and that may answer the name
    # on an object that runs the methods of the owners, each with whether its
    # class methods are meant. listed says whether a namespace lists the name
    # of an owner on a side, and ran whether the boot ran a definition, so that
    # the namespaces list what it made. of_class says that the object is of a
    # class that is neither Struct nor Data nor one above them, or is a class
    # or a module itself.
    # @rbs name: String
    # @rbs owners: Set[[String, bool]]
    # @rbs listed: ^(String, bool) -> bool
    # @rbs ran: ^(Redefined::Definition) -> bool
    # @rbs of_class: bool
    #: (String, Set[[String, bool]], ^(String, bool) -> bool, ^(Redefined::Definition) -> bool, ?of_class: bool) -> String?
    def unlisted(name, owners, listed, ran, of_class: false)
      found = [*@named[name], *@open].find do |each|
        next unless ClosedWorld.hits?(each, name)
        next if each.names.nil? && (ran.(each) || (each.label.match?(PREPENDED) && !anywhere(name, unnamed: false)))

        sides = each.singleton.nil? ? [false, true] : [each.singleton] #: Array[bool]
        (each.owners || []).product(sides).any? { |owner, side| owners.include?([owner.delete_prefix("::"), side]) && !listed.(owner.delete_prefix("::"), side) }
      end
      return "#{found.label} at #{found.path}:#{found.line}" if found

      of = @unspelled.find { |owner, _| owners.include?([owner, false]) }
      return "a member of #{of.last}, the superclass of #{of.first}," if of

      made = @made.find { |each| (each.names.nil? || each.names.include?(name)) && !(each.alone && of_class) && (each.owner.nil? || (owners.include?([each.owner, false]) && !listed.(each.owner, false))) }
      made && "a member of the class made at #{made.place}"
    end

    # The place of any body of the texts that has the name, or of a definition
    # whose name no text says: what may stand above a loose class. unnamed says
    # whether a struct counts whose members the text does not spell and that no
    # constant names, as `Struct.new(*names)` in a method that makes one. So
    # does a call the text does not show (`Struct.send(:new, name)`).
    # read holds the owners of the app's own whose method the checker read, each
    # with its side: a signature of the app's says what that method gives, so
    # its own def is no other body.
    # @rbs name: String
    # @rbs unnamed: bool
    # @rbs read: Set[[String, bool]]
    #: (String, ?unnamed: bool, ?read: Set[[String, bool]]) -> String?
    def anywhere(name, unnamed: true, read: Set.new)
      found = @definitions.find { ClosedWorld.gives?(_1, name) && !of?(_1, read) } || @definitions.find { _1.names.nil? && !_1.owners.nil? && !_1.label.match?(PREPENDED) }
      return "#{found.label} at #{found.path}:#{found.line}" if found

      place = made_with(name) || (@unnamed if unnamed)
      place && "a member of the class made at #{place}"
    end

    # Whether a definition is on one of the owners and on nothing else.
    # @rbs definition: Redefined::Definition
    # @rbs owners: Set[[String, bool]]
    #: (Redefined::Definition, Set[[String, bool]]) -> bool
    def of?(definition, owners)
      side = definition.singleton
      on = definition.owners
      !side.nil? && !on.nil? && !on.empty? && on.all? { owners.include?([_1.delete_prefix("::"), side]) }
    end

    # The place of a struct or another class that a call makes with a member of
    # the name.
    # @rbs name: String
    #: (String) -> String?
    def made_with(name) = @made.find { _1.names.nil? || _1.names.include?(name) }&.place

    # The place of a definition of the name that may answer ahead of a listed
    # method, or nil. listed says whether a namespace lists the method of an
    # owner, and below whether an owner may stand in one ancestry with it. own
    # is the module of the method where the text settles which one a prepend of
    # its name takes: what such a prepend puts ahead is the method itself.
    # values says that a class or module below mixes in what no text names.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs listed: ^(String) -> bool
    # @rbs below: ^(String) -> bool
    # @rbs own: String?
    # @rbs values: bool
    # Keep a separate index for each meaning of listed in one survey.
    # @rbs unlisted: Hash[[String, bool], Array[Redefined::Definition]]?
    #: (String, bool, ^(String) -> bool, ^(String) -> bool, ?own: String?, ?values: bool, ?unlisted: Hash[[String, bool], Array[Redefined::Definition]]?) -> String?
    def place(name, singleton, listed, below, own: nil, values: false, unlisted: nil)
      mine = own && /\Aprepend of (?:::)?(?:\w+::)*#{Regexp.escape(last(own))}\z/
      named = @named[name]
      # A definition on a value can count even when every owner lists
      # the method. Otherwise those definitions can never pass below.
      if unlisted && !values && named && named.size > 1
        named = unlisted[[name, singleton]] ||= named.reject { |each| (each.owners || []).all? { listed.(_1) } }
      end
      candidates = [*named, *@first_open]
      candidates.concat(@unowned) if values
      found = candidates.find do |each|
        # A module that a call makes (`Module.new { def title = 1 }`) has no
        # name, so a value may be it, and gives its methods to either side.
        made = values && !each.settled && each.label != "prepend"
        next unless made || each.singleton.nil? || each.singleton == singleton
        next unless ClosedWorld.hits?(each, name)
        next if mine && each.names && each.label.match?(mine)

        made || (each.owners || []).any? { |owner| !listed.(owner) && below.(owner) }
      end
      return "#{found.label} at #{found.path}:#{found.line}" if found

      made = @made.find { |each| !each.above && (each.names.nil? || each.names.include?(name)) && (each.owner.nil? || below.(each.owner)) } unless singleton
      return "the member #{name} of the class made at #{made.place}" if made

      space = @unread.find { |each| each.defined.include?([name, singleton]) && below.(each.name) }
      space && "#{space.name}#{singleton ? "." : "#"}#{name} in #{space.path}"
    end

    # The struct whose member the class inherits under the name, where the
    # superclass spells it, as `class Tag < Struct.new(:title)` does.
    # @rbs owner: String
    # @rbs name: String
    #: (String, String) -> String?
    def member_of(owner, name)
      parent = @structs[owner]
      parent && parent.match?(/:"?#{Regexp.escape(name)}(?!\w)/) ? parent : nil
    end

    private

    # The definitions that `place` can give, of those whose name no text says:
    # it takes the first that has the side and the owner it looks for, or the
    # first on a value. Where any call of the app may define a method, each
    # call is one of them, and `place` is asked for each method.
    #: (Array[Redefined::Definition]) -> Array[Redefined::Definition]
    def first_ones(definitions)
      seen = Set.new #: Set[[String, bool?]]
      valued = false
      definitions.select do |each|
        next true if each.names

        on_value = !each.settled && each.label != "prepend"
        first = on_value && !valued
        valued ||= on_value
        (each.owners || []).each { |owner| first = true if seen.add?([owner, each.singleton]) }
        first
      end
    end

    # Records the classes that a text makes with a call that gives methods by
    # name. handed says whether the text mixes a module into what is no
    # constant, which may be such a class.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs handed: bool
    #: (String, Prism::Node, Array[String], bool) -> void
    def made(path, node, nesting, handed)
      owned = nil #: String?
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : [*nesting, name]
        parent = node.superclass if node.is_a?(Prism::ClassNode)
        if parent.is_a?(Prism::CallNode)
          note(path, parent, nesting.join("::"), handed, above: !(parent.block && mixes?(parent)))
          (parent.compact_child_nodes + [node.body].compact).each { made(path, _1, nesting, handed) }
          return
        end
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode
        owned = [*nesting, node.name].join("::")
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
        written = node.target.slice
        owned = written.start_with?("::") ? written.delete_prefix("::") : [*nesting, written].join("::")
      when Prism::CallNode
        note(path, node, nil, handed)
      end
      if owned && (value = node.compact_child_nodes.last).is_a?(Prism::CallNode)
        note(path, value, owned, handed)
        value.compact_child_nodes.each { made(path, _1, nesting, handed) }
      else
        node.compact_child_nodes.each { made(path, _1, nesting, handed) }
      end
    end

    # Records the class that one call makes, if it makes one. Struct.new and
    # Data.define do, and another call may where its block mixes a module in.
    # @rbs path: String
    # @rbs call: Prism::CallNode
    # @rbs owner: String?
    # @rbs handed: bool
    # @rbs above: bool
    #: (String, Prism::CallNode, String?, bool, ?above: bool) -> void
    def note(path, call, owner, handed, above: false)
      # RSpec's `it "..." do` takes a description, and makes no class: an
      # include in it is a matcher. The class of a group has no member that
      # its description names. `let(:title)` does give the group a method.
      return if ClosedWorld.spec?(path) && ClosedWorld.spec_self?(call) && !SPEC_DEFINERS.include?(call.name) && !@spec_words.include?(call.name.to_s)

      block = call.block
      mixes = block.is_a?(Prism::BlockNode) && mixes?(block)
      return unless Overrides.makes?(call) || mixes

      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      # `Class.new(Base) { include Lab }` names a parent and no method.
      spelled = given.flat_map { |each| each.is_a?(Prism::KeywordHashNode) ? each.elements.map { |pair| pair.is_a?(Prism::AssocNode) ? pair.key : pair } : [each] }
                     .reject { _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
      names = spelled.filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      unknown = names.size < spelled.size
      return if names.empty? && !unknown
      # One that no constant names stands below nothing the text does not mix,
      # but for a class whose superclass a call gives, which `anywhere` is for.
      if owner.nil? && unknown && !mixes && !handed
        @unnamed ||= "#{path}:#{call.location.start_line}"
        return
      end

      @made << Made.new(owner: owner, names: unknown ? nil : names.to_set, place: "#{path}:#{call.location.start_line}", above: above, alone: owner.nil? && !mixes && Overrides.makes?(call))
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def mixes?(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes)
        each.is_a?(Prism::CallNode) && Outline::MIXERS.include?(each.name)
      end
    end

    # Whether a text mixes a module into what is neither self nor a constant.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def hands_on?(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes)
        next unless each.is_a?(Prism::CallNode) && Outline::MIXERS.include?(each.name) && (receiver = each.receiver)

        [Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode].none? { receiver.is_a?(_1) }
      end
    end

    # Records the methods that a text takes as objects.
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> void
    def take(path, node)
      nodes = [node] #: Array[Prism::Node]
      making = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes.each do |each|
        nodes.concat(each.compact_child_nodes)
        place = "#{path}:#{each.location.start_line}"
        case each
        when Prism::ConstantReadNode then @unnamed ||= place if %i[Struct Data].include?(each.name) && !making.include?(each)
        when Prism::CallNode
          making << each.receiver if Overrides.makes?(each) && each.receiver
          if TAKES.include?(each.name)
            name = each.arguments&.arguments&.first
            name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? @taken[name.unescaped] ||= place : @taken_any ||= place
          elsif each.name == :unbind
            @taken_any ||= place
          elsif (body = defined_from(each))
            # `define_method(:held, box.method(:held))`; a body that the call
            # does not show may be such an object too.
            name = body.arguments&.arguments&.first if body.is_a?(Prism::CallNode) && ClosedWorld::METHOD_OBJECTS.include?(body.name)
            name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? @taken[name.unescaped] ||= place : @taken_any ||= place
          end
        when Prism::SymbolNode, Prism::StringNode
          @taken_any ||= place if HANDED.include?(each.unescaped)
          @unnamed ||= place if %w[Struct Data].include?(each.unescaped)
        end
      end
    end

    # What a call that defines a method takes as its body, where that is no
    # block and no lambda. A send of the call has it one place later.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def defined_from(call)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      name = call.name
      if ClosedWorld::SENDS.include?(name)
        spelled = Outline.literal_name(given.first) or return
        name = Literal.symbol(spelled)
        given = given.drop(1)
      end
      return unless DEFINES.include?(name)

      body = given.any?(Prism::SplatNode) ? given.last : given[1]
      body unless body.is_a?(Prism::LambdaNode) || (body.is_a?(Prism::CallNode) && body.receiver.nil? && %i[lambda proc].include?(body.name))
    end

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # The classes and modules whose bodies mix in what no constant names, as
    # `include Module.new { ... }` and `extend fields(:id)` do. An outline
    # leaves such a mixin out, and with it a module whose methods code copies:
    # to the module itself with `module_function`, or to any class with
    # `import_methods`.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]
    def unnamed_mixins(node, nesting)
      found = [] #: Array[String]
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : [*nesting, name]
      when Prism::CallNode
        found << nesting.join("::") if !nesting.empty? && Outline::MIXERS.include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && unnamed?(node)
        found << nesting.join("::") if !nesting.empty? && node.name == :module_function
      end
      found + node.compact_child_nodes.flat_map { unnamed_mixins(_1, nesting) }
    end

    # The last names of the modules whose methods a refinement copies, or a
    # `module_function` from outside the module, as `Fmt.send(:module_function,
    # :label)` does. nil where a text does not name one.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def imported(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        next unless text.match?(COPIES)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        named = Set.new #: Set[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          return nil if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && COPIERS.include?(node.unescaped) && !named.include?(node)
          next unless node.is_a?(Prism::CallNode)

          first, = node.arguments&.arguments
          sent = first if ClosedWorld::SENDS.include?(node.name) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped == "module_function"
          if node.name == :import_methods
            return nil if unnamed?(node)

            (node.arguments&.arguments || []).each { found << last(_1.slice) }
          elsif sent || (node.name == :module_function && node.receiver && !node.receiver.is_a?(Prism::SelfNode))
            return nil unless CONSTANT.match?(node.receiver&.slice.to_s)

            found << last(node.receiver&.slice.to_s)
            named << sent if sent
          end
        end
      end
      found
    end

    # The last names of the constants in the strings that the texts run as
    # code, or nil where one mixes in what it does not name, or names by a
    # constant that a text writes.
    # @rbs texts: Hash[String, String]
    # @rbs written: Set[String]
    #: (Hash[String, String], Set[String]) -> Set[String]?
    def coded(texts, written)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        next unless text.match?(CODED)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode)

          given = node.arguments&.arguments || [] #: Array[Prism::Node]
          sent = ClosedWorld::SENDS.include?(node.name) && Redefined::EVALS.include?(Outline.literal_name(given.first)&.to_sym)
          next unless sent || Redefined::EVALS.include?(node.name)

          code = given[sent ? 1 : 0]
          parts = code.is_a?(Prism::InterpolatedStringNode) ? code.parts : [code]
          spelled = parts.filter_map { Outline.literal_name(_1) }.join
          names = spelled.scan(/[A-Z]\w*/).to_set(&:to_s)
          found.merge(names)
          next unless spelled.match?(MIXES)
          return if parts.any? { !_1.is_a?(Prism::StringNode) } || names.intersect?(written) || unnamed_in?(Trees.parse(spelled).value)
        end
      end
      found
    end

    # Whether a call in the code mixes in what no constant names.
    # @rbs code: Prism::Node
    #: (Prism::Node) -> bool
    def unnamed_in?(code)
      nodes = [code] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        node.is_a?(Prism::CallNode) && (ClosedWorld.handed_modules(node) || []).any? { |each| !CONSTANT.match?(each&.slice.to_s) }
      end
    end

    # The last names of the constants that a call mixes into what no constant
    # names, as `mods.each { |mod| Late.include(mod) }` does.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def given_unnamed(node)
      found = node.compact_child_nodes.flat_map { given_unnamed(_1) }
      return found unless node.is_a?(Prism::CallNode) && Outline::MIXERS.include?(node.name) && CONSTANT.match?((host = node.receiver&.slice).to_s)

      (node.arguments&.arguments || []).all? { CONSTANT.match?(_1.slice) } ? found : [last(host.to_s), *found]
    end

    # The full name of a class or module statement in the nesting.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    # @rbs nesting: Array[String]
    #: (Prism::ClassNode | Prism::ModuleNode, Array[String]) -> Array[String]
    def within(node, nesting)
      name = node.constant_path.slice
      top = name.delete_prefix("::").delete_prefix("Object::")
      top == name ? [*nesting, name] : [top]
    end

    # What the calls of include, extend, and prepend with constants mix in, at
    # any depth of a body or on a constant. body says whether the node is a
    # statement of a class body itself.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs body: bool
    #: (Prism::Node, Array[String], bool) -> Array[Mixin]
    def mixins_in(node, nesting, body)
      found = [] #: Array[Mixin]
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = within(node, nesting)
        statements = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
        return statements.flat_map { mixins_in(_1, inner, node.is_a?(Prism::ClassNode)) }
      when Prism::SingletonClassNode
        return node.compact_child_nodes.flat_map { mixins_in(_1, nesting, false) }.map { nesting.join("::") == _1.host ? _1.with(how: :extend, direct: false) : _1 }
      when Prism::CallNode
        receiver = node.receiver
        own = receiver.nil? || receiver.is_a?(Prism::SelfNode)
        if Outline::MIXERS.include?(node.name) && (own ? !nesting.empty? : CONSTANT.match?(receiver&.slice.to_s))
          host = own ? nesting.join("::") : last(receiver&.slice.to_s)
          found = (node.arguments&.arguments || []).filter_map { Mixin.new(host:, mixed: last(_1.slice), how: node.name, direct: own && body && node.name == :prepend) if CONSTANT.match?(_1.slice) }
        end
      end
      found + node.compact_child_nodes.flat_map { mixins_in(_1, nesting, false) }
    end

    # Records what the calls of include, extend, and prepend mix into a value.
    # self is one but in the body of a class or module, where it is the class
    # around (mixins_in). home is the last name of that class, and moved says
    # that a def or a block stands between the call and its body. In the block
    # of a hook that runs for each class that includes the module, such as
    # `included do`, self stands below the module as any other host does.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs home: String?
    # @rbs moved: bool
    # @rbs groups: Array[Symbol]
    #: (String, Prism::Node, String?, bool, Array[Symbol]) -> void
    def spread_in(path, node, home, moved, groups)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        home = last(node.constant_path.slice)
        moved = false
      when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode
        moved = true
      when Prism::SingletonClassNode then moved ||= home.nil?
      when Prism::CallNode
        receiver = node.receiver
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        first = given.first
        named = first.unescaped.to_sym if Redefined::SENDS.include?(node.name) && first.is_a?(Prism::SymbolNode)
        sent = named && [*Outline::MIXERS, *Outline::HOOKED].include?(named)
        mixer = sent && named ? named : node.name
        own = receiver.nil? || receiver.is_a?(Prism::SelfNode)
        # `Loud.extend_object(late)` names the module in front.
        mixed = if Outline::HOOKED.include?(mixer)
          [receiver] #: Array[Prism::Node?]
        elsif sent || (Outline::MIXERS.include?(mixer) && (own ? moved || home.nil? : !CONSTANT.match?(receiver&.slice.to_s)))
          sent ? given.drop(1) : given
        end
        mixed = nil if @matchers.include?(node)
        made = @class_known && !sent && given.one? && Outline::MIXERS.include?(mixer) && FRESH.match?(receiver&.slice.to_s) && !replaced?("new")
        made ||= @main && !sent && own && home.nil? && !moved && %i[include extend].include?(mixer) && path.match?(RUN)
        grouped = !sent && mixer == :include && receiver.is_a?(Prism::LocalVariableReadNode) && groups.include?(receiver.name)
        made = (made || grouped) && !replaced?(mixer.to_s)
        # RSpec takes what says which groups get the module there.
        mixed = mixed&.grep_v(Prism::KeywordHashNode)&.grep_v(Prism::SymbolNode) if grouped
        mixed&.each do |each|
          module_name = each.nil? || each.is_a?(Prism::SelfNode) ? home : (last(each.slice) if CONSTANT.match?(each.slice))
          into = module_name && made && @hooked&.include?(module_name) == false ? @fresh : @spread #: Hash[untyped, String]
          into[module_name] ||= "#{path}:#{node.location.start_line}"
          @spread_first << module_name if FIRST.include?(mixer)
        end
        spread_in_code(path, first, node.location.start_line) if Redefined::EVALS.include?(node.name)
        groups += [configuration(node)].compact
      end
      node.compact_child_nodes.each { spread_in(path, _1, home, moved, groups) }
    end

    # The name of the parameter that a block of `RSpec.configure` takes the
    # configuration in, where nothing in the block writes the name again. What
    # it includes goes into example groups, and no class of the project stands
    # above or below one but Object.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Symbol?
    def configuration(call)
      return unless call.name == :configure && call.receiver&.slice&.match?(/\A(?:::)?RSpec\z/) && @rspec_known && !replaced?("configure")

      block = call.block
      parameters = block.is_a?(Prism::BlockNode) && block.parameters
      parameter = parameters.is_a?(Prism::BlockParametersNode) && parameters.parameters&.requireds&.first
      return unless block && parameter.is_a?(Prism::RequiredParameterNode)

      nodes = [block] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      parameter.name if nodes.none? { !_1.equal?(parameter) && binds(_1) == parameter.name }
    end

    # The name of the local that a node gives a value.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def binds(node)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
           Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        node.name
      end
    end

    # Whether a text has a method of its own that main or Class may answer the
    # name with: it may mix the module into a class of the project.
    # @rbs name: String
    #: (String) -> bool
    def replaced?(name) = @replaced.any? { |each| each.names.nil? || each.names.any? { _1 === name } }

    # The same in a string of code. A string with a part that the text does not
    # spell may mix in any module, where a part that it spells names a mixer.
    # @rbs path: String
    # @rbs code: Prism::Node?
    # @rbs line: Integer
    #: (String, Prism::Node?, Integer) -> void
    def spread_in_code(path, code, line)
      case code
      when Prism::StringNode
        return unless code.unescaped.match?(MIXES)

        inner = Trees.parse(code.unescaped, line:).value
        spread_in(path, inner, nil, true, [])
        mixins_in(inner, [], false).each { @spread[_1.mixed] ||= "#{path}:#{line}" }
        @spread[nil] ||= "#{path}:#{line}" unless given_unnamed(inner).empty? && unnamed_mixins(inner, []).empty?
      when Prism::InterpolatedStringNode
        @spread[nil] ||= "#{path}:#{line}" if code.parts.any? { _1.is_a?(Prism::StringNode) && _1.unescaped.match?(MIXES) }
      end
    end

    # The classes whose superclass is a struct made where they are opened, each
    # with that call as written.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> Array[[String, String]]
    def structs_in(node, nesting)
      found = [] #: Array[[String, String]]
      nesting = within(node, nesting) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      if node.is_a?(Prism::ClassNode) && (parent = node.superclass&.slice) && parent.match?(/\b(?:Struct\.new|Data\.define)\b/)
        found << [nesting.join("::"), parent]
      end
      found + node.compact_child_nodes.flat_map { structs_in(_1, nesting) }
    end

    # The classes and modules that the text opens, at any depth.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (String, Prism::Node, Array[String]) -> Array[Space]
    def opened_in(path, node, nesting)
      found = [] #: Array[Space]
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        nesting = within(node, nesting)
        parent = node.superclass if node.is_a?(Prism::ClassNode)
        name = nesting.join("::")
        defined = Set.new #: Set[[String, bool]]
        queue = [[node.body, false]] #: Array[[Prism::Node?, bool]]
        while (entry = queue.pop)
          each, singleton = entry
          case each
          when nil, Prism::ClassNode, Prism::ModuleNode then next
          when Prism::SingletonClassNode then singleton = true
          when Prism::DefNode then defined << [each.name.to_s, singleton || !each.receiver.nil?]
          end
          each.compact_child_nodes.each { queue << [_1, singleton] }
        end
        found << Space.new(name:, path:, parents: parent ? [last(parent.slice)] : [], mixins: mixins_in(node, nesting[0...-1] || [], false).select { _1.host == name }.map(&:mixed), defined:)
      end
      found + node.compact_child_nodes.flat_map { opened_in(path, _1, nesting) }
    end

    # Whether a call that mixes modules in takes one that no constant names.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def unnamed?(call)
      (call.arguments&.arguments || []).any? { |each| [Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::SelfNode].none? { each.is_a?(_1) } }
    end

    # Whether a class or module mixes in a constant that a text writes a value
    # to: `Fields = Labels` may make `include Fields` mix in any module.
    # @rbs outline: Outline::Namespace
    # @rbs written: Set[String]
    #: (Outline::Namespace, Set[String]) -> bool
    def mixes_value?(outline, written) = [*outline.includes, *outline.extends].any? { written.include?(last(_1.path)) }

    # Whether no text settles the superclass of a class. held is what the
    # texts define, numbered those names and the ones that they write any
    # value to, as `ROWS[0]` may be a class that a list holds, and any says
    # that one of them writes a constant that it does not name, which may
    # then be any that no text defines.
    # @rbs outline: Outline::Namespace
    # @rbs written: Set[String]
    # @rbs held: Set[String]
    # @rbs numbered: Set[String]
    # @rbs any: bool
    #: (Outline::Namespace, Set[String], Set[String], Set[String], bool) -> bool
    def rootless?(outline, written, held, numbered, any)
      return true if outline.kind == "class" && written.include?(last(outline.name))

      parent = outline.superclass&.path
      return false if parent.nil?

      path = parent[CONSTANT]
      # `ActiveRecord::Migration[8.1]` is the library's to answer.
      library = parent[/\A((?:::)?[A-Z]\w*(?:::[A-Z]\w*)*)\[\d+(?:\.\d+)?\]\z/, 1] unless path
      return !Overrides.makes?(Trees.parse(parent).value.statements.body.first) unless path || library
      return true if written.include?(last((path || library).to_s))

      library ? any || numbered.include?(last(library)) : any && !held.include?(last(path.to_s))
    end

    # Whether a value is a new class that stands below none of the project's.
    # A call on that class may give any other (`Struct.new(:a).then { Base }`).
    # @rbs value: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.makes?(value)
      value.is_a?(Prism::CallNode) && MAKES.include?([value.receiver&.slice.to_s.delete_prefix("::"), value.name])
    end

    # @rbs path: String
    # @rbs outline: Outline::Namespace
    #: (String, Outline::Namespace) -> Space
    def space(path, outline)
      Space.new(name: outline.name, path: path, parents: [outline.superclass].compact.map { last(_1.path) },
                mixins: [*outline.includes, *outline.extends].map { last(_1.path) },
                defined: outline.defined_methods.to_set { [_1.name, _1.singleton] })
    end

    # Records on each unread class the variables that a module it mixes in
    # writes, whichever text states the module.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def mix(texts)
      return if @unread.all? { _1.mixins.empty? }

      own = @written_on
      @written_on = {}
      mixed = {} #: Hash[String, Array[String]]
      texts.each do |path, text|
        next unless text.include?("module")

        variables(path, Trees.of(text).value, [], true)
        Outline.of(text).each { |outline| (mixed[last(outline.name)] ||= []).concat([*outline.includes, *outline.extends].map { last(_1.path) }) }
      end
      writes = @written_on.group_by { |(owner, _), _| last(owner) }
      @written_on = own
      @unread.each do |space|
        names = space.mixins.uniq
        names.each { |name| names.concat((mixed[name] || []) - names) }
        names.flat_map { writes[_1] || [] }.each { |(_, name), place| @written_on[[space.name, name]] ||= place }
      end
    end

    # Records the instance variables that a text writes. nesting holds the
    # names of the class statements around the node, and own says whether self
    # there is of the innermost one, or the program's own object.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs own: bool
    #: (String, Prism::Node, Array[String], bool) -> void
    def variables(path, node, nesting, own)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : [*nesting, name]
        own = true
      when Prism::CallNode
        @loose << nesting.join("::") if !nesting.empty? && Outline::MIXERS.include?(node.name) && unnamed?(node)
        block = node.block
        if block.is_a?(Prism::BlockNode) && (MOVES.include?(node.name) || (nesting.empty? && node.receiver))
          node.compact_child_nodes.each { variables(path, _1, nesting, own && !_1.equal?(block)) }
          return
        end
      when Prism::DefNode
        own &&= node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) || node.receiver&.slice == nesting.last
        # Ruby makes a def at the top a method of Object.
        nesting = ["Object"] if nesting.empty? && node.receiver.nil?
      when Prism::SingletonClassNode
        own &&= node.expression.is_a?(Prism::SelfNode)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        place = "#{path}:#{node.location.start_line}"
        if !own then @written_anywhere[node.name.to_s] ||= place
        elsif !nesting.empty? then @written_on[[nesting.join("::"), node.name.to_s]] ||= place
        end
      end
      node.compact_child_nodes.each { variables(path, _1, nesting, own) }
    end

    # The last names of the constants that a text writes with a value other
    # than a literal, whether a text writes one it does not name, and the
    # last names of all that a text writes.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Set[String], bool, Set[String]]
    def self.given_constants(texts)
      found = Set.new #: Set[String]
      stored = Set.new #: Set[String]
      any = false
      texts.each_value do |text|
        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode
            stored << node.name.to_s
            found << node.name.to_s if class?(node.value)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
            stored << node.target.name.to_s
            found << node.target.name.to_s if class?(node.value)
          when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode then any = true if node.unescaped == "const_set"
          when Prism::CallNode
            next unless node.name == :const_set

            name = node.arguments&.arguments&.first
            name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? found << name.unescaped : any = true
          end
        end
      end
      [found, any, stored | found]
    end

    # Whether a value may be a class with a superclass of the project's.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def self.class?(value)
      return false if makes?(value)

      Redefined::Walk::LITERALS.none? { value.is_a?(_1) }
    end
  end
end
