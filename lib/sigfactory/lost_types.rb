# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "open_type"
require_relative "outline"
require_relative "patched_signatures"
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
    # call in its body spells, and its instance variables.
    Places = Data.define(
      :defs, #: Hash[key, place]
      :spelled, #: Hash[key, place]
      :variables, #: Hash[key, place]
      :classes #: Hash[String, place]
    )

    # The signatures of one side by place, how each class opens, and the
    # methods that only the interface of a record gives.
    Held = Data.define(
      :methods, #: Hash[key, untyped]
      :variables, #: Hash[key, untyped]
      :heads, #: Hash[String, String]
      :recorded #: Set[key]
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

    # The types that say nothing of a value a caller could use.
    NO_VALUE = [RBS::Types::Bases::Void, RBS::Types::Bases::Bottom, RBS::Types::Bases::Top].freeze #: Array[singleton(RBS::Types::Bases::Base)]

    # The places that lost their type, how many of the lost ones a person
    # left untyped in a signature file, which says that they know, and the
    # methods of libraries that have no type any more. Those are no places of
    # the app: sigfactory reads a library's method only where the code names
    # it, so one goes with the last call, and a place that needs it is listed.
    # @rbs before: Side
    # @rbs after: Side
    # @rbs untyped: Set[[String, String]]? -- the variables that the run left with no type, which its files leave out; nil where it decided none, and the texts say which ones are there
    # @rbs generated: Hash[String, Array[String]] -- the names that the app's tables give the classes of its models
    #: (before: Side, after: Side, ?untyped: Set[[String, String]]?, ?generated: Hash[String, Array[String]]) -> [Array[Loss], Integer, Array[Loss]]
    def self.between(before:, after:, untyped: Set.new, generated: {})
      old = held(before.generated + before.written)
      # A line that a person wrote is the type of its place, and sigfactory
      # leaves that place out of its own files.
      hand = held(after.written)
      new = held(after.generated)
      new = Held.new(methods: new.methods.merge(hand.methods), variables: new.variables.merge(hand.variables), heads: {}, recorded: Set.new)
      places = places(after.texts)
      accepted = 0
      losses = [] #: Array[Loss]
      old.variables.each do |key, type|
        next unless typed?(type)

        now = new.variables[key]
        # A variable that no code names any more lost nothing. One that a
        # class above declares now has its type there.
        next if now ? !OpenType.untyped?(now) : !(untyped ? untyped.include?(key) : places.variables.key?(key))

        if hand.variables.key?(key)
          accepted += 1
          next
        end
        path, line = places.variables[key] || places.classes[key[0]]
        losses << Loss.new(owner: key[0], name: nil, slot: key[1], type: type.to_s, path:, line:, repair: usable?(type) ? "#{key[1]}: #{type}" : nil)
      end
      # A page's variable is that of the controllers that render it.
      pages, losses = losses.partition { _1.owner.start_with?(OWN) }
      named = losses.to_set(&:slot)
      pages.each do |loss|
        next if named.include?(loss.slot)

        if loss.owner.start_with?(PAGES) ? hand.variables.key?(["::#{loss.owner.delete_prefix(PAGES)}", loss.slot.to_s]) : hand.variables.any? { |(_, name), _| name == loss.slot }
          accepted += 1
        else
          losses << loss.with(repair: nil)
        end
      end

      variables = losses.to_set { [_1.owner, _1.slot] }
      known = Set.new #: Set[key]
      agreed = Set.new #: Set[[String, String?, String]]
      libraries = [] #: Array[Loss]
      # A record's interface also holds the methods that its class takes from
      # a module. What is written again comes after what it repeats.
      taken = old.recorded.reject { |key| places.defs.key?(key) || places.spelled.key?(key) || generated.fetch(key[0], []).include?(key[1]) }.to_set
      old.methods.group_by { |key, _| beside(key[0]) ? 3 : (taken.include?(key) ? 2 : (column(key, generated) ? 1 : 0)) }.sort.flat_map(&:last).each do |key, was|
        now = new.methods[key] or next
        lost = slots(was, now)
        next if lost.empty?

        known << key
        owner, name = key
        if hand.methods.key?(key)
          accepted += lost.size
          lost.each { |slot, type| agreed << [name.delete_prefix("self."), slot, type.to_s] }
          next
        end
        # A reader says again what its variable lost.
        next if !places.defs.key?(key) && variables.include?([owner, name.start_with?("self.") ? "self.@#{name.delete_prefix("self.")}" : "@#{name}"])
        # So do `note_was`, `note=`, and `where(note:)` for the column `note`.
        from = beside(owner)
        model = from || owner
        next if column([model, name], generated)&.then { known.include?([model, _1]) }

        lost = lost.reject { |slot, _| slot && generated.fetch(model, []).include?(slot) && known.include?([model, slot]) }
        next if lost.empty?

        if from || taken.include?(key)
          bare = name.delete_prefix("self.")
          originals = from ? [[from, bare], [from, "self.#{bare}"]] : [] #: Array[key]
          if originals.any? { hand.methods.key?(_1) }
            accepted += lost.size if originals.none? { known.include?(_1) }
            next
          end
          lost = lost.reject { |slot, type| agreed.include?([bare, slot, type.to_s]) || losses.any? { |loss| loss.name&.delete_prefix("self.") == bare && loss.slot == slot } }
        end
        place = places.defs[key] || places.spelled[key] || places.classes[owner] || places.classes[from.to_s] #: place?
        found = lost.map { |slot, type| Loss.new(owner:, name:, slot:, type: type.to_s, path: place&.first, line: place&.last, repair: from ? nil : repaired(was, now, lost)) }
        (place || from ? losses : libraries).concat(found)
      end
      [losses, libraries].each { |list| list.sort_by! { [_1.path.to_s, _1.line || 0, _1.owner, _1.name.to_s, _1.slot.to_s] } }
      [losses, accepted, libraries]
    end

    # The class of the app that sigfactory wrote this one beside, nil for a
    # class that stands for itself.
    # @rbs owner: String
    #: (String) -> String?
    def self.beside(owner)
      return "::#{owner.delete_prefix(PAGES)}" if owner.start_with?(PAGES)

      owner.start_with?(OWN) ? owner : owner[/\A(.+)#{BESIDE}/o, 1]
    end
    private_class_method :beside

    # The column or the association that Rails made a method for, where it is
    # not the reader itself.
    # @rbs key: key
    # @rbs generated: Hash[String, Array[String]]
    #: (key, Hash[String, Array[String]]) -> String?
    def self.column(key, generated)
      names = generated.fetch(key[0], [])
      return nil if names.include?(key[1])

      names.select { key[1].match?(/(?:\A|_)#{Regexp.escape(_1)}(?:\z|[_?!=])/) }.max_by(&:size)
    end
    private_class_method :column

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
      heads = held(sides.flat_map { _1.generated + _1.written }).heads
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

    # @rbs texts: Array[String]
    #: (Array[String]) -> Held
    def self.held(texts)
      held = Held.new(methods: {}, variables: {}, heads: {}, recorded: Set.new)
      records = Held.new(methods: {}, variables: {}, heads: {}, recorded: Set.new)
      texts.each do |text|
        RBS::Parser.parse_signature(text).last.each { read(_1, "", held, records) }
      rescue RBS::ParsingError
        # The run itself names a file that does not parse.
        next
      end
      # The class itself goes first where both give the name.
      held.with(methods: records.methods.merge(held.methods), recorded: records.methods.keys.to_set - held.methods.keys)
    end
    private_class_method :held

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
      found = Places.new(defs: {}, spelled: {}, variables: {}, classes: {})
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
    #: (Prism::Node, String, within, String, Places) -> void
    def self.walk(node, owner, within, path, found)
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
        found.defs[[owner.empty? ? "::Object" : owner, "#{"self." if own == :class}#{node.name}"]] ||= [path, node.location.start_line]
        node.compact_child_nodes.each { walk(_1, owner, own, path, found) }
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
          end
        end
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        found.variables[[owner, "#{"self." if within == :body || within == :class}#{node.name}"]] ||= [path, node.location.start_line]
      end
      node.compact_child_nodes.each { walk(_1, owner, within, path, found) }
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
