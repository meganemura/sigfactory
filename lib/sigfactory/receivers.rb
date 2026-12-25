# frozen_string_literal: true
# rbs_inline: enabled

require "set"

module Sigfactory
  # Whether code of one class or module, writing an instance variable on
  # self, can be writing on an object that a reader of another class or
  # module reads the variable from. A type of a reader holds what the
  # writers of its variable write, so every write that may land on the
  # reader's object counts, and only a write shown to land elsewhere is
  # left out.
  #
  # One rule for the two places that ask: the builder of the shipped
  # contracts, which reads the library's sources, and the gem, which reads
  # the app's checked code and the facts. Each hands in the hierarchy it
  # knows; this module reads no file and knows neither Prism nor Rails.
  module Receivers
    # What the caller knows of the classes and modules.
    # parents: each class whose superclass is known, with it, or nil where
    # it is Object; a class missing here is unknown. modules: the known
    # modules. mixins: what each class or module includes, prepends, or
    # extends. closed: the classes whose subclasses and mixins are all in
    # this hierarchy, which only a reading of the whole program can say.
    # open: the modules that code outside this hierarchy may mix into
    # something. hosts: what mixes each module in, which `hierarchy` works
    # out from mixins. below: the classes right below each class, worked
    # out from parents the same way. views: the view classes Rails makes at run time for
    # the controllers and mailers, one each, as subclasses of
    # ActionView::Base with no name, which no class can inherit from.
    # lineages: the superclasses of a class that is unknown here, where the
    # booted app says them all.
    Hierarchy = Data.define(
      :parents, #: Hash[String, String?]
      :modules, #: Set[String]
      :mixins, #: Hash[String, Array[String]]
      :closed, #: Set[String]
      :open, #: Set[String]
      :hosts, #: Hash[String, Array[String]]
      :below, #: Hash[String, Array[String]]
      :views, #: Set[String]
      :lineages #: Hash[String, Array[String]]
    )

    # Every object runs the methods of these, whatever parents says of its
    # class: a class right below Object has nil there.
    ROOTS = %w[Object BasicObject].freeze #: Array[String]

    # A class or a module is itself an object of these.
    OF_CLASSES = %w[Module Class].freeze #: Array[String]

    # How the owner of a method of a class's or a module's own object ends.
    SINGLETON = "::<<self" #: String

    # The class Rails makes each view class a subclass of.
    VIEW = "ActionView::Base" #: String

    # @rbs parents: Hash[String, String?]
    # @rbs modules: Set[String]
    # @rbs mixins: Hash[String, Array[String]]
    # @rbs closed: Set[String]
    # @rbs open: Set[String]
    # @rbs views: Set[String]
    # @rbs lineages: Hash[String, Array[String]]
    #: (parents: Hash[String, String?], modules: Set[String], mixins: Hash[String, Array[String]], ?closed: Set[String], ?open: Set[String], ?views: Set[String], ?lineages: Hash[String, Array[String]]) -> Hierarchy
    def self.hierarchy(parents:, modules:, mixins:, closed: Set.new, open: Set.new, views: Set.new, lineages: {})
      hosts = {} #: Hash[String, Array[String]]
      mixins.each { |host, names| names.each { (hosts[_1] ||= []) << host } }
      Hierarchy.new(parents:, modules:, mixins:, closed:, open:, hosts:, below: below(parents), views:, lineages:)
    end

    # The classes right below each class.
    # @rbs parents: Hash[String, String?]
    #: (Hash[String, String?]) -> Hash[String, Array[String]]
    def self.below(parents)
      found = {} #: Hash[String, Array[String]]
      parents.each { |klass, parent| (found[parent] ||= []) << klass if parent }
      found
    end

    # The known classes below one class.
    # @rbs hierarchy: Hierarchy
    # @rbs klass: String
    #: (Hierarchy, String) -> Array[String]
    def self.descendants(hierarchy, klass)
      found = Set[klass] #: Set[String]
      pending = [klass]
      pending.each { |name| hierarchy.below.fetch(name, []).each { pending << _1 if found.add?(_1) } }
      pending.drop(1)
    end

    # The classes that take a module, by way of other modules too, nil where
    # code that the hierarchy does not hold may take it, or where nothing does.
    # One that a class or a module extends is taken by that object's own class,
    # under the name that ends in SINGLETON.
    # @rbs hierarchy: Hierarchy
    # @rbs source: String
    #: (Hierarchy, String) -> Array[String]?
    def self.takers(hierarchy, source)
      seen = Set[source]
      queue = [source]
      found = [] #: Array[String]
      queue.each do |at|
        hosts = hierarchy.hosts.fetch(at, []) - [at]
        return if hierarchy.open.include?(at) || hosts.empty?

        hosts.each { |host| hierarchy.modules.include?(host) ? (queue << host if seen.add?(host)) : found << host }
      end
      found.uniq.sort
    end

    # A class and its ancestors as far as they are known, the first unknown
    # one included, and whether the walk ended above a known root.
    # @rbs parents: Hash[String, String?]
    # @rbs klass: String
    #: (Hash[String, String?], String) -> [Array[String], bool]
    def self.ancestry(parents, klass)
      found = [] #: Array[String]
      at = klass #: String?
      loop do
        name = at or break
        return [found, false] if found.include?(name)

        found << name
        return [found, false] unless parents.key?(name)

        at = parents[name]
      end
      [found, true]
    end

    # Whether a write by code of writer can land on an object that a reader
    # owned by reader reads. A module's code runs on its hosts. Between
    # two classes, single inheritance rules out a shared instance when
    # neither inherits from the other. Where the reader is a module, or a
    # class this hierarchy does not hold, a subclass of the writer can mix
    # it in, so the write is left out only when the writer and every class
    # below it are closed and mix in nothing but known modules that are
    # not the reader. An unknown link keeps the write. A reader of a class's
    # own object (`Owner::<<self`) shares with the class methods of what
    # writes, which a writer's name does not tell from its other methods.
    # @rbs hierarchy: Hierarchy
    # @rbs reader: String
    # @rbs writer: String
    # @rbs seen: Set[String]
    #: (Hierarchy, String, String, ?Set[String]) -> bool
    def self.shared?(hierarchy, reader, writer, seen = Set.new)
      return true if writer == reader || ROOTS.include?(writer)

      if reader.end_with?(SINGLETON)
        return true if OF_CLASSES.include?(writer)

        return shared?(hierarchy, reader.delete_suffix(SINGLETON), writer, seen)
      end

      parents = hierarchy.parents
      # A write on whatever view it is, as a spec's `assign` makes, lands on
      # no object of a class that is known to have no view above it, such as
      # a controller.
      if writer == VIEW && parents.key?(reader)
        above, rooted = lineage(hierarchy, reader)
        return !rooted || above.include?(VIEW) || ancestry(parents, VIEW).first.include?(reader)
      end
      # A view object is an instance of its view class, which nothing
      # inherits from, so it is a class of the app's only where that class
      # is ActionView::Base or one of its ancestors. Those are the
      # library's, unless the app opens ActionView::Base and the hierarchy
      # holds its superclass. A module may be mixed into anything.
      if hierarchy.views.include?(writer)
        return true unless parents.key?(reader)

        return ancestry(parents, VIEW).first.include?(reader)
      end
      unless parents.key?(writer)
        return true unless hierarchy.modules.include?(writer) && !hierarchy.open.include?(writer)

        # A module that extends itself runs its methods on itself, too.
        hosts = hierarchy.hosts.fetch(writer, []) - [writer]
        return true if hosts.empty? || !seen.add?(writer)

        return hosts.any? { shared?(hierarchy, reader, _1, seen.dup) }
      end
      return related?(hierarchy, reader, writer) if parents.key?(reader)

      return true unless hierarchy.closed.include?(writer)

      family = [writer, *descendants(hierarchy, writer)]
      !family.all? { hierarchy.closed.include?(_1) && clear?(hierarchy, _1, reader) }
    end

    # Whether code of the module may run on an object that is made of the
    # class itself. One of a class below it may hold what only that class
    # mixes in, and lands? speaks of both.
    # @rbs hierarchy: Hierarchy
    # @rbs klass: String
    # @rbs name: String -- the module
    # @rbs seen: Set[String]
    #: (Hierarchy, String, String, ?Set[String]) -> bool
    def self.mixed_into?(hierarchy, klass, name, seen = Set.new)
      above, rooted = lineage(hierarchy, klass)
      return true if !rooted || !hierarchy.parents.key?(klass) || ROOTS.include?(name) || hierarchy.open.include?(name)

      hosts = hierarchy.hosts.fetch(name, []) - [name]
      return true if hosts.empty? || !seen.add?(name)

      hosts.any? do |host|
        next false if host.end_with?(SINGLETON)
        next mixed_into?(hierarchy, klass, host, seen.dup) if hierarchy.modules.include?(host)

        above.include?(host) || ROOTS.include?(host) || !hierarchy.parents.key?(host)
      end
    end

    # Whether a write on self by code of the writer can land on an object
    # that the reader names. A module's objects are those of its hosts, and
    # the hierarchy has to hold each host that the booted app shows and to name
    # as open what a text may mix in unseen. A module that a class or a module
    # extends runs on that object itself, which has the methods of Class and of
    # Module too. A view class is no class of the hierarchy, so what shared?
    # says of it is asked here the other way: a view object is
    # one of the classes above ActionView::Base or what those mix in, or
    # what the view's own helpers hold.
    # @rbs hierarchy: Hierarchy
    # @rbs reader: String
    # @rbs writer: String
    # @rbs seen: Set[String]
    #: (Hierarchy, String, String, ?Set[String]) -> bool
    def self.lands?(hierarchy, reader, writer, seen = Set.new)
      if reader != writer && hierarchy.modules.include?(reader) && !hierarchy.open.include?(reader)
        hosts = hierarchy.hosts.fetch(reader, []) - [reader]
        return true if OF_CLASSES.intersect?(lineage(hierarchy, writer).first) || hosts.empty? || !seen.add?("reader #{reader}")

        return hosts.any? { lands?(hierarchy, _1, writer, seen.dup) }
      end
      return shared?(hierarchy, reader, writer) unless hierarchy.views.include?(reader) && reader != writer
      if hierarchy.modules.include?(writer)
        hosts = hierarchy.hosts.fetch(writer, []) - [writer]
        return true if hosts.empty? || hierarchy.open.include?(writer) || !seen.add?(writer)

        return hosts.any? { lands?(hierarchy, reader, _1, seen.dup) }
      end

      above, rooted = lineage(hierarchy, writer)
      !hierarchy.parents.key?(writer) || !rooted || above.include?(VIEW)
    end

    # Whether one class inherits from the other, or a link between them is
    # unknown.
    # @rbs hierarchy: Hierarchy
    # @rbs reader: String
    # @rbs writer: String
    #: (Hierarchy, String, String) -> bool
    def self.related?(hierarchy, reader, writer)
      return true if ROOTS.include?(writer)

      down, rooted_down = lineage(hierarchy, reader)
      up, rooted_up = lineage(hierarchy, writer)
      down.include?(writer) || up.include?(reader) || !rooted_down || !rooted_up
    end

    # The ancestry of a class with the superclasses the booted app gives of
    # the first class that is unknown here. Its modules stay unknown, so a
    # question about a module goes by `ancestry` alone.
    # @rbs hierarchy: Hierarchy
    # @rbs klass: String
    #: (Hierarchy, String) -> [Array[String], bool]
    def self.lineage(hierarchy, klass)
      names, rooted = ancestry(hierarchy.parents, klass)
      above = rooted ? nil : hierarchy.lineages[names.last.to_s]
      above && !hierarchy.parents.key?(names.last.to_s) ? [names + above, true] : [names, rooted]
    end

    # Whether a class's whole ancestry is known and holds neither the
    # reader nor a module that is not known.
    # @rbs hierarchy: Hierarchy
    # @rbs klass: String
    # @rbs reader: String
    #: (Hierarchy, String, String) -> bool
    def self.clear?(hierarchy, klass, reader)
      names, rooted = ancestry(hierarchy.parents, klass)
      rooted && !names.include?(reader) && names.all? { known_modules?(hierarchy, hierarchy.mixins.fetch(_1, []), reader, Set.new) }
    end

    # @rbs hierarchy: Hierarchy
    # @rbs names: Array[String]
    # @rbs reader: String
    # @rbs seen: Set[String]
    #: (Hierarchy, Array[String], String, Set[String]) -> bool
    def self.known_modules?(hierarchy, names, reader, seen)
      names.all? do |name|
        next false if name == reader || !hierarchy.modules.include?(name)
        next true unless seen.add?(name)

        known_modules?(hierarchy, hierarchy.mixins.fetch(name, []), reader, seen)
      end
    end
  end
end
