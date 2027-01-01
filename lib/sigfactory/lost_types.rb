# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "open_type"
require_relative "outline"
require_relative "patched_signatures"
require_relative "signatures"
require_relative "trees"
require_relative "workspace"

module Sigfactory
  # The places of an app that had a type before a change and are untyped
  # after it: a result, a parameter, or an instance variable. It is pure: the
  # app's Ruby texts and the signatures of both sides in, the places out, and
  # the lines of RBS that would give each its earlier type back. It knows
  # Prism and RBS, and nothing of git, files, or the checker.
  #
  # A place counts only where both sides have it under one owner and one
  # name. A method that is gone, has a new name, or moved to another class
  # lost nothing: the code that called it changed with it, or the check
  # refuses the call. Only a type that is untyped as a whole counts, and not
  # an untyped element of a list, which the diff of the signatures shows.
  #
  # The signatures alone say what is lost. The texts only say where it
  # stands, so a form that they do not show costs a line number and never a
  # finding. What sigfactory writes again from another place, such as a
  # model's method on its relations, is left out only beside that place.
  module LostTypes
    # The signatures of one side: what sigfactory wrote, and what a person did.
    Side = Data.define(
      :texts, #: Hash[String, String]
      :generated, #: Array[String]
      :written #: Array[String]
    )

    # slot is nil for a result, and the name of a parameter or an instance
    # variable. name is nil for a variable, `self.` stands in front of the
    # name of a method or a variable of the class itself. line is nil where
    # no text shows the name, as for a column.
    Loss = Data.define(
      :owner, #: String
      :name, #: String?
      :slot, #: String?
      :type, #: String
      :path, #: String?
      :line, #: Integer?
      :repair #: String?
    )

    # A parameter as its place, its name, and its type.
    # @rbs!
    #   type parameter = [String, String?, untyped]
    #   type key = [String, String]
    #   type place = [String, Integer?]
    #   type within = :body | :meta | :class | :object

    # Where a class of the app gives a name: its methods, the names that a
    # call in its body spells, its instance variables, and the readers that
    # Ruby makes for them.
    Places = Data.define(
      :defs, #: Hash[key, place]
      :spelled, #: Hash[key, place]
      :variables, #: Hash[key, place]
      :readers, #: Set[key]
      :classes #: Hash[String, place]
    )

    # The signatures of one side by place, every name in full: how each class
    # opens, what it mixes in, extends, and inherits from, the methods that
    # are another name of one, and those that only the interface of a record
    # gives.
    Held = Data.define(
      :methods, #: Hash[key, untyped]
      :variables, #: Hash[key, untyped]
      :heads, #: Hash[String, String]
      :mixed, #: Hash[String, Array[String]]
      :extended, #: Hash[String, Array[String]]
      :supers, #: Hash[String, String]
      :aliases, #: Hash[key, String]
      :recorded #: Set[key]
    )

    # What a place is asked against: the lost slots of the methods and the lost
    # variables, the places with a line that this change writes by hand, the
    # signatures and the texts, and what the facts say of models and pages.
    Seen = Data.define(
      :lost, #: Hash[key, Array[[String?, untyped]]]
      :gone, #: Hash[key, untyped]
      :fresh, #: Set[key]
      :old, #: Held
      :new, #: Held
      :places, #: Places
      :generated, #: Hash[String, Array[String]]
      :pages #: Hash[String, Array[String]]
    )

    # A record answers the readers of this interface as its class's own.
    RECORD = "::_Record" #: String

    # The names that sigfactory gives what it writes beside a class of the
    # app: the relations of a model, the methods a controller lends its
    # pages, and the interfaces that say what a page or a record answers.
    BESIDE = /::(?:HelperMethods|ActiveRecord_\w+|_[A-Z]\w*)\z/ #: Regexp

    # The classes that sigfactory makes up, in RBS alone.
    OWN = "::Sigfactory::" #: String
    PAGES = "::Sigfactory::Views::" #: String

    # The names of the methods that Rails makes beside the reader of a column
    # or an association.
    MADE = ((Signatures::ATTRIBUTE_METHODS + Signatures::SINGULAR_METHODS + Signatures::BELONGS_TO_METHODS + Signatures::COLLECTION_METHODS).map(&:first).uniq - ["%s"]).freeze #: Array[String]

    # The types that say nothing of a value a caller could use.
    NO_VALUE = [RBS::Types::Bases::Void, RBS::Types::Bases::Bottom, RBS::Types::Bases::Top].freeze #: Array[singleton(RBS::Types::Bases::Base)]

    # The places that lost their type, how many of the lost ones a person
    # left untyped in a signature file, which says that they know, and the
    # methods of libraries that have no type any more. Those are no places of
    # the app: sigfactory reads a library's method only where the code names
    # it, so one goes with the last call, and a place that needs it is listed.
    # @rbs before: Side
    # @rbs after: Side
    # @rbs untyped: Set[[String, String]]? -- the variables that the run left with no type, which its files leave out; nil where it decided none
    # @rbs generated: Hash[String, Array[String]] -- the names that the app's tables give the classes of its models
    # @rbs pages: Hash[String, Array[String]] -- the controllers and mailers that render each class of pages which several share
    # @rbs library: ^(String) -> bool -- whether a library defines the class, which the app may open too
    # @rbs unread: Hash[String, String] -- the files of the app that no check read, before the change or after it, each with its text at the commit
    #: (before: Side, after: Side, ?untyped: Set[[String, String]]?, ?generated: Hash[String, Array[String]], ?pages: Hash[String, Array[String]], ?library: ^(String) -> bool, ?unread: Hash[String, String]) -> [Array[Loss], Integer, Array[Loss]]
    def self.between(before:, after:, untyped: Set.new, generated: {}, pages: {}, library: ->(_) { false }, unread: {})
      old = held([before.generated + before.written])
      hand = held([after.written], after.generated)
      # A line that a person wrote is the type of its place, and sigfactory
      # leaves that place out of its own files.
      new = held([after.generated, after.written])
      places = places(after.texts)
      # What has no signature now lost a type only where its code stands in a
      # file that a check read, or where the change put it.
      read = places(after.texts.reject { |path, _| unread.key?(path) })
      # A checked file shows a place better than another one of its name.
      places = Places.new(defs: places.defs.merge(read.defs), spelled: places.spelled.merge(read.spelled), variables: places.variables.merge(read.variables),
                          readers: places.readers, classes: places.classes.merge(read.classes))
      unread.each do |path, text|
        now, was = [after.texts.fetch(path), text].map { places({ path => _1 }) }
        next unless now && was

        now.defs.each { |key, place| read.defs[key] ||= place unless was.defs.key?(key) }
        now.variables.each { |key, place| read.variables[key] ||= place unless was.variables.key?(key) }
      end
      losses = [] #: Array[Loss]
      accepted = 0

      gone = old.variables.select do |key, type|
        next false unless typed?(type)

        owner, name = key
        now = declared(new, owner, name) or next (untyped || Set.new).include?(key) || still?(new, owner, name, read)
        OpenType.untyped?(now)
      end
      lost = old.methods.filter_map do |key, was|
        # A def that the code still has and no signature names, as in a file
        # that the change takes out of the check, has no type either.
        now = new.methods[key]
        next if now.nil? && !read.defs.key?(key)

        slots = now ? slots(was, now) : typed(was)
        [key, slots] unless slots.empty?
      end.to_h
      seen = Seen.new(lost:, gone:, fresh: fresh(held([before.written], before.generated), hand), old:, new:, places:, generated:, pages:)
      gone.each do |key, type|
        if hand.variables.key?(key)
          accepted += 1
        elsif (shown = page(key[0], pages))
          # A page's variable is that of the controllers that render it.
          next if shown.any? { |owner| above(old, owner).any? { !_1.start_with?(OWN) && (gone.key?([_1, key[1]]) || seen.fresh.include?([_1, key[1]])) } }

          losses << Loss.new(owner: key[0], name: nil, slot: key[1], type: type.to_s, path: nil, line: nil, repair: nil)
        else
          path, line = places.variables[key] || places.classes[key[0]]
          losses << Loss.new(owner: key[0], name: nil, slot: key[1], type: type.to_s, path:, line:, repair: usable?(type) ? "#{key[1]}: #{type}" : nil)
        end
      end

      libraries = [] #: Array[Loss]
      lost.each do |key, slots|
        owner, name = key
        if hand.methods.key?(key)
          accepted += slots.size
          next
        end
        from = beside(owner, places)
        # The copy of a method that is gone went with it, and what has its
        # name now is another method, as one in a controller's `helper do`.
        next if from && originals(owner, from, name, old, pages).any? { old.methods.key?(_1) } && originals(owner, from, name, new, pages).none? { new.methods.key?(_1) || read.defs.key?(_1) }

        said = slots.reject { |slot, _| again?(key, slot, from, seen) }
        next if said.empty?

        # A class of a library that the app opens gives a place to the
        # methods that the app's code names there, and to no other.
        opened = places.classes[owner] || places.classes[from.to_s] unless library.call(from || owner)
        place = places.defs[key] || places.spelled[key] || opened #: place?
        was = old.methods.fetch(key)
        repair = from ? nil : repaired(was, new.methods.fetch(key, was), said)
        found = said.map { |slot, type| Loss.new(owner:, name:, slot:, type: type.to_s, path: place&.first, line: place&.last, repair:) }
        (place || owner.start_with?(OWN) ? losses : libraries).concat(found)
      end
      [losses, libraries].each { |list| list.sort_by! { [_1.path.to_s, _1.line || 0, _1.owner, _1.name.to_s, _1.slot.to_s] } }
      [losses, accepted, libraries]
    end

    # The places whose line by hand is new in this change, or says another
    # thing than before.
    # @rbs before: Held
    # @rbs after: Held
    #: (Held, Held) -> Set[key]
    def self.fresh(before, after)
      said = ->(member) { member && overloads(member).map { _1.method_type.to_s } }
      after.methods.reject { |key, member| said.call(before.methods[key]) == said.call(member) }.keys.to_set +
        after.variables.reject { |key, type| before.variables[key].to_s == type.to_s }.keys
    end
    private_class_method :fresh

    # The type that a class or one above it declares for a variable.
    # @rbs held: Held
    # @rbs owner: String
    # @rbs name: String
    #: (Held, String, String) -> untyped
    def self.declared(held, owner, name) = above(held, owner).lazy.filter_map { held.variables[[_1, name]] }.first
    private_class_method :declared

    # Whether code of the class, of one below it, or of one above it still
    # names the variable where nothing declares it. A variable that no code
    # names any more lost nothing, and one that moved to another class with
    # its code has its type there.
    # @rbs held: Held
    # @rbs owner: String
    # @rbs name: String
    # @rbs places: Places
    #: (Held, String, String, Places) -> bool
    def self.still?(held, owner, name, places)
      places.variables.any? { |(one, called), _| called == name && (one == owner || above(held, one).include?(owner) || above(held, owner).include?(one)) && !declared(held, one, name) }
    end
    private_class_method :still?

    # Whether the slot repeats another place, which is listed or accepted
    # itself, or has a line by hand that this change writes: such a line
    # speaks for the copies too. Each way names the place that it repeats, by
    # its class and its slot: two places that only share a name say nothing
    # of each other.
    # @rbs key: key
    # @rbs slot: String?
    # @rbs from: String?
    # @rbs seen: Seen
    #: (key, String?, String?, Seen) -> bool
    def self.again?(key, slot, from, seen)
      owner, name = key
      old, places = seen.old, seen.places
      also = ->(other, at) { seen.fresh.include?(other) || seen.lost.fetch(other, []).any? { _1.first == at } }
      # Another name for the same method, on both sides.
      target = old.aliases[key]
      return true if target && seen.new.aliases[key] == target && also.call([owner, target], slot)

      # The reader that Ruby makes for a variable.
      variable = [owner, name.start_with?("self.") ? "self.@#{name.delete_prefix("self.")}" : "@#{name}"] #: key
      return true if slot.nil? && places.readers.include?(key) && !places.defs.key?(key) && (seen.gone.key?(variable) || seen.fresh.include?(variable))

      origins = from ? originals(owner, from, name, old, seen.pages) : [] #: Array[key]
      # A record's interface also holds what its class takes from a module.
      above(old, owner).drop(1).each { origins << [_1, name] } if old.recorded.include?(key) && !written?(key, places)
      # The class of CurrentAttributes answers what its one object does.
      current = name.start_with?("self.") && !places.defs.key?(key) && above(old, owner).include?("::ActiveSupport::CurrentAttributes")
      above(old, owner).each { origins << [_1, name.delete_prefix("self.")] } if current
      return true if origins.any? { also.call(_1, slot) }
      return false if [key, *origins].any? { written?(_1, places) }

      column?(key, slot, from || owner, seen, also)
    end
    private_class_method :again?

    # Whether the slot is one that Rails makes of a column or an association,
    # as `note_was`, `note=`, and `where(note:)` are for `note`, and another
    # place speaks for it: the reader, or, where the reader kept its type,
    # the first of these methods that lost one.
    # @rbs key: key
    # @rbs slot: String?
    # @rbs model: String
    # @rbs seen: Seen
    # @rbs also: ^(key, String?) -> bool
    #: (key, String?, String, Seen, ^(key, String?) -> bool) -> bool
    def self.column?(key, slot, model, seen, also)
      old = seen.old
      names = seen.generated.fetch(model, [])
      names += old.aliases.filter_map { |(one, other), called| other if one == model && names.include?(called) }
      if names.include?(key[1])
        # A model below another one in its table has the same columns.
        return above(old, model).drop(1).any? { |one| seen.generated.fetch(one, []).include?(key[1]) && also.call([one, key[1]], slot) }
      end

      made = names.find { |one| MADE.any? { |form| form.sub("%s", one) == key[1] } }
      [made, (slot if names.include?(slot))].compact.any? do |one|
        column = old.aliases.fetch([model, one], one)
        next true if also.call([model, column], nil)

        methods = MADE.map { |form| [model, form.sub("%s", column)] } #: Array[key]
        next true if methods.any? { seen.fresh.include?(_1) }

        first = methods.find { seen.lost.key?(_1) && !written?(_1, seen.places) }
        first && (first != key || seen.lost.fetch(first).first&.first != slot)
      end
    end
    private_class_method :column?

    # The methods that a copy beside a class may repeat.
    # @rbs owner: String
    # @rbs from: String
    # @rbs name: String
    # @rbs held: Held
    # @rbs pages: Hash[String, Array[String]]
    #: (String, String, String, Held, Hash[String, Array[String]]) -> Array[key]
    def self.originals(owner, from, name, held, pages)
      bare = name.delete_prefix("self.")
      # A relation answers the methods of the model's class.
      if owner.include?("::ActiveRecord_")
        line = [from] #: Array[String]
        while (one = held.supers[line.last.to_s]) && !line.include?(one)
          line << one
        end
        return line.flat_map { |one| [[one, "self.#{bare}"], *held.extended.fetch(one, []).flat_map { |mixed| above(held, mixed).map { [_1, bare] } }] }
      end

      # A helper's view stands for each page that has the helper.
      shown = page(from, pages) || [from]
      if owner.end_with?("::_View")
        having = held.mixed.keys.select { _1.start_with?(OWN) && above(held, _1).include?(from) }
        shown += having + having.flat_map { page(_1, pages) || [] }
      end
      shown.push(owner, *shown.map { "#{PAGES}#{_1.delete_prefix("::")}" }).uniq.flat_map { above(held, _1) }.uniq.reject { beside(_1, nil) }.map { [_1, bare] }
    end
    private_class_method :originals

    # @rbs key: key
    # @rbs places: Places
    #: (key, Places) -> bool
    def self.written?(key, places) = places.defs.key?(key) || places.spelled.key?(key)
    private_class_method :written?

    # The class and everything it has its methods from, nearest first.
    # @rbs held: Held
    # @rbs owner: String
    #: (Held, String) -> Array[String]
    def self.above(held, owner)
      found = [owner] #: Array[String]
      found.each { |one| [*held.mixed[one], *held.supers[one]].each { found << _1 unless found.include?(_1) } }
      found
    end
    private_class_method :above

    # The controllers and mailers whose pages the class stands for, nil for
    # a class that is no page.
    # @rbs owner: String
    # @rbs pages: Hash[String, Array[String]]
    #: (String, Hash[String, Array[String]]) -> Array[String]?
    def self.page(owner, pages)
      return nil unless owner.start_with?(OWN)

      owner.start_with?(PAGES) ? ["::#{owner.delete_prefix(PAGES)}"] : pages.fetch(owner, [])
    end
    private_class_method :page

    # The class of the app that sigfactory wrote this one beside, nil for a
    # class that stands for itself, as one that the app opens does whatever
    # its name is.
    # @rbs owner: String
    # @rbs places: Places?
    #: (String, Places?) -> String?
    def self.beside(owner, places)
      return nil if places&.classes&.key?(owner)
      return "::#{owner.delete_prefix(PAGES)}" if owner.start_with?(PAGES)

      owner.start_with?(OWN) ? owner : owner[/\A(.+)#{BESIDE}/o, 1]
    end
    private_class_method :beside

    # A lost place in one line: where it stands, and the type it had.
    # @rbs loss: Loss
    #: (Loss) -> String
    def self.said(loss)
      owner = loss.owner.delete_prefix("::")
      name = loss.name
      owner = "the pages of #{owner.delete_prefix("Sigfactory::Views::")}" if owner.start_with?("Sigfactory::Views::")
      owner = "pages of several controllers" if owner.start_with?("Sigfactory::Shared::")
      method = name && (name.start_with?("self.") ? "#{owner}.#{name.delete_prefix("self.")}" : "#{owner}##{name}")
      what = if method.nil? then "#{loss.slot} of #{owner}"
      elsif loss.slot then "the parameter #{loss.slot} of #{method}"
      else "the result of #{method}"
      end
      place = [loss.path, loss.line].compact.join(":")
      "#{"#{place}: " unless place.empty?}#{what} was `#{loss.type.gsub(/(?<![\w:])::(?=[A-Z_])/, "")}` and is untyped"
    end

    # The lines of RBS that give the lost places their earlier types, for a
    # signature file of the app's own, and the places that have none because
    # the earlier type names what sigfactory alone writes.
    # @rbs losses: Array[Loss]
    # @rbs sides: Array[Side] -- their signatures say how each class opens
    #: (Array[Loss], Array[Side]) -> String?
    def self.signature(losses, sides)
      heads = sides.map { held([_1.generated, _1.written]).heads }.reduce({}, :merge) #: Hash[String, String]
      parts = losses.select(&:repair).group_by(&:owner).map do |owner, group|
        lines = group.map { "  #{_1.repair}" }.uniq
        [heads.fetch(owner, "class #{owner}"), *lines, "end"].join("\n")
      end
      parts.empty? ? nil : "#{parts.join("\n\n")}\n"
    end

    # Whether the place has a type that a caller can use. `void` and `bot`
    # give no value, and `top` says as little as untyped does.
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.typed?(type) = !OpenType.untyped?(type) && NO_VALUE.none? { _1 === type }
    private_class_method :typed?

    # Each slot of a method that had a type in every overload and is untyped
    # in one now, with the type it had.
    # @rbs was: untyped
    # @rbs now: untyped
    #: (untyped, untyped) -> Array[[String?, untyped]]
    def self.slots(was, now)
      old = functions(was)
      new = functions(now)
      return [] if old.empty? || new.empty?

      lost = [] #: Array[[String?, untyped]]
      result = old.map(&:return_type)
      lost << [nil, joined(result)] if result.all? { typed?(_1) } && new.any? { OpenType.untyped?(_1.return_type) }
      before = old.map { parameters(_1) }
      after = new.map { parameters(_1) }
      names = before.flatten(1).filter_map { _1[1] }
      kept = after.flatten(1).filter_map { _1[1] }
      after.flatten(1).uniq(&:first).each do |at, name,|
        here = after.flat_map { |list| list.select { _1[0] == at } }
        next unless here.any? { OpenType.untyped?(_1[2]) }

        # A parameter goes by its name. One with a new name takes the place
        # of the one that stood there.
        there = before.flat_map { |list| list.select { name ? _1[1] == name : _1[0] == at } }
        there = before.flat_map { |list| list.select { |place, old_name,| place == at && !kept.include?(old_name) } } if there.empty? && !names.include?(name) && !at.start_with?(":")
        next if there.empty? || !there.all? { typed?(_1[2]) }

        lost << [name || at, joined(there.map(&:last))]
      end
      lost
    end
    private_class_method :slots

    # Each slot of a method that has a type in every overload.
    # @rbs member: untyped
    #: (untyped) -> Array[[String?, untyped]]
    def self.typed(member)
      functions = functions(member)
      return [] if functions.empty?

      slots = functions.map { |one| [[nil, one.return_type], *parameters(one).map { |at, name, type| [name || at, type] }] } #: Array[Array[[String?, untyped]]]
      slots.flatten(1).group_by(&:first).filter_map { |slot, all| [slot, joined(all.map(&:last))] if all.all? { typed?(_1.last) } }
    end
    private_class_method :typed

    # @rbs types: Array[untyped]
    #: (Array[untyped]) -> untyped
    def self.joined(types)
      types = types.uniq
      types.one? ? types.first : RBS::Types::Union.new(types:, location: nil)
    end
    private_class_method :joined

    # The overloads that a caller can fit.
    # @rbs member: untyped
    #: (untyped) -> Array[untyped]
    def self.functions(member) = overloads(member).map { _1.method_type.type }
    private_class_method :functions

    # @rbs member: untyped
    #: (untyped) -> Array[untyped]
    def self.overloads(member) = member.overloads.reject { _1.method_type.to_s.include?("::for_the_body_alone") }
    private_class_method :overloads

    # Each parameter with its place, its name, and its type: a number from
    # the left, `*`, `**`, or the keyword behind a colon.
    # @rbs function: untyped
    #: (untyped) -> Array[parameter]
    def self.parameters(function)
      return [] unless function.is_a?(RBS::Types::Function)

      found = [*function.required_positionals, *function.optional_positionals, *function.trailing_positionals].each_with_index.map { |param, at| [at.to_s, param.name&.to_s, param.type] } #: Array[parameter]
      function.rest_positionals&.then { found << ["*", _1.name&.to_s, _1.type] }
      function.required_keywords.merge(function.optional_keywords).each { |name, param| found << [":#{name}", name.to_s, param.type] }
      function.rest_keywords&.then { found << ["**", _1.name&.to_s, _1.type] }
      found
    end
    private_class_method :parameters

    # The signature of today with the earlier types in the lost places.
    # @rbs was: untyped
    # @rbs now: untyped
    # @rbs lost: Array[[String?, untyped]]
    #: (untyped, untyped, Array[[String?, untyped]]) -> String?
    def self.repaired(was, now, lost)
      return nil unless lost.all? { usable?(_2) }

      types = lost.to_h
      shapes = overloads(now).map do |overload|
        type = overload.method_type
        function = type.type
        # An overload with a variable of its own types the value by it.
        return nil unless function.is_a?(RBS::Types::Function) && type.type_params.empty? && was.overloads.all? { _1.method_type.type_params.empty? }

        # An overload that kept its type says it again.
        given = ->(param, place) { OpenType.untyped?(param.type) && types.key?(param.name&.to_s || place) ? RBS::Types::Function::Param.new(type: types.fetch(param.name&.to_s || place), name: param.name, location: nil) : param }
        at = -1
        positional = ->(params) { params.map { given.call(_1, (at += 1).to_s) } }
        keywords = ->(params) { params.to_h { |name, param| [name, OpenType.untyped?(param.type) && types.key?(name.to_s) ? RBS::Types::Function::Param.new(type: types.fetch(name.to_s), name: param.name, location: nil) : param] } }
        changed = RBS::Types::Function.new(
          required_positionals: positional.call(function.required_positionals),
          optional_positionals: positional.call(function.optional_positionals),
          rest_positionals: function.rest_positionals&.then { given.call(_1, "*") },
          trailing_positionals: positional.call(function.trailing_positionals),
          required_keywords: keywords.call(function.required_keywords),
          optional_keywords: keywords.call(function.optional_keywords),
          rest_keywords: function.rest_keywords&.then { given.call(_1, "**") },
          return_type: OpenType.untyped?(function.return_type) ? types.fetch(nil, function.return_type) : function.return_type
        )
        type.update(type: changed).to_s
      end
      "#{"private " if now.visibility == :private}def #{"self." if now.kind == :singleton}#{now.name}: #{shapes.join(" | ")}"
    end
    private_class_method :repaired

    # A name that sigfactory makes up for a run may mean nothing in the next.
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.usable?(type) = !type.to_s.include?("Sigfactory::") && type.free_variables.empty?
    private_class_method :usable?

    # @rbs name: String
    #: (String) -> String
    def self.absolute(name) = "::#{name.delete_prefix("::")}"
    private_class_method :absolute

    # What the signatures say. Where several groups give a place, the last
    # one counts.
    # @rbs groups: Array[Array[String]]
    # @rbs beside: Array[String] -- signatures that only say what a name in the others means
    #: (Array[Array[String]], ?Array[String]) -> Held
    def self.held(groups, beside = [])
      held = nothing
      records = nothing
      declarations(groups.flatten, beside).each { read(_1, "", held, records) }
      # The class itself goes first where both give the name.
      methods = records.methods.merge(held.methods)
      held = held.with(methods:, aliases: records.aliases.merge(held.aliases), recorded: records.methods.keys.to_set - held.methods.keys)
      held.aliases.each do |(owner, name), target|
        seen = [name]
        while (next_one = held.aliases[[owner, target]]) && !seen.include?(target)
          seen << target
          target = next_one
        end
        held.aliases[[owner, name]] = target
        # The method may be one of a class above.
        member = above(held, owner).lazy.filter_map { methods[[_1, target]] }.first
        methods[[owner, name]] = member.update(name: name.delete_prefix("self.").to_sym) if member
      end
      held
    end
    private_class_method :held

    #: () -> Held
    def self.nothing = Held.new(methods: {}, variables: {}, heads: {}, mixed: {}, extended: {}, supers: {}, aliases: {}, recorded: Set.new)
    private_class_method :nothing

    # The declarations with each name in full, as RBS reads it where it
    # stands, so a line means the same in another file.
    # @rbs texts: Array[String]
    # @rbs beside: Array[String]
    #: (Array[String], Array[String]) -> Array[untyped]
    def self.declarations(texts, beside)
      env = RBS::Environment.new
      known = 0
      apart = [] #: Array[untyped]
      (texts + beside).each_with_index do |text, at|
        buffer, directives, declarations = RBS::Parser.parse_signature(text)
        begin
          env.add_source(RBS::Source::RBS.new(buffer, directives, declarations))
          known += 1 if at < texts.size
        rescue RBS::DuplicatedDeclarationError
          # Another file gives one of its names too. RBS keeps such a source,
          # and would raise again. What it says still counts, as written.
          env.sources.pop
          apart.concat(declarations) if at < texts.size
        end
      rescue RBS::ParsingError
        # The run itself names a file that does not parse.
        next
      end
      env.resolve_type_names.each_rbs_source.first(known).flat_map(&:declarations) + apart
    end
    private_class_method :declarations

    # @rbs declaration: untyped
    # @rbs outer: String
    # @rbs held: Held
    # @rbs records: Held -- what the interfaces of the models' records say
    #: (untyped, String, Held, Held) -> void
    def self.read(declaration, outer, held, records)
      kind = case declaration
      when RBS::AST::Declarations::Class then "class"
      when RBS::AST::Declarations::Module then "module"
      when RBS::AST::Declarations::Interface then "interface"
      else return
      end
      named = declaration.name.to_s
      owner = named.start_with?("::") ? named : "#{outer}::#{named}"
      if kind == "interface"
        # A run makes up these names, and the next may give one to another.
        return if owner.start_with?(OWN)

        owner, held = owner.delete_suffix(RECORD), records if owner.end_with?(RECORD)
      else
        params = declaration.type_params
        held.heads[owner] = "#{kind} #{owner}#{"[#{params.join(", ")}]" unless params.empty?}"
        declaration.super_class&.then { held.supers[owner] = absolute(_1.name.to_s) } if declaration.is_a?(RBS::AST::Declarations::Class)
      end
      # An open `private` says the visibility of the members behind it.
      declaration.members.each do |member|
        case member
        when RBS::AST::Members::MethodDefinition
          held.methods[[owner, member.name.to_s]] = member if member.instance?
          held.methods[[owner, "self.#{member.name}"]] = member if member.singleton?
        when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrAccessor, RBS::AST::Members::AttrWriter
          front = "self." if member.kind == :singleton
          held.methods[[owner, "#{front}#{member.name}"]] = reader(member) unless member.is_a?(RBS::AST::Members::AttrWriter)
          variable = member.ivar_name
          held.variables[[owner, "#{front}#{variable || "@#{member.name}"}"]] = member.type unless variable == false
        when RBS::AST::Members::InstanceVariable
          held.variables[[owner, member.name.to_s]] = member.type
        when RBS::AST::Members::ClassInstanceVariable
          held.variables[[owner, "self.#{member.name}"]] = member.type
        when RBS::AST::Members::Alias
          front = "self." if member.singleton?
          held.aliases[[owner, "#{front}#{member.new_name}"]] = "#{front}#{member.old_name}"
        when RBS::AST::Members::Include, RBS::AST::Members::Prepend
          (held.mixed[owner] ||= []) << absolute(member.name.to_s)
        when RBS::AST::Members::Extend
          (held.extended[owner] ||= []) << absolute(member.name.to_s)
        else
          read(member, owner, held, records)
        end
      end
    end
    private_class_method :read

    # An attribute of a signature file as the method that reads it.
    # @rbs member: untyped
    #: (untyped) -> untyped
    def self.reader(member)
      type = RBS::MethodType.new(type_params: [], type: RBS::Types::Function.empty(member.type), block: nil, location: nil)
      overload = RBS::AST::Members::MethodDefinition::Overload.new(method_type: type, annotations: [])
      RBS::AST::Members::MethodDefinition.new(name: member.name, kind: member.kind, overloads: [overload], annotations: [], location: nil, comment: nil, overloading: false, visibility: member.visibility)
    end
    private_class_method :reader

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Places
    def self.places(texts)
      found = Places.new(defs: {}, spelled: {}, variables: {}, readers: Set.new, classes: {})
      texts.each do |path, text|
        walk(Trees.of(text).value, "", :object, path, found)
        # A delegate with a prefix spells no name that it makes.
        Outline.delegations(text, hooks: Workspace::HOOKS).each { |owner, name, *| found.spelled[[absolute(owner), name]] ||= [path, nil] }
      end
      PatchedSignatures.defs(texts).each { |key, one| found.defs[key] = [one.path, one.line] }
      found
    end
    private_class_method :places

    # @rbs node: Prism::Node
    # @rbs owner: String
    # @rbs within: within -- what self is there: the class in its body, its singleton class, the class in a method, or an object
    # @rbs path: String
    # @rbs found: Places
    # @rbs apart: bool -- whether a block stands around it that may run on another object, so a def there may be another's
    #: (Prism::Node, String, within, String, Places, ?apart: bool) -> void
    def self.walk(node, owner, within, path, found, apart: false)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = constant(node.constant_path, owner) or return
        found.classes[inner] ||= [path, node.location.start_line]
        node.body&.then { walk(_1, inner, :body, path, found) }
        return
      when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode
        # `Point = Struct.new(:x) do`
        inner = constant(node.is_a?(Prism::ConstantPathWriteNode) ? node.target : node, owner)
        value = node.value
        if inner && value.is_a?(Prism::CallNode)
          found.classes[inner] ||= [path, node.location.start_line]
          body = value.block
          return walk(body, inner, :body, path, found) if body.is_a?(Prism::BlockNode)
        end
      when Prism::SingletonClassNode
        node.body&.then { walk(_1, owner, :meta, path, found) } if node.expression.is_a?(Prism::SelfNode)
        return
      when Prism::DefNode
        own = node.receiver || within == :meta ? :class : :object #: within
        # Ruby gives a def at the top of a file to Object.
        (apart ? found.spelled : found.defs)[[owner.empty? ? "::Object" : owner, "#{"self." if own == :class}#{node.name}"]] ||= [path, node.location.start_line]
        # The variables of another object are none of this class's.
        node.compact_child_nodes.each { walk(_1, owner, own, path, found) } unless apart
        return
      when Prism::AliasMethodNode
        name = node.new_name
        found.spelled[[owner, "#{"self." if within == :meta}#{name.unescaped}"]] ||= [path, node.location.start_line] if name.is_a?(Prism::SymbolNode)
      when Prism::CallNode
        # `attr_reader :title`, `attribute :user`, `scope :open, -> { ... }`
        if (within == :body || within == :meta) && node.receiver.nil?
          (node.arguments&.arguments || []).each do |argument|
            next unless argument.is_a?(Prism::SymbolNode) || argument.is_a?(Prism::StringNode)

            ["", "self."].each { |front| found.spelled[[owner, "#{front}#{argument.unescaped}"]] ||= [path, argument.location.start_line] }
            found.readers << [owner, "#{"self." if within == :meta}#{argument.unescaped}"] if %i[attr attr_reader attr_accessor].include?(node.name)
          end
        end
        block = node.block
        if block.is_a?(Prism::BlockNode)
          [node.receiver, node.arguments].compact.each { walk(_1, owner, within, path, found, apart:) }
          own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          if own && node.name == :class_methods
            # A concern's block of these is its module ClassMethods.
            walk(block, "#{owner}::ClassMethods", :body, path, found, apart:)
          else
            walk(block, owner, within, path, found, apart: apart || !(own && %i[class_eval class_exec module_eval module_exec].include?(node.name)))
          end
          return
        end
      when Prism::SymbolNode, Prism::StringNode
        # `instance_variable_set(:@title, text)`
        name = node.unescaped
        found.variables[[owner, "#{"self." if within == :body || within == :class}#{name}"]] ||= [path, node.location.start_line] if name.valid_encoding? && name.match?(/\A@[A-Za-z_]\w*\z/)
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        found.variables[[owner, "#{"self." if within == :body || within == :class}#{node.name}"]] ||= [path, node.location.start_line]
      end
      node.compact_child_nodes.each { walk(_1, owner, within, path, found, apart:) }
    end
    private_class_method :walk

    # The full name of a class that a text opens or writes.
    # @rbs node: untyped
    # @rbs owner: String
    #: (untyped, String) -> String?
    def self.constant(node, owner)
      name = node.respond_to?(:full_name) ? node.full_name : node.name.to_s
      name.start_with?("::") ? name : "#{owner}::#{name}"
    rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError, Prism::ConstantPathNode::MissingNodesInConstantPathError
      nil
    end
    private_class_method :constant
  end
end
