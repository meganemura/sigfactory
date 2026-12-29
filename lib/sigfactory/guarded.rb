# frozen_string_literal: true
# rbs_inline: enabled

require_relative "literal"
require "prism"
require "set"
require_relative "facts"
require_relative "assigned"
require_relative "away_modules"
require_relative "closed_world"
require_relative "doubts/foreign_defs"
require_relative "doubts/frame_writes"
require_relative "held_blocks"
require_relative "helper_self"
require_relative "results"
require_relative "names/ruby_calls"
require_relative "kin_defs"
require_relative "outside_writes"
require_relative "trees"

module Sigfactory
  # Finds where every read in a def sees the same write or excludes nil.
  # The class keeps its type across all methods.
  #
  # The checker never narrows an instance variable: after
  # `return unless @user` it still reads `@user` as `User | nil`, and so it
  # does in an action that a before_action guards. A type with nil would
  # then flag every guarded read. A `@type ivar` note in the def tells the
  # checker the type in that def; the note holds for the whole def, so a
  # type must hold at every read, including reads in the parameters.
  #
  # A read is guarded when, on every path to it, a test of the variable
  # has excluded nil (`@x.nil?`, `!@x`, `@x.blank?` and their opposites in
  # an if, unless, `and`, or `or`) with no write of the variable and no
  # call on self that can write it since. A def starts guarded when it is
  # an action and every before_action that each controller runs for it
  # with a method ends guarded on each path that reaches the action, at
  # least one without a condition, no around_action can write the variable,
  # and no call on self runs the action where the variable is not guarded;
  # or when it is a before_action itself, which no other code names, and the
  # callbacks that run ahead of it for each of its actions leave the variable
  # guarded in the same way;
  # or when it is private or protected,
  # or public with every call the caller can see (seen), no symbol names
  # it, and the class calls it only where the variable is guarded. A
  # write starts a guard only where the checker typed its value without
  # nil (written): another value can be nil. A read that
  # only tests the variable (`nil?`, `!`, `&.`, a condition) is fine
  # either way and needs no guard.
  #
  # It is pure: the app's Ruby texts, the facts' controllers, and the
  # types of the variables in; the notes out. It knows Prism, and nothing
  # of Steep or files.
  module Guarded
    # A note for the checker: at the end of a line of a def, the variable
    # of the class and its type without nil.
    Note = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String
      :name, #: String
      :type #: String
    )

    # The calls on a variable that nil answers too, so a read that makes
    # one needs no guard.
    TESTS = %i[nil? blank? present? presence ! is_a? instance_of? kind_of? respond_to?].to_set.freeze #: Set[Symbol]

    # A test that is true when the variable holds no value.
    EMPTY = %i[nil? blank?].to_set.freeze #: Set[Symbol]

    # A test that is true when the variable holds a value.
    HELD = %i[present? presence].to_set.freeze #: Set[Symbol]

    # Calls on self that reach a method by the name in their first argument.
    BY_NAME = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS].to_set.freeze #: Set[Symbol]

    # The notes for the variables, each given as its owner, its name with
    # the @, and the type of it the signatures write. taken holds, by
    # path, the lines that have a note already. seen holds the public
    # methods, by owner and name, that no call the caller cannot see may
    # reach: each call of one is a call on self that the walk reads.
    # truths holds the calls with no receiver, by path, line, column, and
    # name, whose value is never nil or false, so `render(:new) and return`
    # always returns. others holds the app's files with code that files
    # leaves out, such as an initializer, which may define the call again.
    # written holds the writes, by path, line, and name, whose value the
    # checker typed without nil. writes holds the values themselves, so
    # a def can exclude types written only in another action. replaced
    # holds the calls that end a request which a file of the app, checked or
    # not, may define again. built holds the variables, by owner and name,
    # that every object `new` makes holds with a value from the start: each
    # def that reads one gets a note.
    # @rbs files: Hash[String, String]
    # @rbs controllers: Array[Facts::Controller]
    # @rbs variables: Array[[String, String, String]]
    # @rbs writes: Array[Results::Assignment]
    # @rbs taken: Hash[String, Set[Integer]]
    # @rbs seen: Set[[String, Symbol]]
    # @rbs written: Set[[String, Integer, String]]
    # @rbs truths: Set[[String, Integer, Integer, String]]
    # @rbs others: Hash[String, String]
    # @rbs replaced: Set[Symbol]?
    # @rbs built: Set[[String, String]]
    # @rbs typing: bool -- whether types will stand on the notes, so that a write by other code between a guard and a read counts
    # @rbs replaceable: Set[[String, Integer]] -- the defs that other code may put another in the place of, by path and line
    # @rbs made: ^(String, Symbol) -> bool -- whether a controller, or a class below it, may get a method of the name in another way than by a def
    # @rbs published: bool -- whether code that the texts do not show calls the public methods
    # @rbs ways_known: (^(String, Symbol, String) -> bool)? -- whether nothing runs a controller's def of the name but what the booted app and the controller's own defs show (WrittenFirst), for a variable; nil where nobody can say
    # @rbs pages: (^(String, String) -> Hash[String, Array[ViewVariables::Page]?])? -- the places that render each template of a view that reads a variable (ViewVariables::Decision#pages)
    # @rbs above: ^(String, String) -> bool -- whether a library answers the method on the controller, under the def of the app; true for each where nobody can say
    # @rbs raising: ^(String) -> bool -- whether a call of the name on nil raises, whatever runs
    # @rbs sets: Hash[[Integer, Array[String]], Array[String]] -- the variables that a call of instance_variable_set by a computed name writes (ClassNamed), by its offset and the lines of its text
    # @rbs hosts: Set[String]? -- the last names of the controllers and of every class above them (ForeignDefs), nil where one is not known
    # @rbs framed: (^() -> FrameWrites::Place?)? -- where code may write the locals of a frame by their names, asked only when a guard stands on a local
    # @rbs loaded: Hash[String, Hash[String, String]]? -- takes, by the path of a template, the variables that hold a record that a query loaded wherever it renders, though another page of the controller gets a new one, each with its class
    # @rbs roomless: Array[Note]? -- takes the note, on the line of the def, for each def that holds a value and has no room to say so, as one of one line
    #: (Hash[String, String], Array[Facts::Controller], Array[[String, String, String]], ?taken: Hash[String, Set[Integer]], ?seen: Set[[String, Symbol]], ?written: Set[[String, Integer, String]], ?writes: Array[Results::Assignment], ?truths: Set[[String, Integer, Integer, String]], ?others: Hash[String, String], ?replaced: Set[Symbol]?, ?built: Set[[String, String]], ?typing: bool, ?replaceable: Set[[String, Integer]], ?made: ^(String, Symbol) -> bool, ?published: bool, ?ways_known: (^(String, Symbol, String) -> bool)?, ?pages: (^(String, String) -> Hash[String, Array[ViewVariables::Page]?])?, ?above: ^(String, String) -> bool, ?raising: ^(String) -> bool, ?sets: Hash[[Integer, Array[String]], Array[String]], ?hosts: Set[String]?, ?framed: (^() -> FrameWrites::Place?)?, ?roomless: Array[Note]?, ?loaded: Hash[String, Hash[String, String]]?) -> Array[Note]
    def self.notes(files, controllers, variables, taken: {}, seen: Set.new, written: Set.new, writes: [], truths: Set.new, others: {}, replaced: nil, built: Set.new, typing: false, replaceable: Set.new, made: ->(_, _) { false }, published: false, ways_known: nil, pages: nil, above: ->(_, _) { true }, raising: ->(_) { false }, sets: {}, hosts: nil, framed: nil, roomless: nil, loaded: nil)
      code = Assigned::Code.new(files, replaced:)
      outside = OutsideWrites.new(code, files, others, controllers.to_set(&:name), written, published:) if typing
      kin = KinDefs.new([*files.values, *Assigned.run(others).values]) if typing
      truths = library_only(truths, files, others)
      modules = module_defs(files)
      strays = strays(files, others, code, modules, controllers, hosts)
      unwalked = unwalked(files, others)
      # What can run a def of a controller, for an owner whose objects are all
      # controllers.
      running = controllers.empty? ? unwalked : unwalked(files, others, controllers:)
      named = controllers.to_set(&:name)
      callbacks = controllers.empty? ? Set.new : callback_names([*files.values, *others.values]) #: Set[Symbol]
      by_name = named_frames(files, framed || -> { FrameWrites.anywhere(others.merge(files)) })
      used = taken.transform_values(&:dup)
      groups = writes.group_by { [_1.owner.to_s, _1.name] }
      blocks = HeldBlocks.new([*files.values, *Assigned.run(others).values])
      after = [*files.values, *others.values].any? { _1.match?(AFTER) }
      asked = pages ? Rendered.new(variables, pages) : nil
      nameless = typing ? nil : nameless([*files.values, *others.values])
      notes = variables.sort.flat_map do |owner, name, type|
        held = held(type)
        next [] unless code.classes.key?(owner)
        # A type needs more than a finding does. An action also runs by an
        # alias, by rescue_from, and after a callback was taken away, and
        # the booted app shows none of these, so a type stands on one only
        # where the caller says that no other way leads to it. Objects of a
        # class that is no controller have no callbacks to go by.
        family = code.family(owner)
        next [] if typing && family.any? { named.include?(_1) } && (ways_known.nil? || !family.all? { named.include?(_1) })

        ways = family.all? { named.include?(_1) } ? running : unwalked
        ways |= unread(code, kin, owner) if kin
        walk = Walk.new(code, modules, controllers, owner, name.to_sym, seen:, written:, truths:, unwalked: ways, callbacks:, blocks:, outside:, replaceable: typing ? replaceable : Set.new, made: typing ? made : ->(_, _) { false }, kin:, ways_known: (ways_known if typing && family.any? { named.include?(_1) }), after:, strays:, sets:, by_name:, nameless:)
        asked&.ask(name, family) { |page| walk.rendered?(page, raising) && !walk.cleared?(page.controller, strays, above) }
        asked&.load(name, family) { |page| walk.page_type(page, groups.fetch([owner, name], [])) if walk.rendered?(page, raising) && !walk.cleared?(page.controller, strays, above) } if loaded
        choices = walk.narrower(type, groups.fetch([owner, name], [])).to_h
        walk.guarded.each { |found| choices[found] ||= held } if held
        walk.reading.each { |found| choices[found] ||= held } if held && built.include?([owner, name])
        choices.filter_map do |found, chosen|
          place = place(found, files.fetch(found.path, ""), used[found.path] ||= Set.new)
          if place.nil?
            roomless << Note.new(path: found.path, line: found.node.location.start_line, owner: owner, name: name, type: chosen) if roomless && held && !Results.arms(chosen).include?("nil")
            next
          end
          Note.new(path: found.path, line: place, owner: owner, name: name, type: chosen)
        end
      end
      loaded&.replace(asked.loaded) if asked
      notes + (asked&.notes || [])
    end

    # What gives, for a path, the first lines of the defs whose locals code
    # may write by their names. It reads the texts when it is first asked.
    # @rbs files: Hash[String, String]
    # @rbs framed: ^() -> FrameWrites::Place?
    #: (Hash[String, String], ^() -> FrameWrites::Place?) -> ^(String) -> Array[Integer]
    def self.named_frames(files, framed)
      asked = [] #: Array[FrameWrites::Place?]
      kept = {} #: Hash[String, Array[Integer]]
      lambda do |path|
        asked << framed.call if asked.empty?
        text = files.fetch(path, "")
        kept[path] ||= FrameWrites.scan(text, asked.first, GivenNames.names_in(path, text)).defs.keys
      end
    end

    # The variables that a template reads and that may hold nil, with what the
    # walks of the controllers say of each place that renders it. A controller
    # hands its variables to the view as it renders, so a template reads a
    # value where each such place is guarded. A note names the template, and
    # its line only tells the template's variables apart.
    class Rendered
      Asked = Data.define(
        :path, #: String
        :view, #: String
        :name, #: String
        :type, #: String
        :places #: Array[ViewVariables::Page]
      )

      # @rbs @asked: Array[Asked]
      # @rbs @said: Hash[[String, ViewVariables::Page], bool]
      # @rbs @new: Array[Asked]
      # @rbs @types: Hash[[String, ViewVariables::Page], Array[String?]]

      #: (Array[[String, String, String]], ^(String, String) -> Hash[String, Array[ViewVariables::Page]?]) -> void
      def initialize(variables, pages)
        @said = {}
        @types = {}
        @new = variables.sort.flat_map do |view, name, type|
          next [] unless view.match?(ViewVariables::OWNERS) && type.include?("::_Unsaved")

          pages.call(view, name).filter_map { |path, places| Asked.new(path:, view:, name:, type:, places:) if places }
        end
        @asked = variables.sort.flat_map do |view, name, type|
          # The template tests the value itself, which a false would not pass.
          next [] unless view.match?(ViewVariables::OWNERS) && !Results.arms(type).intersect?(%w[bool false untyped])

          held = Guarded.held(type) or next []
          pages.call(view, name).filter_map { |path, places| Asked.new(path:, view:, name:, type: held, places:) if places }
        end
      end

      # Asks the walk of a variable about the places in its controllers. Two
      # classes of one line may each hold a row of the name, and all have to
      # agree.
      #: (String, Array[String]) { (ViewVariables::Page) -> bool } -> void
      def ask(name, family)
        @asked.select { _1.name == name }.flat_map(&:places).uniq.each do |page|
          next unless family.include?(page.controller)

          key = [name, page] #: [String, ViewVariables::Page]
          @said[key] = @said.fetch(key, true) && yield(page)
        end
      end

      # Asks the same for the type of the value at each place, of the variables
      # that some page gets a new record in.
      #: (String, Array[String]) { (ViewVariables::Page) -> String? } -> void
      def load(name, family)
        @new.select { _1.name == name }.flat_map(&:places).uniq.each do |page|
          (@types[[name, page]] ||= []) << yield(page) if family.include?(page.controller)
        end
      end

      # The variables that hold a loaded record at every place that renders a
      # template, by its path, each with the class.
      #: () -> Hash[String, Hash[String, String]]
      def loaded
        rows = @new.filter_map do |one|
          types = one.places.flat_map { @types.fetch([one.name, _1], [nil]) }.uniq
          type = types.first
          [one.path, one.name, type] if types.size == 1 && type && type.match?(/\A::[\w:]+\z/) && one.type.include?("#{type} & #{type}::_Unsaved")
        end #: Array[[String, String, String]]
        rows.group_by(&:first).transform_values { |found| found.to_h { |_, name, type| [name, type] } }
      end

      #: () -> Array[Note]
      def notes
        held = @asked.select { |one| one.places.all? { @said.fetch([one.name, _1], false) } }
        held.each_with_index.map { |one, at| Note.new(path: one.path, line: at + 1, owner: one.view, name: one.name, type: one.type) }
      end
    end


    # What the defs of the class that no walk reads call on self, as those of
    # a class below a constant that holds the class.
    # @rbs code: Assigned::Code
    # @rbs kin: KinDefs
    # @rbs owner: String
    #: (Assigned::Code, KinDefs, String) -> Set[Symbol?]
    def self.unread(code, kin, owner)
      known = (code.family(owner) | code.chain(owner)).flat_map { |name| code.classes[name]&.defs&.values || [] } #: Array[Assigned::Def]
      read = known.to_set { [_1.node.location.start_offset, _1.node.slice] }
      found = Set.new #: Set[Symbol?]
      kin.all(owner).each { |node| called_on_self(node, node.name, found) unless read.include?([node.location.start_offset, node.slice]) }
      found
    end

    # The errors of Active Record that only a store of a record raises, so
    # the call that builds one never does.
    STORE_ERRORS = %w[RecordNotUnique RecordInvalid RecordNotSaved RecordNotDestroyed StaleObjectError].map { "ActiveRecord::#{_1}" }.to_set.freeze #: Set[String]

    # The calls of Ruby and Rails that run their block before they end: the
    # ones that run it once at most, and the ones that may run it again.
    ONCE = %i[tap transaction with_lock synchronize silence benchmark instrument measure fetch].to_set.freeze #: Set[Symbol]
    IN_PLACE = (ONCE + %i[each map flat_map collect select filter filter_map reject find detect each_with_index each_with_object each_slice each_cons each_entry
                          each_key each_value each_pair each_index each_line each_char reverse_each sort_by min_by max_by sum any? all? none? one? count partition group_by
                          times upto downto step find_index index create create! find_or_create_by find_or_create_by! find_or_initialize_by take_while drop_while to_h inject reduce zip cycle loop find_each find_in_batches in_batches
                          index_by index_with sort uniq with_index with_object gsub sub scan delete_if keep_if select! filter! reject! map! collect! sort_by! uniq!
                          transform_values transform_keys transform_values! transform_keys!]).freeze #: Set[Symbol]

    # The macros of a callback that runs after the action, and so inside each
    # around callback that was given before it.
    AFTER = /\b(?:append_|prepend_)?after_action\b/ #: Regexp

    # Whether the def runs the block it was given one time at most. A yield in
    # a loop, or in a block that is not known to run once, may run it again,
    # and so may a retry, or a second yield where an error of the first one
    # leads to it. A def that names its block can hand it on, so its text does
    # not say.
    # @rbs node: Prism::DefNode
    # @rbs own: ^(Symbol) -> bool -- whether a text of the app defines a method of the name
    #: (Prism::DefNode, ^(Symbol) -> bool) -> bool
    def self.yields_once?(node, own)
      return false if node.parameters&.block

      leaving = [] #: Array[Integer]
      going_on = [] #: Array[Integer]
      caught = false
      pending = [[node.body, false, false]] #: Array[[Prism::Node?, bool, bool]]
      until pending.empty?
        child, again, leaves = pending.pop || break
        case child
        when nil then next
        when Prism::RetryNode, Prism::RedoNode, Prism::ForwardingSuperNode, Prism::SuperNode then return false
        when Prism::RescueModifierNode, Prism::RescueNode, Prism::EnsureNode then caught = true
        when Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::LambdaNode, Prism::DefNode then again = true
        when Prism::CallNode
          again = true if child.block && (!ONCE.include?(child.name) || own.call(child.name))
        when Prism::ReturnNode then leaves = true
        when Prism::YieldNode
          return false if again

          (leaves ? leaving : going_on) << child.location.start_offset
        end
        child.compact_child_nodes.each { pending << [_1, again, leaves] }
      end
      return true if leaving.size + going_on.size < 2

      # A `return yield` ends the def, so only one that comes before it can
      # have run as well.
      !caught && going_on.size < 2 && leaving.all? { |at| going_on.all? { _1 > at } }
    end

    # The calls that take the names of before callbacks, or take one away.
    CALLBACKS = %i[before_action prepend_before_action append_before_action skip_before_action].freeze #: Array[Symbol]

    # The names that the texts spell as a before callback and in no other
    # place, so nothing but the chain of an action runs a def by the name.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[Symbol]
    def self.callback_names(texts)
      given = Set.new #: Set[Symbol]
      beside = Set.new #: Set[Symbol]
      texts.each { spelled(Trees.parse(_1).value, given, Set.new) if _1.include?("before_action") }
      word = Regexp.union(given.map(&:to_s))
      texts.each { spelled(Trees.parse(_1).value, Set.new, beside) if given.any? && _1.match?(word) }
      given - beside
    end

    # @rbs node: Prism::Node
    # @rbs given: Set[Symbol]
    # @rbs beside: Set[Symbol]
    #: (Prism::Node, Set[Symbol], Set[Symbol]) -> void
    def self.spelled(node, given, beside)
      nodes = [node] #: Array[Prism::Node]
      nodes.each do |found|
        names = found.is_a?(Prism::CallNode) && CALLBACKS.include?(found.name) ? found.arguments : nil
        nodes.concat(found.compact_child_nodes - [names].compact)
        names&.arguments&.each do |name|
          next nodes << name unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

          given << name.unescaped.to_sym
        end
        beside << found.unescaped.to_sym if (found.is_a?(Prism::SymbolNode) || found.is_a?(Prism::StringNode)) && found.unescaped.valid_encoding? && !found.unescaped.empty?
      end
    end

    # The defs of the app's modules, by name: a class that includes a
    # module runs them as its own, so a call on self that no class
    # defines may reach one.
    # @rbs files: Hash[String, String]
    #: (Hash[String, String]) -> Hash[Symbol, Array[[String, Prism::DefNode]]]
    def self.module_defs(files)
      found = Hash.new { |hash, name| hash[name] = [] } #: Hash[Symbol, Array[[String, Prism::DefNode]]]
      files.each do |path, text|
        pending = [[Trees.parse(text).value, false]] #: Array[[Prism::Node, bool]]
        until pending.empty?
          pair = pending.pop or break
          node, in_class = pair
          case node
          when Prism::ClassNode, Prism::SingletonClassNode then in_class = true
          when Prism::ModuleNode then in_class = false
          when Prism::DefNode
            found[node.name] << [path, node] if !in_class && node.receiver.nil?
            next
          end
          node.compact_child_nodes.each { pending << [_1, in_class] }
        end
      end
      found
    end

    # The defs that a class's own table and module_defs leave out, by name,
    # and the names that an alias gives a def, each with the defs' own names:
    # a def under a condition, one of a single object, or one in a block or
    # another def. A nil name is an alias whose text does not give it.
    Strays = Data.define(
      :defs, #: Hash[Symbol, Array[Prism::DefNode]]
      :aliases, #: Hash[Symbol?, Array[Symbol]]
      :blocks, #: Set[Symbol?] -- the variables that a block in no def writes, and what it calls on self, nil for a name that the text does not give
      :called #: Hash[Symbol, bool] -- what a file that the check does not read calls on a receiver, and whether some such call passes no argument
    )

    # @rbs files: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs code: Assigned::Code
    # @rbs modules: Hash[Symbol, Array[[String, Prism::DefNode]]]
    # @rbs controllers: Array[Facts::Controller]
    # @rbs hosts: Set[String]?
    #: (Hash[String, String], Hash[String, String], Assigned::Code, Hash[Symbol, Array[[String, Prism::DefNode]]], Array[Facts::Controller], Set[String]?) -> Strays
    def self.strays(files, others, code, modules, controllers, hosts)
      above = controllers.flat_map { code.chain(_1.name) }.to_set { _1.split("::").last.to_s } #: Set[String]
      known = code.classes.each_value.flat_map { |body| body.defs.each_value.map { [_1.path, _1.node.location.start_offset] } }.to_set #: Set[[String, Integer]]
      modules.each_value { |rows| rows.each { |path, node| known << [path, node.location.start_offset] } }
      defs = {} #: Hash[Symbol, Array[Prism::DefNode]]
      aliases = {} #: Hash[Symbol?, Array[Symbol]]
      trees = files.merge(Assigned.run(others)).transform_values { Trees.parse(_1).value } #: Hash[String, Prism::Node]
      known.merge(ForeignDefs.places(trees, hosts))
      trees.each do |path, tree|
        pending = [tree] #: Array[Prism::Node]
        while (node = pending.pop)
          case node
          when Prism::DefNode then (defs[node.name] ||= []) << node unless known.include?([path, node.location.start_offset])
          when Prism::AliasMethodNode then renames(aliases, node.new_name, node.old_name)
          when Prism::CallNode
            given = node.arguments&.arguments.to_a
            given = given.drop(1) if ClosedWorld::SENDS.include?(node.name) && literal_name(given.first) == :alias_method
            renames(aliases, given[-2], given[-1]) if given.size >= 2 && (node.name == :alias_method || given.size < node.arguments&.arguments.to_a.size)
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      Strays.new(defs:, aliases:, blocks: files.reject { |path, _| HelperSelf.test?(path) }.each_value.with_object(Set.new) { |text, found| in_blocks(Trees.parse(text).value, found, above) }, called: called_elsewhere(Assigned.run(others)))
    end

    # The names that the defs of the texts call on another object, by a call, a
    # send that spells the name, or a block made of it. An initializer may open
    # a class of Rails that has the controller at hand, and run
    # `controller.wipe` there between the action and its page. The rest of an
    # initializer has run before any request, and a script that a shell starts,
    # or a Rake file, answers none, unless another text names the file.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[Symbol, bool]
    def self.called_elsewhere(texts)
      found = {} #: Hash[Symbol, bool]
      apart, running = texts.reject { |path, _| HelperSelf.test?(path) }.partition { |path, text| text.start_with?("#!") || path.end_with?(".rake", "Rakefile") }
      named = apart.select { |path, _| running.any? { |_, text| text.include?(File.basename(path, ".*")) } }
      (running + named).each do |_, text|

        pending = [[Trees.of(text).value, false]] #: Array[[Prism::Node, bool]]
        while (pair = pending.pop)
          node, inside = pair
          inside ||= node.is_a?(Prism::DefNode) || (node.is_a?(Prism::CallNode) && %i[define_method define_singleton_method].include?(node.name))
          node.compact_child_nodes.each { pending << [_1, inside] }
          next unless inside

          case node
          when Prism::CallNode then called_on(node).each { |name, bare| found[name] = found.fetch(name, false) || bare }
          when Prism::CallTargetNode then found[node.name] = true
          when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then [node.read_name, node.write_name].each { found[_1] = true }
          end
        end
      end
      found
    end
    private_class_method :called_elsewhere

    # What a call runs on an object other than self, each with whether it may
    # pass no argument.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[[Symbol, bool]]
    def self.called_on(node)
      found = [] #: Array[[Symbol, bool]]
      block = node.block
      found << [Literal.symbol(block.expression.unescaped), true] if block.is_a?(Prism::BlockArgumentNode) && block.expression.is_a?(Prism::SymbolNode)
      on = node.receiver
      # A class is no controller itself.
      return found if on.nil? || on.is_a?(Prism::SelfNode) || ((on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)) && on.name.to_s.match?(/[a-z]/))

      given = node.arguments&.arguments || []
      # The name of a variable begins with an @, so it is no method's.
      if BY_NAME.include?(node.name) || %i[instance_variable_set remove_instance_variable].include?(node.name)
        name = literal_name(given.first)
        found << [name, true] if name
      else
        found << [node.name, given.empty? || given.any?(Prism::SplatNode)]
      end
      found
    end
    private_class_method :called_on

    # The variables that the blocks of a text outside its defs write, and the
    # calls they make on self: a library may run one on an object at any time,
    # as `etag { ... }` does before the page. What the block of a callback does
    # the walk of the callbacks says. A block that the body of another class
    # hands to its own macro, as `scope :paid, -> { ... }` in a model does, runs
    # on no controller.
    # @rbs root: Prism::Node
    # @rbs found: Set[Symbol?]
    # @rbs above: Set[String] -- the last names of the controllers and the classes above them
    #: (Prism::Node, Set[Symbol?], Set[String]) -> void
    def self.in_blocks(root, found, above)
      pending = [[root, false, false]] #: Array[[Prism::Node, bool, bool]]
      macros = Set.new.compare_by_identity #: Set[Prism::Node]
      while (entry = pending.pop)
        node, within, apart = entry
        case node
        when Prism::DefNode then next
        when Prism::ClassNode then apart = apart?(node, above)
        when Prism::ModuleNode, Prism::SingletonClassNode then apart = false
        when Prism::CallNode
          next if node.receiver.nil? && node.name.end_with?("_action")

          if within && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
            by_name = BY_NAME.include?(node.name) || %i[instance_variable_set remove_instance_variable].include?(node.name)
            found << (by_name ? literal_name(node.arguments&.arguments&.first) : node.name)
          end
          macros.merge(node.arguments&.arguments.to_a + [node.block].compact) if apart && !within && node.receiver.nil? && !%i[lambda proc].include?(node.name)
        when Prism::BlockNode, Prism::LambdaNode
          next if macros.include?(node)

          within = true
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          found << node.name if within
        end
        node.compact_child_nodes.each { pending << [_1, within, apart] }
      end
    end
    private_class_method :in_blocks

    # What the blocks that the texts give a callback macro write and call on
    # the controller, nil for what the text does not show. A callback that is
    # no symbol is one of these, or a library's own block, as the one of
    # `rate_limit`, which knows no variable of the app.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[Symbol?]
    def self.nameless(texts)
      found = Set.new #: Set[Symbol?]
      pending = texts.select { _1.match?(/_action\b|\bset_callback\b/) }.map { Trees.parse(_1).value } #: Array[Prism::Node]
      while (node = pending.pop)
        pending.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && (node.name.end_with?("_action") || node.name == :set_callback) && !node.name.start_with?("skip_")

        [*node.arguments&.arguments, node.block].compact.each do |given|
          case given
          when Prism::SymbolNode, Prism::StringNode, Prism::KeywordHashNode then next
          when Prism::BlockNode, Prism::LambdaNode then in_callback(given, found)
          else found << nil
          end
        end
      end
      found
    end
    private_class_method :nameless

    # Rails may hand the block the controller, so a call on a local counts as
    # one on self.
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    # @rbs found: Set[Symbol?]
    #: (Prism::BlockNode | Prism::LambdaNode, Set[Symbol?]) -> void
    def self.in_callback(block, found)
      pending = [block.body].compact #: Array[Prism::Node]
      while (node = pending.pop)
        pending.concat(node.compact_child_nodes)
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          found << node.name
        when Prism::CallNode
          held = [Prism::SelfNode, Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode]
          found << nil if node.arguments&.arguments&.any? { held.include?(_1.class) }
          found << nil if node.block.is_a?(Prism::BlockArgumentNode) && !node.block.expression.is_a?(Prism::SymbolNode)
          next unless node.receiver.nil? || held.include?(node.receiver.class)

          by_name = BY_NAME.include?(node.name) || %i[instance_variable_set remove_instance_variable].include?(node.name)
          found << (by_name ? literal_name(node.arguments&.arguments&.first) : node.name)
        when Prism::CallTargetNode, Prism::IndexTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::SuperNode, Prism::ForwardingSuperNode
          found << nil
        end
      end
    end
    private_class_method :in_callback

    # Whether the class is one that no controller descends from: it names a
    # class above it, and neither is one of theirs by its last name.
    # @rbs node: Prism::ClassNode
    # @rbs above: Set[String]
    #: (Prism::ClassNode, Set[String]) -> bool
    def self.apart?(node, above)
      superclass = node.superclass
      return false unless superclass.is_a?(Prism::ConstantReadNode) || superclass.is_a?(Prism::ConstantPathNode)

      [node.constant_path, superclass].none? { |name| (last = name.slice.split("::").last.to_s).match?(/Controller|\AMetal\z/) || name.slice.match?(/Controller/) || above.include?(last) }
    end
    private_class_method :apart?

    # @rbs aliases: Hash[Symbol?, Array[Symbol]]
    # @rbs new_name: Prism::Node?
    # @rbs old_name: Prism::Node?
    #: (Hash[Symbol?, Array[Symbol]], Prism::Node?, Prism::Node?) -> void
    def self.renames(aliases, new_name, old_name)
      old = literal_name(old_name) or return
      (aliases[literal_name(new_name)] ||= []) << old
    end
    private_class_method :renames

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.literal_name(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped.to_sym : nil
    private_class_method :literal_name

    # The calls that can run a def on self with a state no walk of a class's
    # defs follows: a call with no receiver, or on self, in a module's def, in
    # a block outside any def, or anywhere in a file the check leaves out, by
    # its name. A super in such a def runs the def of its own name. A send
    # counts by the name it spells, on any receiver, and nil stands for one on
    # self that spells none. Given the controllers, the calls are those that
    # can run a def of one, so the modules that stand in none are left out
    # (AwayModules): `public_send(name)` in a concern of a model runs no
    # action.
    # @rbs files: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs controllers: Array[Facts::Controller]
    #: (Hash[String, String], ?Hash[String, String], ?controllers: Array[Facts::Controller]) -> Set[Symbol?]
    def self.unwalked(files, others = {}, controllers: [])
      found = Set.new #: Set[Symbol?]
      apart = Assigned.run(others).values.map { Trees.parse(_1) }.select(&:success?).map(&:value) #: Array[Prism::Node]
      trees = files.values.map { Trees.parse(_1).value } #: Array[Prism::Node]
      away = controllers.empty? ? Set.new : AwayModules.names(trees + apart, controllers) #: Set[String]
      takers = takers(trees + apart)
      # No other reader sees the classes of a file the check leaves out, so
      # an away module that holds one is read whole, as the rest of the file.
      alone = apart.flat_map { AwayModules.nodes(_1, away) } #: Array[[Prism::Node, String]]
      apart.each { called_on_self(_1, nil, found, without: alone.map(&:first), takers:) }
      roots = trees.map { [_1, ""] } #: Array[[Prism::Node, String]]
      roots.concat(alone).each do |tree, outside|
        pending = [[tree, false, outside, false]] #: Array[[Prism::Node, bool, String, bool]]
        until pending.empty?
          pair = pending.pop or break
          node, in_class, around, off = pair
          case node
          when Prism::ClassNode, Prism::SingletonClassNode
            in_class = true
            off = false
            around = AwayModules.opened(node, around) if node.is_a?(Prism::ClassNode)
          when Prism::ModuleNode
            in_class = false
            around = AwayModules.opened(node, around)
            off = away.include?(around)
          when Prism::DefNode
            next if in_class || node.receiver

            called_on_self(node, node.name, found, takers:) unless off
            next unless off
          when Prism::CallNode
            # A block of an away module runs on what the module stands in,
            # unless the call may hand it to another object.
            block = node.block
            if off && block.is_a?(Prism::BlockNode) && WITHIN.include?(node.name)
              [*(node.compact_child_nodes - [block]), *block.compact_child_nodes].each { pending << [_1, in_class, around, off] }
              next
            end
          when Prism::BlockNode, Prism::LambdaNode
            called_on_self(node, nil, found, takers:)
          end
          node.compact_child_nodes.each { pending << [_1, in_class, around, off] }
        end
      end
      found
    end

    # The names that a call with arguments may run a def of: some def of the
    # name takes parameters, or `define_method` writes one. Ruby refuses the
    # arguments of any other call before the body runs, so `create(:order)` in
    # a test reaches no action `def create`. nil among them stands for every
    # name: a method that is made under a computed name calls super, which hands
    # the def of that name what super spells.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[Symbol?]
    def self.takers(trees)
      found = Set.new #: Set[Symbol?]
      pending = trees.map { [_1, false] } #: Array[[Prism::Node, bool]]
      while (pair = pending.pop)
        node, computed = pair
        case node
        when Prism::DefNode
          found << node.name if node.parameters
          computed = false
        when Prism::CallNode
          if %i[define_method define_singleton_method].include?(node.name)
            first = node.arguments&.arguments&.first
            computed = !(first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
            found << Literal.symbol(first.unescaped) if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          end
        when Prism::SuperNode then found << nil if computed
        end
        node.compact_child_nodes.each { pending << [_1, computed] }
      end
      found
    end

    # Whether the call surely passes a value, whatever its splats hold.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.passes?(node)
      (node.arguments&.arguments || []).any? do |each|
        case each
        when Prism::SplatNode, Prism::ForwardingArgumentsNode then false
        when Prism::KeywordHashNode then each.elements.any?(Prism::AssocNode)
        else true
        end
      end
    end

    # The calls whose block runs on self, or on what a concern stands in.
    WITHIN = [*ClosedWorld::LEXICAL_BLOCKS, :included, :prepended, :class_methods, :define_method].freeze #: Array[Symbol]

    # Adds the names of the methods the node calls on self: by name, through
    # super in the def of the name within, and through a send or a method
    # object. A class method runs with its class as self, which is no
    # controller's object: `new` in `def self.parse` is not the action. A
    # block in it may run on any object. The nodes of without are not read.
    # Given the takers, a call that passes a value counts only where its name
    # is among them.
    # @rbs node: Prism::Node
    # @rbs within: Symbol?
    # @rbs found: Set[Symbol?]
    # @rbs without: Array[Prism::Node]
    # @rbs takers: Set[Symbol?]
    #: (Prism::Node, Symbol?, Set[Symbol?], ?without: Array[Prism::Node], ?takers: Set[Symbol?]) -> void
    def self.called_on_self(node, within, found, without: [], takers: Set[nil])
      pending = [[node, :object]] #: Array[[Prism::Node, Symbol]]
      while (pair = pending.pop)
        child, place = pair
        next if without.any? { _1.equal?(child) }

        case child
        when Prism::ClassNode, Prism::ModuleNode then place = :body
        when Prism::DefNode then place = place == :body && child.receiver.is_a?(Prism::SelfNode) ? :class : :object
        when Prism::SuperNode, Prism::ForwardingSuperNode then found << within if within
        when Prism::CallNode
          refused = !takers.include?(nil) && !takers.include?(child.name) && passes?(child) #: bool
          found << child.name if place != :class && !refused && (child.receiver.nil? || child.receiver.is_a?(Prism::SelfNode))
          found.merge(sent_name(child))
        end
        made = child.is_a?(Prism::CallNode) && class_made?(child) ? child.block : nil
        child.compact_child_nodes.each do |inner|
          around = place
          around = inner.equal?(made) ? :body : :object if inner.is_a?(Prism::BlockNode) || inner.is_a?(Prism::LambdaNode)
          pending << [inner, around]
        end
      end
    end

    # Whether a call makes a class and runs its block as the class's body.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.class_made?(node) = %w[Class.new Module.new Struct.new Data.define].include?("#{node.receiver&.slice&.delete_prefix("::")}.#{node.name}")

    # Adds the names a def may call through a send or a method object, as
    # unwalked does: no walk of the def sees those calls.
    # @rbs node: Prism::Node
    # @rbs found: Set[Symbol?]
    #: (Prism::Node, Set[Symbol?]) -> void
    def self.sent_on_self(node, found)
      pending = [node]
      while (child = pending.pop)
        found.merge(sent_name(child)) if child.is_a?(Prism::CallNode)
        pending.concat(child.compact_child_nodes)
      end
    end

    # The name the call sends, if any, nil in it where a send on self spells
    # none.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Symbol?]
    def self.sent_name(node)
      return [] unless BY_NAME.include?(node.name)

      first = node.arguments&.arguments&.first
      return [Literal.symbol(first.unescaped)] if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)

      node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? [nil] : []
    end

    # The calls of the truths that hold for every object. The checker reads a
    # call on self with the class the text is in, and a subclass of it may
    # define the method again and return nil. So only the two calls an action
    # ends with count, and only where the texts show that they leave both to
    # the library: no text defines or spells the name, defines a method under
    # a name it does not spell, or runs a string as code.
    # @rbs truths: Set[[String, Integer, Integer, String]]
    # @rbs files: Hash[String, String]
    # @rbs others: Hash[String, String]
    #: (Set[[String, Integer, Integer, String]], Hash[String, String], ?Hash[String, String]) -> Set[[String, Integer, Integer, String]]
    def self.library_only(truths, files, others = {})
      kept = truths.select { ENDERS.include?(_1.last) }.to_set
      return kept if kept.empty?

      spelled = Set.new #: Set[String]
      # What does not parse among the others is no Ruby, such as a shell script.
      trees = files.values.map { Trees.parse(_1).value } + others.values.map { Trees.parse(_1) }.select(&:success?).map(&:value) #: Array[Prism::Node]
      trees.each do |tree|
        pending = [tree]
        while (node = pending.pop)
          return Set.new if unnamed?(node)

          case node
          when Prism::DefNode then spelled << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode then spelled << node.unescaped
          when Prism::ConstantWriteNode
            # A key of a constant's hash, as in `OPTIONS = { render: 1 }`,
            # defines nothing until a computed name takes it.
            value = node.value
            value = value.receiver if value.is_a?(Prism::CallNode) && value.name == :freeze
            if value.is_a?(Prism::HashNode)
              pending.concat(values(value))
              next
            end
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      kept.reject { spelled.include?(_1.last) }.to_set
    end

    # The calls that end an action, as `render(:new) and return` does.
    ENDERS = %w[render redirect_to].to_set.freeze #: Set[String]

    # The calls that define a method by a name they are given, of Ruby, of
    # Forwardable, and of Active Support.
    DEFINER = /\A(?:re)?define_|\Adef_|\Aalias_|\A(?:attr|[mc]attr|thread_[mc]attr)(?:_|\z)|\A(?:instance_)?delegate|\Aclass_attribute\z/ #: Regexp

    # The calls that run a string as code.
    EVALS = %i[eval class_eval module_eval instance_eval].to_set.freeze #: Set[Symbol]

    # The calls that call a method by a name they are given.
    SENDS = %i[send public_send __send__].to_set.freeze #: Set[Symbol]

    # Whether the node may define a method under a name the text does not
    # spell. A computed send with no other argument defines none, since
    # every call that defines a method takes the name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.unnamed?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode
        # A string can hold bytes that are no text, such as a file's header.
        name = Literal.symbol(node.unescaped)
        EVALS.include?(name) || DEFINER.match?(name)
      when Prism::AliasMethodNode then !node.new_name.is_a?(Prism::SymbolNode)
      when Prism::CallNode
        args = node.arguments&.arguments || []
        return !args.empty? if EVALS.include?(node.name)
        if SENDS.include?(node.name)
          return false if args.size == 1 && !args.first.is_a?(Prism::SplatNode)

          return !literal?(args.first)
        end

        DEFINER.match?(node.name) && !args.all? { literal?(_1) }
      else false
      end
    end

    # Whether an argument spells the names it gives: a symbol, a string, or
    # options that put no prefix before a name.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.literal?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then true
      when Prism::KeywordHashNode
        node.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped != "prefix" }
      else false
      end
    end

    # The values of a hash and of each hash in it, and its keys that are no
    # plain symbol.
    # @rbs hash: Prism::HashNode
    #: (Prism::HashNode) -> Array[Prism::Node]
    def self.values(hash)
      hash.elements.flat_map do |pair|
        next [pair] unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)

        value = pair.value
        value.is_a?(Prism::HashNode) ? values(value) : [value]
      end
    end

    # The type without nil, or nil when nil is all it holds or it holds
    # no nil.
    # @rbs type: String
    #: (String) -> String?
    def self.held(type)
      arms = Results.arms(type)
      return nil unless arms.include?("nil")

      left = arms - ["nil"]
      left.empty? ? nil : Results.union(left)
    end

    # The line of the def that takes the note: the def's own line, else
    # the last line of a statement of its body that nothing follows. The
    # note then moves no line and no column, and the checker reads it as
    # the def's: a note inside an if or a block would hold only there.
    # @rbs found: Assigned::Def
    # @rbs text: String
    # @rbs used: Set[Integer]
    #: (Assigned::Def, String, Set[Integer]) -> Integer?
    def self.place(found, text, used)
      node = found.node
      return nil if node.equal_loc

      lines = text.lines
      header = node.rparen_loc || node.name_loc
      candidates = [header.end_line]
      # A rescue on the method wraps its statements in an implicit begin.
      # The first statement can still hold a second note for this def.
      body = statements(node)
      if body
        body.body.each { candidates << _1.location.end_line unless heredoc?(_1) }
      end
      line = candidates.find do |at|
        next false if used.include?(at)

        offset = at == header.end_line ? header.end_column : last_column(node, at)
        rest = lines[at - 1].to_s.byteslice(offset..).to_s
        offset && rest.strip.empty?
      end
      used << line if line
      line
    end

    # The column where the statement that ends on the line ends.
    # @rbs node: Prism::DefNode
    # @rbs line: Integer
    #: (Prism::DefNode, Integer) -> Integer
    def self.last_column(node, line)
      statements(node)&.body&.reverse&.find { _1.location.end_line == line }&.location&.end_column || 0
    end

    #: (Prism::DefNode) -> Prism::StatementsNode?
    def self.statements(node)
      body = node.body
      return body if body.is_a?(Prism::StatementsNode)

      body.statements if body.is_a?(Prism::BeginNode) && !body.begin_keyword_loc
    end

    # Whether the statement holds a heredoc, whose text runs on past the
    # line its opening is on.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.heredoc?(node)
      pending = [node] #: Array[Prism::Node]
      until pending.empty?
        child = pending.pop or break
        case child
        when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode
          return true if child.opening_loc&.slice&.start_with?("<<")
        end

        pending.concat(child.compact_child_nodes)
      end
      false
    end

    # What runs a method of a value with no call in the text: `to_s` in a
    # string, `===` of a branch, `to_a` of a splat, `to_ary` of the right side,
    # `to_proc` of a block, and an operator with its assignment.
    IMPLICIT = [Prism::EmbeddedStatementsNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::MatchRequiredNode, Prism::MatchPredicateNode, Prism::ForNode, Prism::MultiWriteNode,
                Prism::SplatNode, Prism::AssocSplatNode, Prism::BlockArgumentNode, Prism::RescueNode, Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode,
                Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallTargetNode, Prism::IndexOperatorWriteNode,
                Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexTargetNode].freeze #: Array[singleton(Prism::Node)]

    # The defs of one variable of one class and its subclasses, and which
    # of them read it only where it is guarded.
    class Walk
      # Whether the rounds ask, and types stand on the answer.
      attr_reader :typing #: bool

      # @rbs @code: Assigned::Code
      # @rbs @modules: Hash[Symbol, Array[[String, Prism::DefNode]]]
      # @rbs @replaceable: Set[[String, Integer]]
      # @rbs @made: ^(String, Symbol) -> bool
      # @rbs @kin: KinDefs?
      # @rbs @ways_known: (^(String, Symbol, String) -> bool)?
      # @rbs @after: bool
      # @rbs @strays: Strays?
      # @rbs @nameless: Set[Symbol?]?
      # @rbs @sets: Hash[[Integer, Array[String]], Array[String]]
      # @rbs @cleared: Hash[String, bool]?
      # @rbs @controllers: Array[Facts::Controller]
      # @rbs @owner: String
      # @rbs @name: Symbol
      # @rbs @calls: Hash[[String, Symbol], Array[bool]]
      # @rbs @ends: Hash[[String, Symbol], bool]
      # @rbs @passes: Hash[[String, Symbol, Integer], bool]
      # @rbs @by_name: ^(String) -> Array[Integer]
      # @rbs @writers: Hash[[String, Symbol], bool]
      # @rbs @seen: Set[[String, Symbol]]
      # @rbs @written: Set[[String, Integer, String]]
      # @rbs @truths: Set[[String, Integer, Integer, String]]
      # @rbs @unwalked: Set[Symbol?]
      # @rbs @sent: Set[Symbol?]
      # @rbs @callbacks: Set[Symbol]
      # @rbs @blocks: HeldBlocks?
      # @rbs @moved: bool
      # @rbs @loose: bool
      # @rbs @outside: OutsideWrites?
      # @rbs @all_defs: Array[[String, Symbol, Assigned::Def]]?
      # @rbs @entries: Hash[[String, Symbol], bool]?

      # Whether other code may take the value away between a guard and a read
      # (OutsideWrites), so that whatever may run other code ends a guard.
      attr_reader :open #: bool


      #: (Assigned::Code, Hash[Symbol, Array[[String, Prism::DefNode]]], Array[Facts::Controller], String, Symbol, ?seen: Set[[String, Symbol]], ?written: Set[[String, Integer, String]], ?truths: Set[[String, Integer, Integer, String]], ?unwalked: Set[Symbol?], ?callbacks: Set[Symbol], ?blocks: HeldBlocks?, ?outside: OutsideWrites?, ?replaceable: Set[[String, Integer]], ?made: ^(String, Symbol) -> bool, ?kin: KinDefs?, ?ways_known: (^(String, Symbol, String) -> bool)?, ?after: bool, ?strays: Strays?, ?sets: Hash[[Integer, Array[String]], Array[String]], ?by_name: ^(String) -> Array[Integer], ?nameless: Set[Symbol?]?) -> void
      def initialize(code, modules, controllers, owner, name, seen: Set.new, written: Set.new, truths: Set.new, unwalked: Set.new, callbacks: Set.new, blocks: nil, outside: nil, replaceable: Set.new, made: ->(_, _) { false }, kin: nil, ways_known: nil, after: true, strays: nil, sets: {}, by_name: ->(_) { [] }, nameless: nil)
        @by_name = by_name
        @nameless = nameless
        @strays = strays
        @sets = sets
        @ways_known = ways_known
        @after = after
        @outside = outside
        @typing = !outside.nil?
        @open = outside&.open?(owner, name.to_s) || false
        @moved = outside&.open?(owner, name.to_s, any: true) || false
        @loose = outside&.block?(name.to_s) || false
        @blocks = blocks
        @callbacks = callbacks
        @unwalked = unwalked
        @truths = truths
        @code = code
        @modules = modules
        @replaceable = replaceable
        @made = made
        @kin = kin
        @controllers = controllers
        @owner = owner
        @name = name
        @calls = Hash.new { |hash, at| hash[at] = [] }
        @ends = {}
        @passes = {}
        @writers = {}
        @seen = seen
        @written = written
      end

      # The defs that read the variable where it needs a value, each read
      # guarded.
      #: () -> Array[Assigned::Def]
      def guarded
        entries = entries()
        all_defs.filter_map do |klass, name, found|
          walk = Path.new(self, klass, @name, found.path, halts: false)
          walk.run(found.node.body, entries.fetch([klass, name]))
          found if walk.needed.positive? && walk.bare.empty?
        end
      end

      # Whether the variable is guarded wherever the action renders the page:
      # at each call that does, before it and after it, since a block of
      # `respond_to` runs before the page does, and at the end of the action,
      # if it gets there with nothing rendered.
      # A call that nil does not answer raises there, so what comes after it has
      # a value; what renders a page after the error is no action, and
      # ViewVariables names such a page to nobody.
      # @rbs page: ViewVariables::Page
      # @rbs raising: ^(String) -> bool -- whether a call of the name on nil raises
      #: (ViewVariables::Page, ^(String) -> bool) -> bool
      def rendered?(page, raising)
        start = entries.fetch([page.owner, page.action]) { return false }

        path = Path.new(self, page.owner, @name, page.found.path, halts: false, asked: page.calls.to_set { _1.location.start_offset }, raising:)
        path.run(page.found.node.body, start)
        return false unless page.calls.all? { path.answers[_1.location.start_offset] }

        !page.ends || Path.new(self, page.owner, @name, page.found.path, halts: true, raising:).run(page.found.node.body, start) != false
      end

      # Whether a def of the app that can write the variable stands in place
      # of a method that a library answers on the controller, such as
      # `def default_render = (@grant = nil; super)`: Rails calls such a method
      # between the action and the page, where no walk of a def comes. strays
      # gives the names that the booted app may not list: those of one object,
      # or of a class that opens later.
      # @rbs controller: String
      # @rbs strays: Strays
      # @rbs above: ^(String, String) -> bool
      #: (String, Strays, ^(String, String) -> bool) -> bool
      def cleared?(controller, strays, above)
        cleared = @cleared ||= {} #: Hash[String, bool]
        cleared.fetch(controller) do
          defined = @controllers.find { _1.name == controller }&.defined || {} #: Hash[String, Facts::Place]
          next cleared[controller] = true if strays.blocks.any? { _1.nil? || _1 == @name || writes?(controller, _1) }

          next cleared[controller] = true if strays.called.key?(@name) || strays.called.any? { |called, bare| (bare || takes?(controller, called)) && (defined.key?(called.to_s) || called.to_s == "#{@name.to_s.delete_prefix("@")}=") && writes?(controller, called) }

          names = defined.keys | (strays.defs.keys | strays.aliases.keys.compact).map(&:to_s)
          cleared[controller] = names.any? { writes?(controller, _1.to_sym) && above.call(controller, _1) }
        end
      end

      # Whether the controller's def of the name takes an argument. A call that
      # passes one to a def with none raises before the def runs.
      #: (String, Symbol) -> bool
      def takes?(controller, name) = @code.find(controller, name)&.last&.node&.then { !_1.parameters.nil? } != false

      # The defs of the class and its subclasses, each with its class and name.
      #: () -> Array[[String, Symbol, Assigned::Def]]
      def all_defs = @all_defs ||= @code.family(@owner).flat_map { |klass| @code.classes.fetch(klass).defs.map { |name, found| [klass, name, found] } }

      # Whether each def starts guarded.
      #: () -> Hash[[String, Symbol], bool]
      def entries = @entries ||= settle(all_defs)

      # The defs of the class and its subclasses that read the variable.
      #: () -> Array[Assigned::Def]
      def reading = @code.family(@owner).flat_map { @code.classes.fetch(_1).defs.values }.select { mentions_read?(_1.node) }

      # A note covers a whole def. A direct write must precede every
      # read, with no other write or call that can change it afterwards.
      # A callback may supply the write only for the actions it reaches.
      #: (String, Array[Results::Assignment]) -> Array[[Assigned::Def, String]]
      def narrower(type, writes)
        return [] if @moved || writes.empty? || Results.arms(type).size < 2

        @code.classes.fetch(@owner).defs.filter_map do |method, found|
          node = found.node
          body = node.body
          next unless body.is_a?(Prism::StatementsNode)
          next if node.parameters && Assigned::Code.reads(node.parameters).any? { _1.name == @name }

          index = body.body.rindex { _1.is_a?(Prism::InstanceVariableWriteNode) && _1.name == @name }
          if index
            next if body.body.take(index + 1).any? { |part| mentions_read?(part) }

            chosen = written_type(found, body.body.fetch(index), writes)
            rest = body.body.drop(index + 1)
          else
            next unless mentions_read?(body)

            chosen = action_type(method, found, writes)
            rest = body.body
          end
          next unless chosen && Results.arms(chosen).to_set.proper_subset?(Results.arms(type).to_set)
          next unless rest.any? { mentions_read?(_1) } && rest.none? { clears?(@owner, _1) }

          [found, chosen]
        end
      end

      #: (Prism::Node) -> bool
      def mentions_read?(node)
        return true if node.is_a?(Prism::InstanceVariableReadNode) && node.name == @name
        return true if node.is_a?(Prism::InstanceVariableOrWriteNode) || node.is_a?(Prism::InstanceVariableAndWriteNode) ||
          node.is_a?(Prism::InstanceVariableOperatorWriteNode)

        node.compact_child_nodes.any? { mentions_read?(_1) }
      end

      # The type of the variable where the action renders the page, nil where
      # one write does not settle it.
      #: (ViewVariables::Page, Array[Results::Assignment]) -> String?
      def page_type(page, writes)
        body = page.found.node.body
        parts = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
        return if body && parts.empty?

        index = parts.rindex { _1.is_a?(Prism::InstanceVariableWriteNode) && _1.name == @name }
        rest = index ? parts.drop(index + 1) : parts
        return if rest.any? { clears?(page.owner, _1) }
        return action_type(page.action, page.found, writes) unless index

        write = parts.fetch(index)
        return unless page.calls.all? { _1.location.start_offset > write.location.end_offset }

        loaded = written_type(page.found, write, writes) or return
        return loaded unless page.ends

        # An early return without a response renders this page too. Each
        # such exit needs the same type, including one from the final RHS.
        prior = action_type(page.action, page.found, writes)
        parts.take(index + 1).each_with_index do |part, at|
          assignment = part.is_a?(Prism::InstanceVariableWriteNode) && part.name == @name ? part : nil
          value = assignment ? assignment.value : part
          prior = nil if clears?(page.owner, value)
          if prior != loaded && returns_to_page?(value)
            return unless at.positive?
            previous = parts.fetch(at - 1)
            guarded = repeated_write(previous, part)
            return unless (guarded && written_type(page.found, guarded, writes) == loaded) ||
                          same_exit?(previous, part) || saved_response?(previous, part) || fresh_exit?(previous, part, prior)
          end
          break if response?(value)

          prior = written_type(page.found, part, writes) if assignment
        end
        loaded
      end

      #: (Prism::Node) -> Prism::Node
      def ungrouped_test(node)
        return node unless node.is_a?(Prism::ParenthesesNode)

        body = node.body
        return node unless body.is_a?(Prism::StatementsNode) && body.body.one?

        ungrouped_test(body.body.fetch(0))
      end

      # A truthy result of presence or present? implies a truthy receiver.
      #: (Prism::Node) -> Prism::Node
      def positive_test(node)
        test = ungrouped_test(node)
        return test unless test.is_a?(Prism::CallNode) && HELD.include?(test.name) && !test.arguments && !test.block &&
                           !@code.may_define?(test.name) && (receiver = test.receiver)

        positive_test(receiver)
      end

      # Which expression cannot be nil on this branch? This does not
      # imply truthiness: performed? can itself return false.
      #: (Prism::Node, bool) -> Prism::Node?
      def non_nil_value(test, truth)
        node = ungrouped_test(test)
        return unless node.is_a?(Prism::CallNode) && !node.block && !node.safe_navigation? && !@code.may_define?(node.name)
        receiver = grouped_value(node.receiver) or return
        unless (args = node.arguments)
          return receiver if !truth && node.name == :nil?
          return non_nil_value(receiver, !truth) if node.name == :!
          return
        end
        return unless args.arguments.one? && node.name == (truth ? :!= : :==) && !@code.may_define?(:==)

        right = grouped_value(args.arguments.first)
        return receiver if right.is_a?(Prism::NilNode)

        right if receiver.is_a?(Prism::NilNode)
      end

      #: (Prism::Node?) -> bool
      def response_body_read?(node)
        node.is_a?(Prism::CallNode) && node.name == :response_body && !node.arguments && !node.block &&
          (!node.receiver || node.receiver.is_a?(Prism::SelfNode)) && !@code.may_define?(:response_body)
      end

      # Follow only mandatory operands of the branch, accounting for
      # negation on either side of an if or unless.
      #: (Prism::Node, bool) -> Prism::Node?
      def first_required(node, truth)
        test = truth ? positive_test(node) : ungrouped_test(node)
        if test.is_a?(Prism::CallNode) && test.name == :! && !test.block && !test.arguments &&
           !test.safe_navigation? && !@code.may_define?(:!) && (receiver = test.receiver)
          return first_required(receiver, !truth)
        end
        return first_required(test.left, true) if truth && test.is_a?(Prism::AndNode)
        return first_required(test.left, false) if !truth && test.is_a?(Prism::OrNode)

        test if truth
      end

      # A local bound immediately before the test still has the result
      # of performed?, or the method object about to be called. Do not
      # substitute through a block or across intervening assignments.
      #: (Prism::Node, Prism::Node) -> bool
      def saved_response?(previous, part)
        return false unless previous.is_a?(Prism::LocalVariableWriteNode)
        return false unless (part.is_a?(Prism::IfNode) && !part.subsequent) || (part.is_a?(Prism::UnlessNode) && !part.else_clause)
        return false unless (body = part.statements) && body.body.one? && (exit_node = body.body.first).is_a?(Prism::ReturnNode)

        truth = part.is_a?(Prism::IfNode)
        if response_body_read?(grouped_value(previous.value))
          read = non_nil_value(part.predicate, truth)
          return true if read.is_a?(Prism::LocalVariableReadNode) && read.name == previous.name
        end
        if requires_value?(part.predicate, truth, previous.name)
          return responded_on?(previous.value, true)
        end

        test = ungrouped_test(part.predicate)
        # The condition must not be able to rebind the local.
        return false unless test.is_a?(Prism::LocalVariableReadNode) || parameter_test?(test)

        call = exit_node.arguments&.arguments&.first
        return false unless call.is_a?(Prism::CallNode) && !call.block && %i[call [] yield ===].include?(call.name)
        variable = call.receiver
        return false unless variable.is_a?(Prism::LocalVariableReadNode) && variable.name == previous.name
        return false if call.arguments&.arguments&.any? { returns_to_page?(_1) }

        bound_response?(grouped_value(previous.value), call.name)
      end

      # The immediately preceding write proves this record is still new.
      # An intervening save would invalidate the test.
      #: (Prism::Node, Prism::Node, String?) -> bool
      def fresh_exit?(previous, part, prior)
        return false unless previous.is_a?(Prism::InstanceVariableWriteNode) && previous.name == @name &&
                            prior && prior.match?(/\A(::[\w:]+) & \1::_Unsaved\z/)
        source = ungrouped_test(previous.value)
        return false unless source.is_a?(Prism::CallNode) && source.name == :new && !source.block &&
                            (source.receiver.is_a?(Prism::ConstantReadNode) || source.receiver.is_a?(Prism::ConstantPathNode))
        return false if @code.changes_initial_state?(prior.split(" ").fetch(0))
        return false unless (part.is_a?(Prism::IfNode) && !part.subsequent) || (part.is_a?(Prism::UnlessNode) && !part.else_clause)

        requires_value?(part.predicate, part.is_a?(Prism::IfNode), nil)
      end

      # An exit either requires a truthy saved local or contradicts the
      # record state. Only cross a read known to preserve that evidence.
      #: (Prism::Node, bool, Symbol?) -> bool
      def requires_value?(predicate, truth, local)
        test = ungrouped_test(predicate)
        if test.is_a?(Prism::AndNode) || test.is_a?(Prism::OrNode)
          left = requires_value?(test.left, truth, local)
          mandatory = truth == test.is_a?(Prism::AndNode)
          return mandatory if left == mandatory

          stable = ungrouped_test(test.left)
          return false unless stable.is_a?(Prism::LocalVariableReadNode) || parameter_test?(stable)
          return requires_value?(test.right, truth, local)
        end
        return truth && test.name == local if test.is_a?(Prism::LocalVariableReadNode)
        return false unless test.is_a?(Prism::CallNode) && !test.block && (receiver = test.receiver)
        if test.arguments
          # A local need not be boolean. In particular nil != false.
          return false if local
          comparison = boolean_operand(test, truth) or return false
          operand = comparison.first
          return false unless operand.is_a?(Prism::CallNode) && %i[persisted? destroyed? new_record? !].include?(operand.name)

          return requires_value?(operand, comparison.last, nil)
        end
        return requires_value?(receiver, !truth, local) if test.name == :! && !test.safe_navigation? && !@code.may_define?(:!)
        if truth && HELD.include?(test.name) && !@code.may_define?(test.name)
          return requires_value?(receiver, true, local)
        end
        return false if local || !receiver.is_a?(Prism::InstanceVariableReadNode) || receiver.name != @name

        (truth ? %i[persisted? destroyed?].include?(test.name) : test.name == :new_record?) && !@code.may_define?(test.name)
      end

      # Interpret comparisons only for expressions with a known boolean
      # result on the path under consideration. Either side may be literal.
      #: (Prism::CallNode, bool) -> [Prism::Node, bool]?
      def boolean_operand(test, truth)
        return unless %i[== !=].include?(test.name) && !test.block && !test.safe_navigation? && standard_boolean_comparison?
        return unless (left = test.receiver) && (args = test.arguments) && args.arguments.one?

        value = ungrouped_test(left)
        literal = ungrouped_test(args.arguments.fetch(0))
        value, literal = literal, value if value.is_a?(Prism::TrueNode) || value.is_a?(Prism::FalseNode)
        return unless literal.is_a?(Prism::TrueNode) || literal.is_a?(Prism::FalseNode)

        [value, literal.is_a?(Prism::TrueNode) == (truth == (test.name == :==))]
      end

      # After a conditional return, a bare return under the same test
      # cannot run. A response under that test also prevents rendering.
      # Only repeat an unchanged local or a literal key of
      # Rails' params, never an arbitrary predicate or a computed key.
      #: (Prism::Node, Prism::Node) -> bool
      def same_exit?(earlier, later)
        guarded = repeated_statement(earlier, later, implication: true)
        guarded.is_a?(Prism::ReturnNode) || (guarded.is_a?(Prism::CallNode) && response?(guarded))
      end

      # A write under the same guard covers that exit only when its own
      # assignment has a type and evaluating it cannot skip the write.
      #: (Prism::Node, Prism::Node) -> Prism::InstanceVariableWriteNode?
      def repeated_write(earlier, later)
        guarded = repeated_statement(earlier, later)
        return unless guarded.is_a?(Prism::InstanceVariableWriteNode) && guarded.name == @name
        return if returns_to_page?(guarded.value)

        guarded
      end

      #: (Prism::Node, Prism::Node, ?implication: bool) -> Prism::Node?
      def repeated_statement(earlier, later, implication: false)
        return unless (earlier.is_a?(Prism::IfNode) && !earlier.subsequent) || (earlier.is_a?(Prism::UnlessNode) && !earlier.else_clause)
        return unless (later.is_a?(Prism::IfNode) && !later.subsequent) || (later.is_a?(Prism::UnlessNode) && !later.else_clause)

        first = earlier.statements
        second = later.statements
        return unless first && first.body.one? && second && second.body.one?
        exit_node = second.body.first
        return unless exit_node.is_a?(Prism::ReturnNode) && !exit_node.arguments

        test = later.predicate
        if implication && earlier.is_a?(Prism::IfNode) && later.is_a?(Prism::IfNode) && earlier.predicate.slice != test.slice
          test = first_required(test, true) or return
        end
        if earlier.class != later.class
          return unless test.is_a?(Prism::CallNode) && test.name == :! && !test.safe_navigation? && !@code.may_define?(:!)

          test = test.receiver or return
        end
        test = ungrouped_test(test)
        return unless ungrouped_test(earlier.predicate).slice == test.slice && ungrouped_test(earlier.predicate).class == test.class
        first.body.first if test.is_a?(Prism::LocalVariableReadNode) || parameter_test?(test)
      end

      #: (Prism::Node) -> bool
      def parameter_test?(test)
        if test.is_a?(Prism::CallNode) && !test.arguments && !test.block && !test.safe_navigation? &&
           %i[present? blank?].include?(test.name) && !@code.may_define?(test.name) && (source = test.receiver)
          return parameter_test?(ungrouped_test(source))
        end
        return false unless test.is_a?(Prism::CallNode) && test.name == :[] && !test.block && !test.safe_navigation?

        receiver = test.receiver
        args = test.arguments
        receiver.is_a?(Prism::CallNode) && (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode)) && receiver.name == :params && !receiver.arguments && !receiver.block &&
          !args.nil? && args.arguments.one? && (args.arguments.first.is_a?(Prism::SymbolNode) || args.arguments.first.is_a?(Prism::StringNode)) &&
          !@code.may_define?(:params) && !@code.may_replace_reader?(:[], %w[BasicObject Object Hash ActionController::Parameters ActiveSupport::HashWithIndifferentAccess])
      end

      # Only a response that runs unconditionally before the return
      # rules out the implicit page. Its arguments run before it does.
      #: (Prism::Node) -> bool
      def returns_to_page?(node)
        case node
        when Prism::DefNode, Prism::LambdaNode then false
        when Prism::IfNode, Prism::UnlessNode
          predicate = node.predicate
          return true if returns_to_page?(predicate)

          yes, no = node.is_a?(Prism::IfNode) ? [node.statements, node.subsequent] : [node.else_clause, node.statements]
          (yes && !responded_on?(predicate, true) && returns_to_page?(yes)) ||
            (no && !responded_on?(predicate, false) && returns_to_page?(no)) || false
        when Prism::ReturnNode
          value = node.arguments
          !value || !response?(value) || returns_to_page?(value)
        when Prism::AndNode, Prism::OrNode
          returns_to_page?(node.left) || (!responded_on?(node.left, node.is_a?(Prism::AndNode)) && returns_to_page?(node.right))
        when Prism::StatementsNode
          node.compact_child_nodes.each do |part|
            return true if returns_to_page?(part)
            return false if response?(part)
          end
          false
        when Prism::BeginNode
          # Even a non-local return runs ensure. Check exits from
          # ensure itself before ruling out an implicit render.
          if node.ensure_clause && (ensure_body = node.ensure_clause.statements) && response?(ensure_body)
            return returns_to_page?(ensure_body)
          end
          node.compact_child_nodes.any? { returns_to_page?(_1) }
        when Prism::CallNode
          # Arguments and the block run after the receiver.
          if (target = node.receiver) && response?(target)
            return returns_to_page?(target)
          end
          if node.block.is_a?(Prism::BlockNode) && node.name == :lambda &&
             (node.receiver.nil? || %w[Kernel ::Kernel].include?(node.receiver.slice)) && !@code.may_define?(:lambda)
            return false
          end

          node.compact_child_nodes.any? { returns_to_page?(_1) }
        else node.compact_child_nodes.any? { returns_to_page?(_1) }
        end
      end

      # The value of a group is its final expression. Keep empty groups
      # distinct from a missing receiver (which would mean self).
      #: (Prism::Node?) -> Prism::Node?
      def grouped_value(node)
        return node unless node.is_a?(Prism::ParenthesesNode)

        body = node.body
        return node unless body.is_a?(Prism::StatementsNode) && !body.body.empty?

        grouped_value(body.body.fetch(-1))
      end

      # Only a comparison on a falsey value could incorrectly turn a
      # missing response into a proof that one has already been sent.
      #: () -> bool
      def standard_boolean_comparison?
        %i[== !=].none? { @code.may_replace_reader?(_1, %w[BasicObject Object FalseClass TrueClass NilClass]) }
      end

      # Whether this outcome excludes an implicit render. For a
      # short-circuit expression, rule out every path to that outcome.
      #: (Prism::Node, bool) -> bool
      def responded_on?(node, truth)
        case node
        when Prism::ReturnNode then true # returns_to_page? checks this exit directly.
        when Prism::TrueNode then !truth
        when Prism::NilNode, Prism::FalseNode then truth
        when Prism::ParenthesesNode then (body = node.body) ? responded_on?(body, truth) : truth
        when Prism::StatementsNode
          return truth if node.body.empty?

          node.body.take(node.body.size - 1).any? { response?(_1) } || responded_on?(node.body.fetch(-1), truth)
        when Prism::IfNode
          branch = node.statements
          other = node.subsequent
          return false unless branch && other.is_a?(Prism::ElseNode) && (fallback = other.statements)

          (responded_on?(node.predicate, true) || responded_on?(branch, truth)) &&
            (responded_on?(node.predicate, false) || responded_on?(fallback, truth))
        when Prism::AndNode, Prism::OrNode
          runs_right = node.is_a?(Prism::AndNode)
          (truth == runs_right || responded_on?(node.left, truth)) &&
            (responded_on?(node.left, runs_right) || responded_on?(node.right, truth))
        when Prism::CallNode
          receiver = grouped_value(node.receiver)
          if truth && receiver.is_a?(Prism::ArrayNode) && node.name == :any? && !node.block && !node.arguments &&
             !@code.may_define?(:any?) && !receiver.elements.empty?
            return receiver.elements.all? { responded_on?(_1, true) }
          end
          if truth && !receiver && !node.arguments && !node.block && @code.find(@owner, node.name)
            return true if response_helper?(node.name, predicate: true)
          end
          # Rails performed? returns the response body or the boolean
          # commitment flag. This implication does not hold for nil.
          if (comparison = boolean_operand(node, truth)) && comparison.last &&
             (read = comparison.first).is_a?(Prism::CallNode) && read.name == :performed? &&
             (read.receiver.nil? || read.receiver.is_a?(Prism::SelfNode)) && !read.arguments && !read.block && !@code.may_define?(:performed?)
            return true
          end
          return true if response_body_read?(non_nil_value(node, truth))
          # Rails performs a response when it has a body or the
          # response is committed. performed? itself can be false.
          if receiver.is_a?(Prism::CallNode) && !node.arguments && !node.block && !receiver.arguments && !receiver.block &&
             (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode)) &&
             !@code.may_define?(receiver.name) && !@code.may_define?(node.name)
            return truth if receiver.name == :response && node.name == :committed?
          end
          return responded_on?(receiver, !truth) if receiver && node.name == :! && !node.safe_navigation? && !@code.may_define?(:!)
          if receiver && !node.block && (args = node.arguments) && args.arguments.one? && !@code.may_define?(node.name)
            right = args.arguments.fetch(0)
            if receiver.is_a?(Prism::IntegerNode) && right.is_a?(Prism::IntegerNode)
              case node.name
              when :== then return (receiver.value == right.value) != truth
              when :!= then return (receiver.value != right.value) != truth unless @code.may_define?(:==)
              when :> then return (receiver.value > right.value) != truth
              when :< then return (receiver.value < right.value) != truth
              when :>= then return (receiver.value >= right.value) != truth
              when :<= then return (receiver.value <= right.value) != truth
              end
            end
            if receiver.is_a?(Prism::StringNode) && right.is_a?(Prism::StringNode) && node.name == :==
              return (receiver.unescaped == right.unescaped) != truth
            end
          end
          # Equality with true rules out both false and nil. Inequality
          # with false alone does not, since nil is also different.
          if receiver && (truth || !node.safe_navigation?) && !node.block && (args = node.arguments) && args.arguments.one? &&
             node.name == (truth ? :== : :!=) && standard_boolean_comparison?
            other = args.arguments.fetch(0)
            return responded_on?(receiver, true) if grouped_value(other).is_a?(Prism::TrueNode)
            return responded_on?(other, true) if receiver.is_a?(Prism::TrueNode)
          end
          # A present value must be truthy, but an empty response body
          # may still come from a request that has already responded.
          if receiver && !node.arguments && !node.block && (truth || !node.safe_navigation?) &&
             (truth ? HELD.include?(node.name) : node.name == :blank?) && !@code.may_define?(node.name)
            return responded_on?(receiver, true)
          end
          if (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && ClosedWorld::SENDS.include?(node.name) && !node.block &&
             !@code.may_define?(node.name) && (args = node.arguments) && args.arguments.one?
            first = args.arguments.first
            name = first.is_a?(Prism::SymbolNode) ? first.unescaped : response_string(first)
            return truth if name && %w[performed? response_body].include?(name) && !@code.may_define?(name.to_sym)
          end
          return truth if %i[performed? response_body].include?(node.name) && (receiver.nil? || receiver.is_a?(Prism::SelfNode)) &&
                          !node.arguments && !node.block && !@code.may_define?(node.name)

          response?(node)
        else response?(node)
        end
      end

      # A computed name is usable only when every part is a literal
      # string and the application leaves concatenation alone.
      #: (Prism::Node?) -> String?
      def response_string(node)
        return node.unescaped if node.is_a?(Prism::StringNode) && node.unescaped.ascii_only?
        if node.is_a?(Prism::InterpolatedStringNode)
          pieces = node.parts.filter_map { response_string(_1) }
          return pieces.size == node.parts.size ? pieces.join : nil
        end
        if node.is_a?(Prism::CallNode) && node.name == :% && !node.block && !@code.may_define?(:%) &&
           (args = node.arguments) && args.arguments.one? && (array = args.arguments.first).is_a?(Prism::ArrayNode) &&
           (format = response_string(node.receiver)) && format == "%s" * array.elements.size
          pieces = array.elements.filter_map { response_string(_1) }
          return pieces.join if pieces.size == array.elements.size
        end
        if node.is_a?(Prism::CallNode) && node.name == :join && !node.block &&
           (array = node.receiver).is_a?(Prism::ArrayNode) && !@code.may_define?(:join)
          pieces = array.elements.filter_map { response_string(_1) }
          return unless pieces.size == array.elements.size
          return pieces.join unless (args = node.arguments)

          separator = response_string(args.arguments.first)
          return pieces.join(separator) if separator && args.arguments.one?
        end
        return unless node.is_a?(Prism::CallNode) && %i[+ << concat].include?(node.name) && !node.block && !@code.may_define?(node.name)

        args = node.arguments or return
        return unless args.arguments.one?

        left = response_string(node.receiver) or return
        right = response_string(args.arguments.first) or return
        left + right
      end

      #: (Prism::Node?) -> bool
      def sent_response?(first)
        name = first.is_a?(Prism::SymbolNode) ? first.unescaped : response_string(first)
        name ? ends?(name.to_sym, true) : false
      end

      #: (Prism::RescueNode?) -> bool
      def rescue_responses?(clause)
        return true unless clause

        rescued = clause.statements or return false
        response?(rescued) && rescue_responses?(clause.subsequent)
      end

      #: (Prism::Node) -> bool
      def response?(node)
        # Use the same eager evaluation contexts as the variable walk.
        return node.compact_child_nodes.any? { response?(_1) } if Path::RUNS.any? { _1 === node }

        case node
        when Prism::BeginNode
          return true if node.ensure_clause && (ensured = node.ensure_clause.statements) && response?(ensured)

          return false unless rescue_responses?(node.rescue_clause)

          ((body = node.statements) && response?(body)) || ((other = node.else_clause) && response?(other)) || false
        when Prism::RescueModifierNode
          response?(node.expression) && response?(node.rescue_expression)
        when Prism::AndNode, Prism::OrNode
          # For && the left can skip the response only by being falsey.
          # For || it can skip it only by being truthy.
          response?(node.left) || (responded_on?(node.left, node.is_a?(Prism::OrNode)) && response?(node.right))
        when Prism::CaseNode, Prism::CaseMatchNode
          otherwise = node.else_clause
          return false unless otherwise && response?(otherwise)

          node.conditions.all? { |arm| (body = arm.statements) && response?(body) }
        when Prism::CallNode
          receiver = node.receiver
          # Kernel yields once, unless safe navigation skips the call.
          # Restrict the body to one response so next cannot bypass it.
          if %i[then yield_self tap].include?(node.name) && !node.safe_navigation? && !node.arguments && !@code.may_define?(node.name) &&
             (block = node.block).is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode) && body.body.one?
            only = body.body.first
            return true if only.is_a?(Prism::CallNode) && !only.block && !only.receiver && ends?(only.name, true) &&
                           only.arguments&.arguments.to_a.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          end
          # The receiver runs even for safe navigation. Arguments are
          # mandatory only when the call cannot short circuit.
          return true if receiver && response?(receiver)
          receiver = grouped_value(receiver)
          return true if !node.safe_navigation? && node.arguments&.arguments&.any? { response?(_1) }
          if receiver.nil? || receiver.is_a?(Prism::SelfNode)
            return true if ends?(node.name, true) || (!node.block && response_helper?(node.name))
            if ClosedWorld::SENDS.include?(node.name) && !@code.may_define?(node.name)
              first = node.arguments&.arguments&.first
              return sent_response?(first)
            end
          end
          if receiver.is_a?(Prism::CallNode) && receiver.name == :to_proc && !receiver.arguments && !receiver.block && !@code.may_define?(:to_proc)
            receiver = grouped_value(receiver.receiver)
          end
          # All the response methods need at most one positional argument.
          # A larger arity or a splat may leave a curried method waiting.
          if receiver.is_a?(Prism::CallNode) && receiver.name == :curry && (!receiver.arguments || receiver.arguments.arguments.map(&:slice) == ["1"]) && !receiver.block &&
             !@code.may_define?(:curry) && (first_arg = node.arguments&.arguments&.first) && !first_arg.is_a?(Prism::SplatNode)
            receiver = grouped_value(receiver.receiver)
          end
          bound_response?(receiver, node.name)
        when Prism::IfNode, Prism::UnlessNode
          yes = node.statements
          no = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
          yes && no && response?(yes) && response?(no) || false
        when Prism::ElseNode then (body = node.statements) ? response?(body) : false
        when Prism::ParenthesesNode then (body = node.body) ? response?(body) : false
        when Prism::StatementsNode then node.body.any? { response?(_1) }
        else false
        end
      end

      #: (Prism::Node?, Symbol) -> bool
      def bound_response?(receiver, name)
        return false unless %i[call [] yield ===].include?(name) && receiver.is_a?(Prism::CallNode) && %i[method public_method].include?(receiver.name)
        return false unless receiver.receiver.nil? || grouped_value(receiver.receiver).is_a?(Prism::SelfNode)
        return false if @code.may_define?(receiver.name) || @code.may_define?(name)

        sent_response?(receiver.arguments&.arguments&.first)
      end

      # Follow a helper that must finish with a response. Check the booted
      # definition as well, since a module can override a private method.
      #: (Symbol, ?predicate: bool) -> bool
      def response_helper?(name, predicate: false)
        return false if @modules.key?(name)
        pair = @code.find(@owner, name) or return false
        return false unless pair.first == @owner
        @controllers.each do |host|
          next unless @code.chain(host.name).include?(@owner)
          return false unless @code.find(host.name, name) == pair && answered?(host, name.to_s)
        end

        body = pair.last.node.body
        return false unless body.is_a?(Prism::StatementsNode)

        call = body.body.last
        final_return = call if call.is_a?(Prism::ReturnNode)
        if final_return && (values = final_return.arguments) && values.arguments.one?
          call = values.arguments.first
        end
        return false unless call.is_a?(Prism::CallNode) && !call.block && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode))
        if predicate
          return body.body.one? && !call.arguments && %i[performed? response_body].include?(call.name) && !@code.may_define?(call.name)
        end
        return false unless ends?(call.name, true)

        pending = body.compact_child_nodes.dup
        while (node = pending.pop)
          return false if node.is_a?(Prism::ReturnNode) && !node.equal?(final_return)
          pending.concat(node.compact_child_nodes)
        end
        true
      end

      #: (Assigned::Def, Prism::Node, Array[Results::Assignment]) -> String?
      def written_type(found, statement, writes)
        matching = writes.select do |write|
          write.path == found.path && write.line == statement.location.start_line && !write.singleton &&
            write.within == found.node.name.to_s
        end
        return unless matching.one?

        value = matching.fetch(0).type
        # A parenthesized result from the checker can look like a method
        # signature in an ivar note. Write the same arms as the class does.
        Results.union([value]) unless Results.unwritten(value)
      end

      #: (Symbol, Assigned::Def, Array[Results::Assignment]) -> String?
      def action_type(method, found, writes)
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        hosts = @controllers.select { _1.actions.include?(method.to_s) && _1.defined[method.to_s] == place }
        return if hosts.empty? || @outside&.runs?(@owner, method.to_s) || !ways_known?(@owner, method)
        # An action that a chain runs too has a turn ahead of its last writer.
        return if @controllers.any? { |host| host.defined[method.to_s] == place && [*host.callbacks, *host.arounds].any? { _1.method == method.to_s } }

        types = hosts.map { callback_type(_1, method.to_s, writes) }
        types.first if types.uniq.size == 1
      end

      # Walk backwards to the last effective writer. A later conditional
      # writer can replace an earlier value on just one path.
      #: (Facts::Controller, String, Array[Results::Assignment]) -> String?
      def callback_type(host, action, writes)
        return nil if wrapped?(host, action)

        host.callbacks.reverse_each do |callback|
          next unless callback.runs?(action)

          method = callback.method
          next if method.nil? && harmless?(host)
          return nil if method.nil?

          key = method.to_sym
          next unless writes?(host.name, key)
          return nil if callback.conditional

          pair = @code.find(host.name, key) or return nil
          owner, found = pair
          return nil unless owner == @owner && host.defined[method] == Facts::Place.new(path: found.path, line: found.node.location.start_line)

          body = found.node.body
          return nil unless body.is_a?(Prism::StatementsNode) && body.body.one?

          write = body.body.fetch(0)
          return nil unless write.is_a?(Prism::InstanceVariableWriteNode) && write.name == @name

          return written_type(found, write, writes)
        end
        nil
      end

      # Whether a call on self from the class can write the variable: the
      # def it reaches in the class, in a subclass, or in a module of the app
      # clears the guard, or it is the writer attr_writer makes. A name no text of
      # the app defines is a library's, and a library writes no variable
      # that the app names but through instance_variable_set, which clears
      # wherever it is called on self.
      #: (String, Symbol) -> bool
      def writes?(klass, name)
        key = [klass, name] #: [String, Symbol]
        return @writers.fetch(key) if @writers.key?(key)

        @writers[key] = true
        kin = @kin
        nodes = kin ? kin.answering(klass, name) : [@code.find(klass, name)&.last&.node, *@code.family(klass).map { @code.classes.fetch(_1).defs[name]&.node }].compact #: Array[Prism::DefNode]
        nodes |= @modules.fetch(name, []).map(&:last)
        if (strays = @strays)
          nodes |= strays.defs.fetch(name, [])
          return true if (strays.aliases.fetch(name, []) + strays.aliases.fetch(nil, [])).any? { _1 != name && writes?(klass, _1) }
        end
        @writers[key] = (@typing && @made.(klass, name)) || (nodes.empty? ? name.to_s == "#{@name.to_s.delete_prefix("@")}=" : nodes.any? { clears?(klass, _1) })
      end

      # Whether a call runs the block it is given before it ends, and keeps
      # it nowhere. A lazy list runs a block when something reads it, and a
      # variable may hold one, so a text that makes one ends this for all.
      #: (Prism::CallNode) -> bool
      def in_place?(node) = IN_PLACE.include?(node.name) && !@code.defines?(node.name) && !@outside&.spoken?("lazy")

      # Whether the value of a call with no receiver is never nil or false.
      # A block can end the call with a break, whatever the method returns.
      # The checker counts a column in characters, and Prism in bytes.
      #: (String, Prism::CallNode) -> bool
      def true?(path, node)
        at = node.location
        node.receiver.nil? && node.block.nil? && @truths.include?([path, at.start_line, at.start_character_column, node.name.to_s])
      end

      # Whether running the node can leave the variable with another
      # value: it writes it, yields or calls a block (which may write it
      # through self), calls super, or makes a call on self that can.
      # An around callback's own yield runs the action, which yields leaves
      # out.
      #: (String, Prism::Node, ?yields: bool) -> bool
      def clears?(klass, node, yields: true)
        return true if Assigned::Code.writes(node).include?(@name)

        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          case child
          when Prism::YieldNode then return true if yields
          when Prism::SuperNode, Prism::ForwardingSuperNode then return true
          when Prism::CallNode then return true if clearing?(klass, child)
          else return true if assigning?(klass, child)
          end
          return true if @open && IMPLICIT.any? { child.is_a?(_1) }
          pending.concat(child.compact_child_nodes)
        end
        false
      end

      # Whether the call alone can write the variable: a call of a block
      # held in a local, self handed to any call, instance_variable_set,
      # remove_instance_variable, which leaves the variable nil, binding, a
      # string run as Ruby, a block held elsewhere run with self, a send or a
      # method object of a name the text does not give on self (the lists of
      # ClosedWorld), or a call on self that can write it. A call on another
      # receiver that is not handed self cannot, unless other code can reach a
      # method that takes the value away (OutsideWrites). Then a call that a
      # library answers on self may run that code too, as `save` does.
      #: (String, Prism::CallNode) -> bool
      def clearing?(klass, node)
        receiver = node.receiver
        return true if node.name == :call && receiver.is_a?(Prism::LocalVariableReadNode) && held_block?(klass)
        return true if node.arguments&.arguments&.any?(Prism::SelfNode)
        # A block that the caller handed in may do what a yield does.
        return true if @typing && node.block.is_a?(Prism::BlockArgumentNode) && !node.block.expression.is_a?(Prism::SymbolNode)
        return @open unless receiver.nil? || receiver.is_a?(Prism::SelfNode)
        return true if @loose || (@open && @code.find(klass, node.name).nil?)
        return sets?(node) if node.name == :instance_variable_set
        return true if %i[remove_instance_variable binding].include?(node.name)
        return true if ClosedWorld::STRING_EVALS.include?(node.name) && node.arguments
        return true if ClosedWorld::BODIES.include?(node.name) && node.block.is_a?(Prism::BlockArgumentNode)
        return writes?(klass, node.name) unless BY_NAME.include?(node.name)

        first = node.arguments&.arguments&.first
        case first
        when Prism::SymbolNode, Prism::StringNode then writes?(klass, Literal.symbol(first.unescaped))
        else true
        end
      end

      # Whether the call may write the variable: the text spells the name of
      # another one, or the booted app gives the name for each class (sets).
      #: (Prism::CallNode) -> bool
      def sets?(node)
        first = node.arguments&.arguments&.first
        case first
        when Prism::SymbolNode, Prism::StringNode then Literal.symbol(first.unescaped) == @name
        else @sets.empty? || @sets.fetch([node.location.start_offset, node.source_lines]) { [@name.to_s] }.include?(@name.to_s)
        end
      end

      # Whether the node alone writes through a method of self's, as
      # `self.parcel, found = nil, true` and `self.parcel &&= nil` do.
      #: (String, Prism::Node) -> bool
      def assigning?(klass, node)
        case node
        when Prism::CallTargetNode, Prism::IndexTargetNode
          node.receiver.is_a?(Prism::SelfNode) && writes?(klass, node.is_a?(Prism::IndexTargetNode) ? :[]= : node.name)
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          node.receiver.is_a?(Prism::SelfNode) && [node.read_name, node.write_name].any? { writes?(klass, _1) }
        when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode
          node.receiver.is_a?(Prism::SelfNode) && %i[[] []=].any? { writes?(klass, _1) }
        else false
        end
      end

      # Whether a block that a local holds can write the variable.
      #: (String) -> bool
      def held_block?(klass)
        blocks = @blocks or return true
        lines = (@code.family(klass) | @code.chain(klass)).map { _1.split("::").last.to_s }
        blocks.write?(@name, classes: lines) { writes?(klass, _1) }
      end

      #: (Symbol, bool) -> bool
      def ends?(name, halts)
        kin = @kin
        !(halts && @outside&.revived?) && @code.ends?(name, halts) && (kin.nil? || kin.answering(@owner, name).size < 2)
      end

      # The def a call on self reaches, by where it is written.
      #: (String, Symbol) -> [String, Symbol]?
      def target(klass, name)
        found = @code.find(klass, name) or return nil
        [found.first, name]
      end

      # Whether the write at the line of the file gives the variable a
      # value the checker typed without nil.
      #: (String, Integer) -> bool
      def holds?(path, line) = @written.include?([path, line, @name.to_s])

      # The def that super in the class's def of the name reaches.
      #: (String, Symbol) -> [String, Symbol]?
      def above(klass, name)
        parent = @code.chain(klass)[1] or return nil
        target(parent, name)
      end

      # Whether the def a callback names ends with the variable guarded on
      # each path that goes on to the action.
      #: (String, Symbol) -> bool
      def ends_guarded?(klass, name)
        key = [klass, name] #: [String, Symbol]
        return @ends.fetch(key) if @ends.key?(key)

        @ends[key] = false
        path, node = answering(klass, name)
        return false if path.nil? || node.nil? || @replaceable.include?([path, node.location.start_line]) || @made.(klass, name)

        @ends[key] = Path.new(self, klass, @name, path, halts: true).run(node.body, false) != false
      end

      # Whether the def that a call on self runs lets the request go on only
      # where its parameter at the place holds a value, as `refuse(client)`
      # does that renders unless the client is one. Nothing in the def, a
      # default of another parameter among it, may give the parameter another
      # value, and no code that takes a Binding of it.
      #: (String, Symbol, Integer) -> bool
      def passes_held?(klass, name, at)
        key = [klass, name, at] #: [String, Symbol, Integer]
        return @passes.fetch(key) if @passes.key?(key)

        @passes[key] = false
        path, node = answering(klass, name)
        return false if path.nil? || node.nil? || @replaceable.include?([path, node.location.start_line]) || @made.(klass, name)

        parameter = node.parameters&.requireds.to_a[at]
        return false unless parameter.is_a?(Prism::RequiredParameterNode)

        # Ruby lets two parameters share a name such as `_`.
        others = (node.parameters&.compact_child_nodes || []).reject { _1.equal?(parameter) }
        return false if [node.body, *others].any? { rewritten?(_1, parameter.name) } || @by_name.(path).include?(node.location.start_line)

        @passes[key] = PassedPath.new(self, klass, parameter.name, path, halts: true).run(node.body, false) != false
      end

      # Whether a part may give the local another value: a write of any form,
      # a parameter of a block with its name, or code that takes the Binding.
      #: (Prism::Node?, Symbol) -> bool
      def rewritten?(node, local)
        return false if node.nil?
        return true if node.respond_to?(:name) && !node.is_a?(Prism::LocalVariableReadNode) && (_ = node).name == local && !node.is_a?(Prism::CallNode)
        return true if node.is_a?(Prism::CallNode) && (node.name == :binding || ClosedWorld::STRING_EVALS.include?(node.name))

        node.compact_child_nodes.any? { rewritten?(_1, local) }
      end

      # A call site of a def, with whether the variable is guarded there.
      #: ([String, Symbol], bool) -> void
      def called(key, guarded) = @calls[key] << guarded

      private

      # Whether each def starts guarded, read again until nothing changes.
      # Every def starts as not guarded and only gains the guard, so the
      # rounds end at the least set of guarded starts the calls agree on.
      #: (Array[[String, Symbol, Assigned::Def]]) -> Hash[[String, Symbol], bool]
      def settle(defs)
        actions = defs.to_h { |klass, name, found| [[klass, name], (action?(klass, name, found) if found.visibility == :public)] } #: Hash[[String, Symbol], bool?]
        entries = defs.to_h { |klass, name, _| [[klass, name], false] } #: Hash[[String, Symbol], bool]
        @sent = Set.new
        defs.each { |_, _, found| Guarded.sent_on_self(found.node, @sent) }
        loop do
          @calls = Hash.new { |hash, at| hash[at] = [] }
          defs.each { |klass, name, found| Path.new(self, klass, @name, found.path, halts: false, within: name).run(found.node.body, entries.fetch([klass, name])) }
          calls = @calls
          changed = false
          defs.each do |klass, name, found|
            now = starts_guarded?(klass, name, found.visibility == :public, actions.fetch([klass, name]), calls.fetch([klass, name], [])) && ways_known?(klass, name)
            changed ||= now != entries[[klass, name]]
            entries[[klass, name]] = now
          end
          return entries unless changed
        end
      end

      # Whether each way into the def leaves the variable guarded: the
      # requests that run it as an action, and the calls on self that run it
      # with no callback before it, given by whether each is guarded. action
      # is nil where no controller runs the def.
      #: (String, Symbol, bool, bool?, Array[bool]) -> bool
      def starts_guarded?(klass, name, open, action, sites)
        return false if action == false || !sites.all? || unwalked?(name)
        # An action can stand among the callbacks too, ahead of the guard.
        return chained?(klass, name) != false if action

        ran = callback?(klass, name)
        return ran unless ran.nil?
        return false if named?(name) || (open && !@seen.include?([klass, name]))

        !sites.empty?
      end

      # Whether each controller that runs the class's def of the name shows
      # every way into it, where types stand on the answer.
      #: (String, Symbol) -> bool
      def ways_known?(klass, name)
        asked = @ways_known or return true
        found = @code.classes.fetch(klass).defs[name] or return false
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        running = @controllers.select { _1.defined[name.to_s] == place }
        !running.empty? && running.all? { asked.call(_1.name, name, @name.to_s) }
      end

      # Whether a call no walk follows can run the def of the name.
      #: (Symbol) -> bool
      def unwalked?(name) = [@unwalked, @sent].any? { _1.include?(name) || _1.include?(nil) }

      # An action that each controller running it reaches only through
      # before_actions that leave the variable guarded, under each name that an
      # alias gives it. nil when no controller runs it.
      #: (String, Symbol, Assigned::Def) -> bool?
      def action?(klass, name, found)
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        ways = @controllers.flat_map do |controller|
          controller.actions.select { controller.defined[_1] == place }.map { guards?(controller, _1) }
        end #: Array[bool]
        return if ways.empty?

        !@outside&.runs?(klass, name.to_s) && ways.all?
      end

      # Whether each chain that runs the def as a before callback has left
      # the variable guarded where the def's turn comes. nil when nothing but
      # a chain is not sure to run it, or no chain does.
      #: (String, Symbol) -> bool?
      def callback?(klass, name)
        return nil if !@callbacks.include?(name) || RubyCalls.may_call?(name) || @outside&.runs?(klass, name.to_s)

        chained?(klass, name)
      end

      # The same of the chains alone, nil when none runs the def.
      #: (String, Symbol) -> bool?
      def chained?(klass, name)
        found = @code.classes.fetch(klass).defs.fetch(name)
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        running = @controllers.select { |controller| controller.defined[name.to_s] == place && controller.callbacks.any? { _1.method == name.to_s } }
        return nil if running.empty?

        running.all? do |controller|
          own = controller.callbacks.select { _1.method == name.to_s }
          controller.actions.all? { |action| own.none? { _1.runs?(action) } || guards?(controller, action, ahead: name.to_s) }
        end
      end

      # Whether the before_actions that run for the action leave the
      # variable guarded: one without a condition ends guarded, whatever ran
      # before it did, and each one after it that can write the variable
      # does too. A block callback may write it, and the text of a block is
      # not read here; the one of `allow_browser`, which a new application
      # calls, runs ahead of what its controllers add. An around callback can
      # write it on its way to the action too, wherever it stands in the
      # chain. With a name, only the callbacks ahead of the one of that name
      # are asked.
      #: (Facts::Controller, String, ?ahead: String?) -> bool
      def guards?(controller, action, ahead: nil)
        running = controller.callbacks.select { _1.runs?(action) }
        rest = running.drop_while { _1.method != ahead } if ahead
        running = running.take_while { _1.method != ahead } if ahead
        return false if wrapped?(controller, action) || !same_again?(controller, action, rest || [])

        # A block's callback has no name, so it guards nothing.
        guarding = running.select { |callback| (method = callback.method) && answered?(controller, method) && ends_guarded?(controller.name, method.to_sym) }
        last = running.rindex { !_1.conditional && guarding.include?(_1) } or return false
        running.drop(last + 1).all? { |callback| guarding.include?(callback) || (callback.method.nil? && harmless?(controller)) || ((method = callback.method) && answered?(controller, method) && !writes?(controller.name, method.to_sym)) }
      end

      # Whether no callback without a name can write the variable. No type
      # stands on this: the app's facts do not say which text a block is.
      #: (Facts::Controller) -> bool
      def harmless?(controller) = @nameless&.none? { _1.nil? || _1 == @name || writes?(controller.name, _1) } || false

      # Whether the def that the classes' texts give the callback's name is the
      # one that the booted app runs: a module put in front of the class may
      # have its own.
      #: (Facts::Controller, String) -> bool
      def answered?(controller, method)
        found = @code.find(controller.name, method.to_sym)&.last or return true
        !controller.defined.key?(method) || controller.defined[method] == Facts::Place.new(path: found.path, line: found.node.location.start_line)
      end

      # Whether an around callback of the action can write the variable
      # beside what its yield runs.
      #: (Facts::Controller, String) -> bool
      def wrapped?(controller, action)
        controller.arounds.select { _1.runs?(action) }.any? do |callback|
          method = callback.method or next true
          name = method.to_sym
          found = @code.find(controller.name, name)
          nodes = found ? [found.last.node] : @modules.fetch(name, []).map(&:last)
          nodes.empty? || nodes.any? { clears?(controller.name, _1, yields: false) }
        end
      end

      # Whether the variable is still guarded where an around callback of the
      # action runs what it wraps a second time, as one does that tries the
      # action again after an error. The first run may then have taken the
      # value away, and a before callback ahead of the around one does not run
      # again. Only a type asks, given the callbacks that run from the def
      # that is asked about on.
      #: (Facts::Controller, String, Array[Facts::ActionCallback]) -> bool
      def same_again?(controller, action, rest)
        return true unless @typing

        around = controller.arounds.select { _1.runs?(action) }
        return true if around.all? { |callback| (method = callback.method) && once?(controller.name, method.to_sym) }

        ran = answering(controller.name, action.to_sym)
        !@after && ran && !clears?(controller.name, ran.last) &&
          rest.all? { |callback| (method = callback.method) && !writes?(controller.name, method.to_sym) } || false
      end

      # Whether each def that may answer the name on the controller runs its
      # block one time at most.
      #: (String, Symbol) -> bool
      def once?(klass, name)
        found = @code.find(klass, name)
        nodes = found ? [found.last.node] : @modules.fetch(name, []).map(&:last)
        !nodes.empty? && nodes.all? { |node| Guarded.yields_once?(node, ->(called) { @code.defines?(called) }) }
      end

      # The def that a callback's name runs on a controller, with its file: the
      # class's own, or the one of a module that the booted app says answers,
      # as in the concern where an app keeps `require_login`.
      #: (String, Symbol) -> [String, Prism::DefNode]?
      def answering(klass, name)
        found = @code.find(klass, name)
        return [found.last.path, found.last.node] if found

        place = @controllers.find { _1.name == klass }&.defined&.fetch(name.to_s, nil) or return
        @modules.fetch(name, []).find { |path, node| place.path == path && place.line == node.location.start_line }
      end

      # Whether something may run the method with no call of it in the text:
      # a symbol names it, or Ruby calls a method of that name itself.
      #: (Symbol) -> bool
      def named?(name) = RubyCalls.may_call?(name) || @code.family(@owner).any? { @code.classes.fetch(_1).named.include?(name) }
    end

    # One walk of a def's body in the order Ruby runs it, with whether the
    # variable is guarded: true, false, or :gone where the path has ended.
    class Path
      # @rbs!
      #   type state = bool | :gone

      # The nodes, beside the ones that step names, whose every part runs
      # once. Any other, as `x ||= value` or a `for`, may leave a part out.
      RUNS = [
        Prism::ArgumentsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::AssocSplatNode, Prism::SplatNode,
        Prism::ImplicitNode, Prism::RangeNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode,
        Prism::EmbeddedStatementsNode, Prism::EmbeddedVariableNode, Prism::BlockArgumentNode, Prism::LocalVariableWriteNode, Prism::GlobalVariableWriteNode,
        Prism::ClassVariableWriteNode, Prism::ConstantWriteNode
      ].freeze #: Array[singleton(Prism::Node)]

      # The reads that need a value and are not guarded.
      attr_reader :bare #: Array[Prism::Location]

      # How many reads need a value.
      attr_reader :needed #: Integer

      # @rbs @walk: Walk
      # @rbs @klass: String
      # @rbs @name: Symbol
      # @rbs @returns: state
      # @rbs @halts: bool
      # @rbs @path: String
      # @rbs @within: Symbol?
      # @rbs @asked: Set[Integer]
      # @rbs @raising: ^(String) -> bool

      # Whether the variable is guarded at each asked call, by its place.
      attr_reader :answers #: Hash[Integer, bool]

      #: (Walk, String, Symbol, String, halts: bool, ?within: Symbol?, ?asked: Set[Integer], ?raising: ^(String) -> bool) -> void
      def initialize(walk, klass, name, path, halts:, within: nil, asked: Set.new, raising: ->(_) { false })
        @raising = raising
        @within = within
        @asked = asked
        @answers = {}
        @walk = walk
        @klass = klass
        @path = path
        @name = name
        @halts = halts
        @returns = :gone
        @bare = []
        @needed = 0
      end

      #: (Prism::Node?, bool) -> state
      def run(node, guarded)
        after = step(node, guarded)
        @halts ? meet(after, @returns) : after
      end

      private

      #: (state, state) -> state
      def meet(left, right)
        return right if left == :gone
        return left if right == :gone

        left && right
      end

      # The state after a part that may not run, or may run more than
      # once: a write there, or a call that can write, ends the guard, and
      # the part itself may find what its own write left.
      #: (Prism::Node?, state) -> state
      def maybe(node, state)
        return state if node.nil? || state == :gone

        wrote = writes?(node)
        step(node, wrote ? false : state)
        wrote ? false : state
      end

      # The state after a call with a block. A block that runs again comes
      # back to its first line with what its last one left, and one that the
      # call may keep runs after any other method of the object.
      #: (Prism::CallNode, Prism::Node, state) -> state
      def blocked(node, block, state)
        return maybe(block, state) if state == :gone || !@walk.typing || !block.is_a?(Prism::BlockNode)

        step(block, state && @walk.in_place?(node) && (ONCE.include?(node.name) || !writes?(block)))
        writes?(block) ? false : state
      end

      #: (Prism::Node) -> bool
      def writes?(node) = @walk.clears?(@klass, node)

      #: (Prism::Node?) -> bool
      def ours?(node) = node.is_a?(Prism::InstanceVariableReadNode) && node.name == @name

      # What a condition says of the variable: :held when it is true only
      # when the variable holds a value, :empty when it is true only when
      # it holds none, nil when it says neither.
      #: (Prism::Node?) -> Symbol?
      def test(node)
        node = inner(node)
        return :held if ours?(node)
        # `if (@x = find)` is true only when the value written is one.
        return :held if node.is_a?(Prism::InstanceVariableWriteNode) && node.name == @name
        return nil unless node.is_a?(Prism::CallNode)
        # A safe call gives nil for nil, whatever it asks.
        return writes?(node) ? nil : :held if node.safe_navigation? && ours?(node.receiver)

        # `@parcel&.!` is nil for nil and false for a value, so it says nothing.
        if node.name == :! && node.arguments.nil?
          return nil if node.safe_navigation?

          inner = test(node.receiver)
          return { held: :empty, empty: :held }[inner] if inner
        end
        return nil unless ours?(node.receiver) && node.arguments.nil?
        return :empty if EMPTY.include?(node.name)

        HELD.include?(node.name) ? :held : nil
      end

      #: (Prism::Node?) -> Prism::Node?
      def inner(node)
        return node unless node.is_a?(Prism::ParenthesesNode) && node.body.is_a?(Prism::StatementsNode) && node.body.body.size == 1

        node.body.body.last
      end

      #: (Prism::Node?) -> Prism::Node?
      def negated(node)
        return node unless node.is_a?(Prism::CallNode) && node.name == :! && node.arguments.nil? && !node.safe_navigation?

        negated(inner(node.receiver))
      end

      # Steps a condition that test reads: only the value of a write in it and
      # what a safe call is given run code; the test itself reads the variable
      # as guarded.
      #: (Prism::Node?, state) -> state
      def tested(node, state)
        found = negated(inner(node))
        return step(found, state) if found.is_a?(Prism::CallNode) && found.safe_navigation?

        found.is_a?(Prism::InstanceVariableWriteNode) ? step(found.value, state) : state
      end

      # The next operand of && runs only on the true path. Joining
      # earlier would lose the guard in a chain of three operands.
      #: (Prism::Node, state) -> [state, state]
      def paths(node, state)
        return [:gone, :gone] if state == :gone

        part = inner(node)
        case part
        when Prism::AndNode
          held, skipped = paths(part.left, state)
          yes, no = paths(part.right, held)
          [yes, meet(skipped, no)]
        when Prism::OrNode
          skipped, empty = paths(part.left, state)
          yes, no = paths(part.right, empty)
          [meet(skipped, yes), no]
        else
          if part.is_a?(Prism::CallNode) && @walk.true?(@path, part)
            at = step(part, state)
            return [at, :gone]
          end

          said = test(node)
          at = said ? tested(node, state) : step(node, state)
          return [:gone, :gone] if at == :gone

          # Testing an assignment replaces even a previously held value.
          at = false if negated(part).is_a?(Prism::InstanceVariableWriteNode) && said
          [at || said == :held, at || said == :empty]
        end
      end

      #: (Prism::Node, state, Prism::Node?, Prism::Node?) -> state
      def branch(predicate, state, yes, no)
        truthy, falsey = paths(predicate, state)
        meet(step(yes, truthy), step(no, falsey))
      end

      #: (Prism::Node?, state) -> state
      def step(node, state)
        return walked(node, state) unless node.is_a?(Prism::CallNode) && @asked.include?(node.location.start_offset)

        # A call that raises, or ends the action itself, renders nothing after.
        place = node.location.start_offset
        after = walked(node, state)
        @answers[place] = @answers.fetch(place, true) && state == true && after != false
        after
      end

      #: (Prism::Node?, state) -> state
      def walked(node, state)
        return stepped(node, state) unless state != :gone && @walk.open && IMPLICIT.any? { node.is_a?(_1) }

        after = stepped(node, node.is_a?(Prism::EmbeddedStatementsNode) && state)
        after == :gone ? :gone : false
      end

      #: (Prism::Node?, state) -> state
      def stepped(node, state)
        return state if state == :gone || node.nil?

        case node
        when Prism::InstanceVariableReadNode
          read(node, state)
          state
        when Prism::InstanceVariableWriteNode
          after = step(node.value, state)
          after == :gone || node.name != @name ? after : @walk.holds?(@path, node.location.start_line)
        when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          after = node.is_a?(Prism::InstanceVariableOperatorWriteNode) ? step(node.value, state) : maybe(node.value, state)
          after == :gone || node.name != @name ? after : false
        when Prism::MultiWriteNode
          after = step(node.value, state)
          targets = [*node.lefts, node.rest, *node.rights].compact
          after != :gone && targets.any? { writes?(_1) } ? false : after
        when Prism::StatementsNode
          node.body.inject(state) { |at, child| step(child, at) }
        when Prism::ParenthesesNode then step(node.body, state)
        when Prism::BeginNode
          # A retry finds what the first run left.
          state = false if state != :gone && retried?(node.rescue_clause) && writes?(node)
          body = step(node.else_clause, step(node.statements, state))
          rescued = rescues(node.rescue_clause, (state == true && !writes?(node)) || made?(node))
          # The body may end anywhere before the ensure clause runs, and the
          # clause runs after every way out of it, a return among them.
          cut = @walk.typing && [node.statements, node.rescue_clause, node.else_clause].any? { |part| part && writes?(part) }
          ensured = node.ensure_clause&.statements
          maybe(ensured, state && !cut)
          met = meet(body, rescued)
          return met unless ensured && writes?(ensured)

          @returns = meet(@returns, false)
          met == :gone ? :gone : false
        when Prism::RescueModifierNode then meet(step(node.expression, state), step(node.rescue_expression, false))
        when Prism::IfNode then branch(node.predicate, state, node.statements, node.subsequent)
        when Prism::UnlessNode then branch(node.predicate, state, node.else_clause, node.statements)
        when Prism::ElseNode then step(node.statements, state)
        when Prism::CaseNode, Prism::CaseMatchNode
          at = step(node.predicate, state)
          branches = node.conditions.map do |branch|
            case branch
            # A condition runs only where the ones before it said no.
            when Prism::WhenNode
              at = branch.conditions.inject(at) { |each, condition| maybe(condition, each) }
              step(branch.statements, at)
            else step(branch.statements, step(branch.pattern, at))
            end
          end #: Array[state]
          branches.inject(node.else_clause ? step(node.else_clause, at) : at) { |left, right| meet(left, right) }
        when Prism::WhileNode, Prism::UntilNode
          first = state && !writes?(node)
          # `begin ... end while` runs its body before the first test.
          if node.begin_modifier?
            at = step(node.predicate, maybe(node.statements, state))
            return broken?(node.statements) || broken?(node.predicate) ? meet(at, first) : at
          end

          at = step(node.predicate, first)
          maybe(node.statements, at)
          # A break in the test leaves the loop past the rest of the test.
          broken?(node.predicate) ? meet(at, first) : at
        when Prism::ForNode
          at = step(node.collection, state)
          at == :gone ? at : (step(node.statements, at && !writes?(node)); writes?(node) ? false : at)
        when Prism::AndNode, Prism::OrNode
          truthy, falsey = paths(node, state)
          meet(truthy, falsey)
        when Prism::ReturnNode, Prism::BreakNode, Prism::NextNode
          # Returning from a callback gives control back to the action.
          # Only a halt such as a redirect ends the request.
          after = step(node.arguments, state)
          @returns = meet(@returns, after) if @halts && node.is_a?(Prism::ReturnNode)
          :gone
        when Prism::BlockNode then maybe(node.body, state)
        when Prism::LambdaNode
          step(node.body, state && !@walk.typing)
          writes?(node) ? false : state
        when Prism::DefNode then state
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode
          after = node.compact_child_nodes.inject(state) { |at, child| step(child, at) }
          return after if after == :gone

          within = @within unless node.is_a?(Prism::YieldNode)
          above = @walk.above(@klass, within) if within
          @walk.called(above, after == true) if above
          false
        when Prism::CallNode then call(node, state)
        else
          sure = RUNS.any? { _1 === node }
          after = node.compact_child_nodes.inject(state) { |at, child| sure ? step(child, at) : maybe(child, at) }
          after != :gone && @walk.assigning?(@klass, node) ? false : after
        end
      end

      # A read of the variable: one that only tests it needs no value.
      #: (Prism::InstanceVariableReadNode, state) -> void
      def read(node, state)
        return unless node.name == @name

        @needed += 1
        @bare << node.location unless state == true
      end

      # Whether a rescue finds the object that the first statement builds:
      # `@book = Book.new(...)` stores nothing, so an error that only a
      # store raises comes from a statement after it.
      #: (Prism::BeginNode) -> bool
      def made?(node)
        body = node.statements&.body || []
        first = body.first
        return false unless first.is_a?(Prism::InstanceVariableWriteNode) && first.name == @name

        value = first.value
        return false unless value.is_a?(Prism::CallNode) && value.name == :new && value.block.nil?
        return false unless value.receiver.is_a?(Prism::ConstantReadNode) || value.receiver.is_a?(Prism::ConstantPathNode)
        return false unless @walk.holds?(@path, first.location.start_line) && body.drop(1).none? { writes?(_1) }

        stores_only?(node.rescue_clause)
      end

      # Whether a break may leave the loop from the part. One of a loop in it
      # counts too, and one of a block or a def does not.
      #: (Prism::Node?) -> bool
      def broken?(node)
        return false if node.nil? || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::DefNode)

        node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { broken?(_1) }
      end

      # Whether a clause runs the body again.
      #: (Prism::Node?) -> bool
      def retried?(node) = node.is_a?(Prism::RetryNode) || (node&.compact_child_nodes || []).any? { retried?(_1) }

      # Whether each clause names errors that only a store raises.
      #: (Prism::RescueNode?) -> bool
      def stores_only?(clause)
        return true unless clause

        clause.exceptions.any? && clause.exceptions.all? { STORE_ERRORS.include?(_1.slice.delete_prefix("::")) } && stores_only?(clause.subsequent)
      end

      #: (Prism::RescueNode?, state) -> state
      def rescues(clause, state)
        return :gone unless clause

        meet(step(clause.statements, state), rescues(clause.subsequent, state))
      end

      #: (Prism::CallNode, state) -> state
      def call(node, state)
        receiver = node.receiver
        at = if ours?(receiver) && (TESTS.include?(node.name) || node.safe_navigation?)
               state
             else
               step(receiver, state)
             end
        # A safe call on nil runs none of what it is given.
        at = node.safe_navigation? ? maybe(node.arguments, at) : step(node.arguments, at)
        block = node.block
        at = blocked(node, block, at) if block
        return at if at == :gone

        on_self = receiver.nil? || receiver.is_a?(Prism::SelfNode)
        return :gone if receiver.nil? && @walk.ends?(node.name, @halts)

        key = on_self ? @walk.target(@klass, node.name) : nil
        reached(key, at == true) if key
        # A callback that calls another goes on to the action only where that
        # one lets it.
        return true if @halts && on_self && !node.safe_navigation? && leads_held?(node)

        cleared = @walk.clearing?(@klass, node)
        return true if @halts && on_self && !cleared && passes_held?(node)
        return false if cleared
        return at if at == true || !ours?(receiver) || node.safe_navigation? || writes?(node)

        @raising.call(node.name.to_s)
      end

      #: ([String, Symbol], bool) -> void
      def reached(key, guarded) = @walk.called(key, guarded)

      # Whether the call on self goes on to the action only where the
      # variable holds a value.
      #: (Prism::CallNode) -> bool
      def leads_held?(node) = @walk.ends_guarded?(@klass, node.name)

      # Whether the call on self is given the variable's value and goes on to
      # the action only where that is one.
      #: (Prism::CallNode) -> bool
      def passes_held?(node)
        given = node.arguments&.arguments.to_a
        return false if node.block || given.any? { writes?(_1) }

        placed = given.take_while { !_1.is_a?(Prism::SplatNode) && !_1.is_a?(Prism::KeywordHashNode) && !_1.is_a?(Prism::ForwardingArgumentsNode) }
        placed.each_index.any? { |at| ours?(placed[at]) && @walk.passes_held?(@klass, node.name, at) }
      end
    end

    # The walk of a def for the value of one of its parameters, which no line
    # of the def writes. What the def does to the variable that was passed is
    # the caller's to ask.
    class PassedPath < Path
      private

      #: (Prism::Node?) -> bool
      def ours?(node) = node.is_a?(Prism::LocalVariableReadNode) && node.name == @name

      # The sites say whether the variable is guarded, not the parameter.
      #: ([String, Symbol], bool) -> void
      def reached(_key, _guarded) = nil

      #: (Prism::CallNode) -> bool
      def leads_held?(_node) = false
    end
  end
end
