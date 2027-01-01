# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "literal"
require_relative "outline"
require_relative "closed_world"
require_relative "doubts/confined_calls"
require_relative "held_lines"
require_relative "doubts/handed_modules"
require_relative "other_bodies"
require_relative "parameters"
require_relative "trees"

module Sigfactory
  # The calls that a definition of the texts may answer in place of the
  # method the checker names: a method of a library, or of Ruby's own, that
  # the project defines too (`class Array; def count`, a refinement, a
  # module prepended to String, a method given to one object), and any
  # method whose name a module has that code mixes in while it runs. Pure:
  # texts and the checker's calls in, the defs and lines that hold no
  # evidence out. It knows Prism and nothing of Steep, Rails, or files.
  #
  # The name alone decides, on any receiver. The object that a definition
  # lands on is often a local or a constant that no text gives a class, and
  # a rule that asks for the receiver would have to know every such object.
  class ReplacedCalls
    # The classes whose methods an object of a class made from nothing runs.
    # A class made so is an object of Class itself, every object holds Kernel,
    # and a struct Enumerable.
    EVERY_OBJECT = %w[Object BasicObject Struct Data Class Module Kernel Enumerable].freeze #: Array[String]

    # @rbs @library: ^(String) -> bool
    # @rbs @later: Set[String]?
    # @rbs @unseen: Set[String]?
    # @rbs @giving: Array[Redefined::Definition]
    # @rbs @mixed: Array[Redefined::Definition]
    # @rbs @computed: Array[Redefined::Definition]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @places: Hash[[Symbol, String], Array[Redefined::Definition]]
    # @rbs @held: HeldLines
    # @rbs @checked: bool
    # @rbs @unwritten: Array[[String, Integer, String]]
    # @rbs @by_name: bool
    # @rbs @made: Array[Redefined::Definition]
    # @rbs @around: Set[String]?
    # @rbs @modules: Hash[String, Array[[Integer, Integer]]]
    # @rbs @hierarchy: Receivers::Hierarchy
    # @rbs @spread: Array[[String, Integer]]
    # @rbs @passed: Array[[String, Integer, String]]
    # @rbs @bare: bool
    # @rbs @confined: Hash[String, ConfinedCalls]
    # @rbs @stops: Set[Symbol]
    # @rbs @behind: Set[String]
    # @rbs @inside: Hash[String, Set[String]]
    # @rbs @classes: Set[String]
    # @rbs @readers: Set[String]

    # What a call that the checker does not list reaches: a method of an
    # owner it does not name, which counts as a library's.
    UNNAMED = ["?"].freeze #: Array[String]

    # The checkers narrow a value by the answer of these, whichever class
    # gives it, so a definition on any class counts. They narrow by `==`,
    # `<`, and `<=` too, but keep in the union the class that a definition
    # of its own is on. A class below BasicObject has none of them, so its
    # method_missing gives the answer.
    BY_NAME = %w[is_a? kind_of? instance_of? nil? ! ===].freeze #: Array[String]

    # The methods of Ruby's own collections that give an Array.
    LISTING = %i[to_a map collect flat_map select filter reject sort sort_by uniq compact flatten split keys values chars bytes lines take drop reverse zip pluck ids].freeze #: Array[Symbol]

    # How the reason ends for a call that another method may answer.
    IN_PLACE = "in place of the method the checker reads" #: String

    # What a text in backticks calls on self. The checkers type the text
    # itself and name no method, so a definition on any class counts.
    COMMAND = "`" #: String

    # The last names of the modules whose methods may run on an object that
    # no class of the texts and no fact shows to hold them, or nil for any
    # module: one that code run after the boot mixes in, and one that is
    # given to an object, whenever that code runs. What such an object
    # answers a call on self with, its own class says.
    attr_reader :given #: Set[String]?

    # texts are all the texts that may run, checked those whose calls the
    # checker answers. library says of the name of a class or module
    # whether the signatures of a library declare it. booted is what the
    # booted app says, nil for a project that nothing boots: the files it
    # ran, the names of its classes, the last ones and the full ones, the load
    # hooks it ran, and what each class and module there mixes in, on itself
    # or not. stops
    # holds the names that some signature says never return, and readers the
    # methods that one says change nothing, as the checkers name them: a call
    # of either tells the checker more than its value. hidden holds the last
    # names of the modules that a string run as code may give to any class, nil
    # for any (Overrides#hidden), and mixed those that a text mixes in where no
    # outline says so (Overrides#mixins).
    # @rbs texts: Hash[String, String]
    # @rbs checked: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs library: ^(String) -> bool
    # @rbs booted: { ran: Set[String], held: Set[String], named: Set[String], hooks: Hash[String, String?], holds: Hash[String, Hash[bool, Array[String]]] }?
    # @rbs stops: Set[Symbol]
    # @rbs readers: Set[String]
    # @rbs hidden: Set[String]?
    # @rbs mixed: Set[String]
    #: (Hash[String, String], Hash[String, String], Receivers::Hierarchy, ^(String) -> bool, ?booted: { ran: Set[String], held: Set[String], named: Set[String], hooks: Hash[String, String?], holds: Hash[String, Hash[bool, Array[String]]] }?, ?stops: Set[Symbol], ?readers: Set[String], ?hidden: Set[String]?, ?mixed: Set[String]) -> void
    def initialize(texts, checked, hierarchy, library, booted: nil, stops: Set.new, readers: Set.new, hidden: Set.new, mixed: Set.new)
      @confined = {} #: Hash[String, ConfinedCalls]
      @stops = stops
      @readers = readers
      @library = library
      @hierarchy = hierarchy
      @places = {} #: Hash[[Symbol, String], Array[Redefined::Definition]]
      @unwritten = [] #: Array[[String, Integer, String]]
      @passed = [] #: Array[[String, Integer, String]]
      @spread = [] #: Array[[String, Integer]]
      @inside = OtherBodies.inside(texts.transform_values { Trees.of(_1).value })
      apart = made_classes(texts)
      @modules = {} #: Hash[String, Array[[Integer, Integer]]]
      @made, @definitions = Redefined.definitions(texts).partition { apart.include?([_1.path, _1.offset]) }
      @computed = @definitions.select { computed?(_1, texts) }
      spaces = texts.each_value.flat_map { Outline.of(_1) }
      handed = HandedModules.new(texts, spaces, library, ClosedWorld.boot(texts, {}, @definitions))
      any = handed.names && holding(handed.names, hierarchy)
      opened, own = spaces.map(&:name).partition { @library.(_1) }
      own = own.to_set { last(_1) } - opened.map { last(_1) }
      @giving = reaching(any, hierarchy.modules, own)
      # What the boot mixed in, the checker finds in the facts' ancestors.
      @later = booted ? handed(texts, hierarchy, booted[:ran], booted[:held], booted[:hooks]) : any
      @mixed = @definitions.select { |each| !each.names.nil? && (each.owners || []).any? { |owner| mixed?(each, owner, @later, hierarchy.modules) } }
      # A module that code gives to the texts' own class counts here too.
      later = booted ? @later : handed(texts, hierarchy, Set.new, opened.to_set { last(_1) }, {})
      handing = later && (later | on_objects(texts, spaces.to_set { last(_1.name) }, booted ? booted[:named] : Set.new))
      made = on_made_classes(texts)
      @given = handing && holding(handing | made, hierarchy)
      # The booted app shows a module that a text hands to a class it names
      # on that class already: that object is in sight.
      in_sight = booted && handing ? shown(texts, handing, booted[:holds]) : Set.new #: Set[String]
      # One that an initializer's class takes is on no list of the facts, so
      # a mixin that no outline holds is in sight only where no class of the
      # texts has the module beside what the text mixes it into.
      beside = hierarchy.mixins.flat_map { |name, each| @library.(name) ? [] : each.map { last(_1) } }.to_set
      alone = booted && mixed.any? ? shown(texts, mixed - beside, booted[:holds]) : Set.new #: Set[String]
      @unseen = handing && hidden && holding((handing - in_sight) | made | hidden | (mixed - alone), hierarchy)
      inside = in_made(texts, hierarchy)
      given = @given
      @around = given | inside if given && inside
      @bare = texts.each_value.any? { _1.match?(/\bBasicObject\b/) }
      @behind = @mixed.empty? ? Set.new : OtherBodies.behind(texts, alone: true)
      @classes = @behind.empty? ? Set.new : OtherBodies.classes(texts.transform_values { Trees.of(_1).value })
      @by_name = BY_NAME.any? { |name| place(name, []) || named(:made, name, @made).any? }

      roots = checked.transform_values { Trees.of(_1).value } #: Hash[String, Prism::Node]
      @checked = !roots.empty?
      @held = HeldLines.new(roots)
      roots.each { |path, root| scan(path, root) }
    end

    # The last names of the modules that code mixes in while the app runs,
    # nil for any module.
    #: () -> Set[String]?
    def mixed = @later

    # Whether an object whose class no text shows may hold the module named:
    # Integer holds Comparable, and any object a module that code gives it
    # while it runs. What such an object is, its known holders do not say.
    # library says that a library's signatures declare the module.
    # @rbs name: String
    # @rbs library: bool
    #: (String, bool) -> bool
    def held_unseen?(name, library)
      concern = name.delete_suffix("::ClassMethods")
      return library unless @hierarchy.modules.include?(name) || @hierarchy.modules.include?(concern)

      given = @unseen
      library || given.nil? || [name, concern].any? { given.include?(last(_1)) }
    end

    # Whether a definition of the texts may give an object one of the names.
    # @rbs names: Array[String]
    #: (Array[String]) -> bool
    def gives?(names) = @definitions.any? { |each| names.any? { |name| ClosedWorld.gives?(each, name) } }

    # Whether an object of the app may answer the name: a text may give it
    # one, by a name it computes too, or has a method_missing. One that
    # delegate_missing_to makes hands the name to an object that needs one of
    # these to answer it.
    # @rbs name: String
    #: (String) -> bool
    def answers?(name)
      gives?([name]) || @computed.any? || @definitions.any? { ClosedWorld.gives?(_1, "method_missing") && !_1.label.start_with?("delegate_missing_to") }
    end

    # Whether a definition of the texts may give the name, or a method_missing,
    # to an object of a library's class that was just made, as the Array that a
    # call gives is. A method of one object's own (`room.define_singleton_method
    # (:note)`) is on another object. What the boot mixed into the class, the
    # facts say, so a module counts here where code that runs later hands it out.
    # @rbs name: String
    #: (String) -> bool
    def on_library?(name)
      return true if @computed.any? { (_1.owners.nil? || _1.owners.empty?) && !own?(_1) }

      [name, "method_missing"].any? do |each|
        named(:library, each, @giving).any? { |found| !own?(found) && ((owners = found.owners || []).empty? || owners.any? { @library.(_1.delete_prefix("::")) }) } || !named(:mixed, each, @mixed).empty?
      end
    end

    # The defs that hold such a call, each with the reason, and the lines
    # whose values stand on one. A def is held whole, since the value of the
    # call may go on in a local (HeldLines).
    # Where the value goes nowhere (ConfinedCalls), the statement alone is.
    # below gives the calls that a class below their receiver's answers, each
    # with the place (OverriddenCalls), and wrong the calls whose signature is
    # not what Ruby gives, each with the reason (RubySignatures). kept gives the
    # names passed to a call that gives its receiver back (OverriddenCalls).
    # @rbs calls: Array[Parameters::Call]
    # @rbs below: Array[[String, Integer, String, String]]
    # @rbs wrong: Array[[String, Integer, String]]
    # @rbs kept: Set[[String, Integer, String]]
    #: (Array[Parameters::Call], ?below: Array[[String, Integer, String, String]], ?wrong: Array[[String, Integer, String]], ?kept: Set[[String, Integer, String]]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def affected(calls, below: [], wrong: [], kept: Set.new)
      reasons = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      return [reasons, lines] if !@checked && below.empty? && wrong.empty?

      # The checker narrows a value with no type as well, and says of that
      # call alone that it does not know the method.
      written = calls.filter_map { [_1.path, _1.line, _1.name, _1.reached] if _1.kind == "typed" || (@by_name && BY_NAME.include?(_1.name)) } #: Array[[String, Integer, String, Array[String]]]

      written.concat(written.uniq.flat_map { |path, line, name, reached| asked(name, reached).map { [path, line, _1, reached] } })
      unwritten = (@unwritten + (@passed - kept.to_a)).map { |path, line, name| [path, line, name, UNNAMED] } #: Array[[String, Integer, String, Array[String]]]
      found = below.dup
      (written.uniq + unwritten).each { |path, line, name, reached| (why = place(name, reached)) && found << [path, line, name, why] } unless @giving.empty? && @mixed.empty? && !@by_name && named(:any, COMMAND, @definitions).empty?
      @spread.empty? || (why = taken) && @spread.each { |path, line| found << [path, line, "to_a", why] }
      @made.empty? || written.uniq.each { |path, line, name, _| (made = held(path, line, name)) && found << [path, line, name, made] }
      listed = calls.group_by { |call| [call.path, call.line, call.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      confined, told = found.uniq.partition { |path, line, name, _| alone(path, line, name, listed) }
      confined.each { |path, line, name, _| alone(path, line, name, listed)&.each { |each| (each.from..each.to).each { lines << [path, _1] } } }
      told = told.map { |path, line, name, why| [path, line, "#{why} may answer `#{name}` on line #{line} #{IN_PLACE}"] } #: Array[[String, Integer, String]]
      (told + wrong).each do |path, line, why|
        @held.hold(path, line, lines).each { |from| reasons[[path, from]] ||= why }
      end
      [reasons, lines]
    end

    private

    # The statements that keep what the call gives (ConfinedCalls), or nil
    # where the other body may change a type on another line all the same: one
    # that the checker takes to change nothing, and one that is handed a list,
    # or anything else that holds values of a type, and may put another in.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs name: String
    # @rbs listed: Hash[[String, Integer, String], Array[Parameters::Call]]
    #: (String, Integer, String, Hash[[String, Integer, String], Array[Parameters::Call]]) -> Array[ConfinedCalls::Statement]?
    def alone(path, line, name, listed)
      return if listed.fetch([path, line, name], []).any? { telling?(_1) }

      found = @confined[path]&.statements(line, name) or return
      found if found.all? do |statement|
        statement.calls.all? do |lines, each|
          known = lines.flat_map { listed.fetch([path, _1, each], []) }
          !known.empty? && known.none? { holds_values?(_1) }
        end
      end
    end

    # Whether the checker may take more from a call than its value: that the
    # call changes nothing, which a signature says, or which sigfactory says
    # of a reader of the project's own.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def telling?(call)
      return true if call.reached.any? { @readers.include?(_1) }

      call.arguments.empty? && call.keywords.empty? && !call.name.end_with?("!") && call.reached.any? { |each| !@library.(each[/\A(?:::)?((?:[A-Z]\w*::)*_?[A-Z]\w*)[#.]/, 1].to_s) }
    end

    # A type with other types in it, as `::Array[::Integer]`, a tuple, a
    # record, or a proc, and one that a value of its own text stands for.
    HOLDING = /[\[{^"]/ #: Regexp

    # Whether a call is handed an object that holds values of a type that the
    # checker knows, or runs on one.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def holds_values?(call)
      return true if call.spread || (call.receiver.nil? && call.reached.any?(/\A(?:::)?(?:Array|Hash|Set|Enumerable)[#]/))

      [call.receiver_type, *call.arguments.map(&:last), *call.keywords.values].compact.any?(HOLDING)
    end

    # The methods that a method of Ruby's own calls for the values it gives:
    # every one of Enumerable goes through `each`, and so do those of a Set.
    # @rbs name: String
    # @rbs reached: Array[String]
    #: (String, Array[String]) -> Array[String]
    def asked(name, reached)
      asked = ASKED.fetch(name, []).dup #: Array[String]
      asked << "each" if name != "each" && reached.any? { _1.match?(/\A(?:::)?(?:Enumerable|Set)#/) }
      asked
    end

    # Those that take a list, or an object that says it is one, and those that
    # add with the `+` of the elements.
    ASKED = {
      "Array" => %w[to_ary to_a], "flatten" => %w[to_ary], "flatten!" => %w[to_ary], "flat_map" => %w[to_ary], "collect_concat" => %w[to_ary],
      "zip" => %w[to_ary each], "to_h" => %w[to_ary], "to_set" => %w[each], "sum" => %w[+]
    }.freeze #: Hash[String, Array[String]]

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # The last names of the modules that code mixes in on something other
    # than the class whose body the code stands in, with the modules that
    # those hold, or nil for any module.
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs ran: Set[String]
    # @rbs held: Set[String]
    # @rbs hooks: Hash[String, String?]
    #: (Hash[String, String], Receivers::Hierarchy, Set[String], Set[String], Hash[String, String?]) -> Set[String]?
    def handed(texts, hierarchy, ran, held, hooks)
      found = ClosedWorld.mixed_later(texts, ran:, held:, boot: ClosedWorld.boot(texts, hooks, @definitions)) or return
      holding(found, hierarchy)
    end

    # The last names of modules, with those of the modules that they hold, or
    # nil for any. A concern that includes a concern does not hold it: Active
    # Support puts both into the class later. So the texts say it too.
    # @rbs found: Set[String]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Set[String], Receivers::Hierarchy) -> Set[String]?
    def holding(found, hierarchy)
      names = found.to_a
      names.each do |name|
        written = @inside.fetch(name, []).to_a
        return if written.include?(OtherBodies::ANY)

        names.concat(written - names)
        hierarchy.mixins.each { |host, held_there| names.concat(held_there.map { last(_1) } - names) if last(host) == name }
      end
      names.to_set
    end

    # The last names of the modules that a text gives to an object by their
    # names, as `card.extend(MoneyHelper)` does. The boot may have run that
    # code, but the facts hold what a class or a module mixes in, and not
    # what one object does. A class that the facts name is no such object:
    # what the boot mixed into it stands there, and what later code does is
    # in mixed_later.
    # @rbs texts: Hash[String, String]
    # @rbs spaces: Set[String]
    # @rbs named: Set[String]
    #: (Hash[String, String], Set[String], Set[String]) -> Set[String]
    def on_objects(texts, spaces, named)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        next unless text.match?(/\b(?:extend|include|prepend)\b/)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && Outline::MIXERS.include?(node.name) && (receiver = node.receiver) && !receiver.is_a?(Prism::SelfNode)
          next if (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && (spaces.include?(last(receiver.slice)) || named.include?(receiver.slice.delete_prefix("::")))

          (node.arguments&.arguments || []).each { |each| found << last(each.slice) if each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode) }
        end
      end
      found
    end

    # Those of the modules that every mixer of the texts hands to a class or
    # module by its name, or to its singleton class, where the booted app
    # shows the module on it: `ActiveModel::Errors.singleton_class.prepend(
    # Blank)` in a file that the boot loaded, whether the facts name the file
    # or not. A name that two classes end with says neither.
    # @rbs texts: Hash[String, String]
    # @rbs names: Set[String]
    # @rbs holds: Hash[String, Hash[bool, Array[String]]]
    #: (Hash[String, String], Set[String], Hash[String, Hash[bool, Array[String]]]) -> Set[String]
    def shown(texts, names, holds)
      sites = Hash.new { |found, name| found[name] = [] } #: Hash[String, Array[bool]]
      written = texts.each_value.flat_map { Outline.constant_writes(_1).to_a }.to_set { _1.to_s } #: Set[String]
      texts.each_value do |text|
        next unless names.any? { text.include?(_1) } && text.match?(/\b(?:#{ClosedWorld::MIXERS.join("|")})\b/)

        pending = [[Trees.of(text).value, []]] #: Array[[Prism::Node, Array[String]?]]
        pending.each do |node, nesting|
          inner = nesting
          case node
          when Prism::ClassNode, Prism::ModuleNode then inner = nesting && [*nesting, node.constant_path.slice.delete_prefix("::")]
          when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode, Prism::SingletonClassNode then inner = nil
          when Prism::CallNode
            (ClosedWorld.handed_modules(node) || []).each do |each|
              name = each && last(each.slice)
              sites[name] << shown_on?(node, nesting, name, holds, written) if name && names.include?(name)
            end
          end
          pending.concat(node.compact_child_nodes.map { [_1, inner] })
        end
      end
      sites.select { |_, all| all.all? }.keys.to_set
    end

    # Whether the class or module that a call mixes a module into holds it.
    # nesting is that of the body whose statement the call is, or nil in a
    # def or a block, where self may be any.
    # @rbs call: Prism::CallNode
    # @rbs nesting: Array[String]?
    # @rbs name: String
    # @rbs holds: Hash[String, Hash[bool, Array[String]]]
    # @rbs written: Set[String]
    #: (Prism::CallNode, Array[String]?, String, Hash[String, Hash[bool, Array[String]]], Set[String]) -> bool
    def shown_on?(call, nesting, name, holds, written)
      return false unless Outline::MIXERS.include?(call.name)

      on = call.receiver
      singleton = call.name == :extend
      if on.is_a?(Prism::CallNode) && on.name == :singleton_class && on.arguments.nil? && !singleton
        on = on.receiver
        singleton = true
      end
      host = on.nil? || on.is_a?(Prism::SelfNode) ? nesting&.join("::") : (on.slice.delete_prefix("::") if on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode))
      return false if host.to_s.empty? || written.include?(last(host.to_s))

      hosts = holds.keys.select { |each| each == host || each.end_with?("::#{host}") }
      hosts.size == 1 && hosts.all? { |each| holds.dig(each, singleton)&.any? { last(_1) == name } }
    end

    # The last names of the modules whose methods a text gives to objects that
    # may answer a name with what no def of their class shows: those of a
    # class below one that a call makes (`Struct.new(:to_s)`) or below a
    # delegator, those a refinement imports, and a module that takes its own
    # methods as module functions, beside what it defines on itself.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def on_made_classes(texts)
      found = Set.new #: Set[String]
      mixed = {} #: Hash[String, Set[String]]
      parents = {} #: Hash[String, Set[String]]
      made = DELEGATORS.dup #: Array[String]
      texts.each_value do |text|
        next unless text.match?(MADE)

        queue = [[Trees.of(text).value, nil]] #: Array[[Prism::Node, String?]]
        queue.each do |node, inside|
          case node
          when Prism::ClassNode
            inside = last(node.constant_path.slice)
            above = node.superclass
            if above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode) then (parents[inside] ||= Set.new) << last(above.slice)
            elsif above then made << inside
            end
          when Prism::ModuleNode then inside = last(node.constant_path.slice)
          when Prism::ConstantWriteNode then made << node.name.to_s if node.value.is_a?(Prism::CallNode)
          when Prism::CallNode
            names = (node.arguments&.arguments || []).filter_map { last(_1.slice) if _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
            on = node.receiver
            on = nil if on.is_a?(Prism::SelfNode)
            host = on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode) ? last(on.slice) : (inside if on.nil?)
            found.merge(names) if node.name == :import_methods
            (mixed[host] ||= Set.new).merge(names) if host && Outline::MIXERS.include?(node.name)
            found << host if host && (node.name == :module_function || Outline.literal_name(node.arguments&.arguments&.first) == "module_function")
          end
          queue.concat(node.compact_child_nodes.map { [_1, inside] })
        end
      end
      made.each { |name| made.concat(parents.filter_map { |below, above| below if above.include?(name) } - made) }
      made.each { |name| found.merge(mixed.fetch(name, Set.new)) }
      found
    end

    # The classes whose objects hand a call to another object.
    DELEGATORS = %w[Delegator SimpleDelegator].freeze #: Array[String]

    # A text that may write such a class, or a class below it.
    MADE = /\bclass\b[^\n]*<|\b(?:import_methods|module_function)\b|\b[A-Z]\w*\s*=/ #: Regexp

    # A module's own singleton methods stay with the module, and what a
    # concern's ClassMethods holds goes where the concern does.
    # @rbs definition: Redefined::Definition
    # @rbs owner: String
    # @rbs handed: Set[String]?
    # @rbs modules: Set[String]
    #: (Redefined::Definition, String, Set[String]?, Set[String]) -> bool
    def mixed?(definition, owner, handed, modules)
      return false if definition.singleton == true
      return modules.include?(owner.delete_prefix("::")) unless handed

      concern, _, name = owner.rpartition("::")
      handed.include?(name) || (name == "ClassMethods" && handed.include?(last(concern)))
    end

    # The places of the defs that stand in the block of a call that makes a
    # class from nothing, such as `Point = Struct.new(:x) do`: Redefined
    # gives them no owner, and their class is no library's. They answer the
    # calls that a module makes on self where the class holds the module.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[[String, Integer]]
    def made_classes(texts)
      found = Set.new #: Set[[String, Integer]]
      texts.each do |path, text|
        next unless text.match?(/\b(?:Struct|Class)\.new\b|\bData\.define\b/)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && (block = node.block).is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode)
          next unless %w[Struct.new Data.define].include?("#{node.receiver&.slice}.#{node.name}") || (node.receiver&.slice == "Class" && node.name == :new && node.arguments.nil?)

          body.body.each { |each| found << [path, each.location.start_offset] if each.is_a?(Prism::DefNode) && (each.receiver.nil? || each.receiver.is_a?(Prism::SelfNode)) }
        end
      end
      found
    end

    # The last names of the modules that a class made so holds, in its block
    # or by its name, as `class Point` that is opened again or a class below
    # it does, or nil for any module.
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Hash[String, String], Receivers::Hierarchy) -> Set[String]?
    def in_made(texts, hierarchy)
      return Set.new if @made.empty?

      above = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[String, Set[String]]
      names = [] #: Array[String]
      found = Set.new #: Set[String]
      texts.each_value do |text|
        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::CallNode
            next unless made?(node) && (block = node.block)

            inner = [block] #: Array[Prism::Node]
            inner.each do |each|
              inner.concat(each.compact_child_nodes)
              next unless each.is_a?(Prism::CallNode) && Outline::MIXERS.include?(each.name)

              (each.arguments&.arguments || []).each { |arg| arg.is_a?(Prism::ConstantReadNode) || arg.is_a?(Prism::ConstantPathNode) ? found << last(arg.slice) : (return nil) }
            end
          when Prism::ConstantWriteNode then names << node.name.to_s if made?(node.value)
          when Prism::ConstantPathWriteNode then names << last(node.target.slice) if made?(node.value)
          when Prism::ClassNode
            up = node.superclass or next
            made?(up) ? names << last(node.constant_path.slice) : above[last(up.slice)] << last(node.constant_path.slice)
          end
        end
      end
      names.each { |name| names.concat(above.fetch(name, Set.new).to_a - names) }
      hierarchy.mixins.each { |host, held| found.merge(held.map { last(_1) }) if names.include?(last(host)) }
      holding(found, hierarchy)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def made?(node) = node.is_a?(Prism::CallNode) && %i[new define].include?(node.name) && %w[Struct Data Class].include?(node.receiver&.slice.to_s.delete_prefix("::"))

    # The definitions that may land on an object of a library's class: one
    # on such a class, one on an object that the text does not name the
    # class of, and one of a module that some code hands to a mixer on
    # anything but a class of the project's own, in its body.
    #
    # A definition of a name the text does not give counts only on a
    # library's class or on one object. PlainShadows asks about the others,
    # and a module that a prepend names answers with its own defs.
    # @rbs handed: Set[String]?
    # @rbs modules: Set[String]
    # @rbs own: Set[String]
    #: (Set[String]?, Set[String], Set[String]) -> Array[Redefined::Definition]
    def reaching(handed, modules, own)
      @definitions.select do |definition|
        owners = definition.owners || []
        next !definition.names.nil? || definition.label.start_with?("define_singleton_method") if owners.empty?

        added = definition.label[/\Aprepend of (\S+)\z/, 1] if definition.names.nil?
        owners.any? do |owner|
          name = owner.delete_prefix("::")
          next added.nil? || !own.include?(last(added)) if @library.(name)

          !definition.names.nil? && mixed?(definition, owner, handed, modules)
        end
      end
    end

    # The calls of a file that Ruby makes with no call written there, which
    # the checker does not list.
    # @rbs path: String
    # @rbs tree: Prism::Node
    #: (String, Prism::Node) -> void
    def scan(path, tree)
      @confined[path] = ConfinedCalls.new(tree, @stops)
      around = @around
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        line = node.location.start_line
        case node
        when Prism::ModuleNode then (@modules[path] ||= []) << [line, node.location.end_line] if around.nil? || [*EVERY_OBJECT, *around].include?(last(node.constant_path.slice))
        when Prism::ClassNode then (@modules[path] ||= []) << [line, node.location.end_line] if EVERY_OBJECT.include?(last(node.constant_path.slice))
        when Prism::ProgramNode
          # Ruby makes a def at the top of a file a method of Object.
          node.statements.body.each { |each| (@modules[path] ||= []) << [each.location.start_line, each.location.end_line] if each.is_a?(Prism::DefNode) }
        when Prism::ArrayNode
          node.elements.each { |each| @spread << [path, each.location.start_line] if each.is_a?(Prism::SplatNode) && !listed?(each.expression) }
        when Prism::SplatNode then @unwritten << [path, line, "to_a"]
        when Prism::MultiWriteNode then @unwritten << [path, line, "to_ary"]
        when Prism::ForNode then @unwritten << [path, line, "each"]
        when Prism::XStringNode, Prism::InterpolatedXStringNode then @unwritten << [path, line, COMMAND]
        when Prism::WhenNode, Prism::InNode, Prism::MatchRequiredNode, Prism::MatchPredicateNode, Prism::RescueNode
          @unwritten << [path, line, "==="]
        when Prism::BlockArgumentNode
          symbol = node.expression
          @passed << [path, symbol&.location&.start_line || line, symbol.is_a?(Prism::SymbolNode) ? Literal.symbol(symbol.unescaped).to_s : "to_proc"]
        when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode,
             Prism::GlobalVariableOperatorWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantPathOperatorWriteNode,
             Prism::IndexOperatorWriteNode, Prism::CallOperatorWriteNode
          @unwritten << [path, line, node.binary_operator.to_s]
        end
      end
    end

    # The place that may give the name a body ahead of the methods the
    # checker names ("::Array#count", "::Time.now"), or nil.
    # @rbs name: String
    # @rbs reached: Array[String]
    #: (String, Array[String]) -> String?
    def place(name, reached)
      owners = reached.map { _1[/\A(?:::)?((?:[A-Z]\w*::)*_?[A-Z]\w*)[#.]/, 1] }
      found = named(:any, name, @definitions).first || (@bare && named(:any, "method_missing", @definitions).first) || nil if BY_NAME.include?(name) || name == COMMAND
      # An interface has no object of its own, and the ones the checker
      # names are mostly sigfactory's, so it is no library's.
      found ||= named(:library, name, @giving).first if owners.any? { |owner| owner.nil? || @library.(owner) }
      # A module's own method that the checker names is the one that answers,
      # and one of a class stands ahead of what a script mixes into Object.
      below = owners.all? { |owner| @classes.include?(owner) }
      found ||= named(:mixed, name, @mixed).find do |each|
        owners.any? { |owner| (each.owners || []).none? { _1.delete_prefix("::") == owner } } && !(below && (each.owners || []).all? { @behind.include?(last(_1)) })
      end
      found && "#{found.label} at #{found.path}:#{found.line}"
    end

    # Whether the definition is on one object alone.
    # @rbs definition: Redefined::Definition
    #: (Redefined::Definition) -> bool
    def own?(definition) = definition.singleton == true || definition.label.start_with?("define_singleton_method")

    # Whether the definition gives a name that the text computes to an object
    # of the class it names, or of one that the text does not say
    # (`kind.define_method(name)`). A module that a prepend names answers with
    # its own defs, a send by a computed name on a value is read as the call it
    # mostly is, and a class_eval with no receiver runs on a class that holds
    # the module it stands in, which no value of Ruby's own is of.
    # @rbs definition: Redefined::Definition
    # @rbs texts: Hash[String, String]
    #: (Redefined::Definition, Hash[String, String]) -> bool
    def computed?(definition, texts)
      return false if !definition.names.nil? || definition.label.start_with?("prepend") || Redefined::READ_APART.include?(definition.label)
      return true unless definition.owners.nil? || definition.owners.empty?

      !definition.label.end_with?(" of a computed name") && !texts.fetch(definition.path).byteslice(definition.offset, 12).to_s.scrub.match?(/\A(?:class|module)_eval\b/)
    end

    # Whether what a `*` in a list stands before is a list by its own text.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def listed?(node)
      case node
      when Prism::ArrayNode, Prism::HashNode, Prism::RangeNode, Prism::StringNode, Prism::SymbolNode, Prism::NilNode then true
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? && listed?(body.body.first)
      when Prism::CallNode then !node.receiver.nil? && LISTING.include?(node.name)
      else false
      end
    end

    # The place that gives some object a to_a which no signature of its class
    # says, or nil. `[*box]` asks the object for it, and the checkers take the
    # object itself for the element where its class has none. They see a def, an
    # alias, and a module of the texts, and not what a definer, a delegator, or
    # a method_missing answers.
    #: () -> String?
    def taken
      found = @definitions.find { |each| !each.def && each.label != "alias" && ClosedWorld.hits?(each, "to_a") } || named(:any, "method_missing", @definitions).first
      found && "#{found.label} at #{found.path}:#{found.line}"
    end

    # The place in a class made from nothing that may answer the call, where
    # the class may hold the module that the call stands in, or stands below
    # the class that it does.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs name: String
    #: (String, Integer, String) -> String?
    def held(path, line, name)
      found = named(:made, name, @made).first or return
      return unless BY_NAME.include?(name) || @modules.fetch(path, []).any? { |from, to| line.between?(from, to) }

      "#{found.label} at #{found.path}:#{found.line}"
    end

    # @rbs kind: Symbol
    # @rbs name: String
    # @rbs among: Array[Redefined::Definition]
    #: (Symbol, String, Array[Redefined::Definition]) -> Array[Redefined::Definition]
    def named(kind, name, among)
      key = [kind, name] #: [Symbol, String]
      @places.fetch(key) { @places[key] = among.select { ClosedWorld.gives?(_1, name) || (kind == :library && _1.names.nil?) } }
    end
  end
end
