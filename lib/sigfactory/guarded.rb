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
      nameless = typing ? nil : nameless(others.merge(files), controllers, code)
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
    # no symbol may come from a macro that runs a supplied block or calls
    # a method on the controller, including its conditions and rate key.
    #: (Hash[String, String], Array[Facts::Controller], Assigned::Code) -> Hash[[String?, String? | :block | Facts::ActionCallback], Set[Symbol?]]
    def self.nameless(files, hosts, code)
      texts = files.values
      controllers = hosts.to_set(&:name)
      effects = {} #: Hash[[String?, String? | :block | Facts::ActionCallback], Set[Symbol?]]
      # Walk each file in source order so a later reopening of the
      # same controller sees a preceding literal option. A mutable
      # list can have gained conditions since its assignment.
      options = {} #: Hash[String, Prism::Node?]
      registrations = Set.new #: Set[Integer]
      known = {} #: Hash[[String?, Symbol], bool]
      writers = Set.new #: Set[String?]
      texts.each do |text|
        next unless text.match?(/\b(?:params|session|flash|cookies|headers|env|parameters|query_parameters|path_parameters|request_parameters)\b/)

        Trees.parse(text).value.statements.body.each do |statement|
          next unless controller_in_params?(statement)

          name = "::#{statement.constant_path.name}" if statement.is_a?(Prism::ClassNode) && statement.constant_path.is_a?(Prism::ConstantReadNode)
          writers << (name if name && controllers.include?(name))
        end
      end
      target = nil #: String?
      separate = ->(name, use = :elements) do
        next !!target && observer?(code, target, name) if use == :argument
        next !!target && container_receiver?(texts, code, target, name, controllers) if use == :receiver
        key = [target, name] #: [String?, Symbol]
        known.fetch(key) do
          known[key] = if name == :params
                         writers.none? do |writer|
                           !writer || !target || code.chain(target).include?(writer) || code.chain(writer).include?(target)
                         end
                       elsif !name.to_s.start_with?("@")
                         !!target && literal_binding?(code, target, name, known.fetch([target, :params], writers.empty?))
                       else
                         literal_receiver?(texts, name, known.fetch([target, :params], writers.empty?), target, controllers, code)
                       end
        end
      end #: ^(Symbol, ?Symbol) -> bool
      pending = [] #: Array[[Prism::Node, String, String?]]
      texts.each do |text|
        pending << [Trees.parse(text).value, "", nil] if text.match?(/_action\b|\b(?:set_callback|rate_limit|content_security_policy)\b/)
      end
      while (entry = pending.pop)
        node, nesting, owner = entry
        # Only isolate a direct macro on a class Rails knows by that
        # name. Even an explicit superclass can reopen a constant alias.
        # Keep concerns, blocks and calls on other objects shared.
        scope = case node
                when Prism::ClassNode, Prism::ModuleNode
                  path = node.constant_path.slice.gsub(/\s+/, "")
                  nesting = path.start_with?("::") ? path : "#{nesting}::#{path}"
                  nesting if node.is_a?(Prism::ClassNode) && controllers.include?(nesting)
                when Prism::StatementsNode then owner
                end
        if node.is_a?(Prism::ProgramNode)
          options.clear
          registrations.clear
        end
        if node.is_a?(Prism::ConstantWriteNode)
          binding_key = "#{nesting}::#{node.name}"
          options[binding_key] = options.key?(binding_key) ? nil : option_body(node.value)
          literal = options[binding_key]
          if owner
            binding_id = [owner, node.name] #: [String?, Symbol]
            known[binding_id] = !known.key?(binding_id) && (literal.is_a?(Prism::StringNode) ? literal.unescaped.match?(/\A[a-zA-Z0-9_-]+\z/) :
              literal.is_a?(Prism::CallNode) && literal.name == :freeze && literal.receiver.is_a?(Prism::ArrayNode) && callback_data?(literal))
          end
        elsif node.is_a?(Prism::CallNode) && node.name == :const_get
          options.each { |key, literal| options[key] = nil if literal.is_a?(Prism::ArrayNode) }
        elsif node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
          # A mutable option can escape through any earlier use. The
          # registration itself is visited before its argument nodes.
          leaf = "::#{node.name}"
          options.each do |key, literal|
            options[key] = nil if !registrations.include?(node.object_id) && key.end_with?(leaf) && literal.is_a?(Prism::ArrayNode)
          end
        end
        node.compact_child_nodes.reverse_each { pending << [_1, nesting, scope] }
        next unless node.is_a?(Prism::CallNode) && (node.name.end_with?("_action") || %i[set_callback rate_limit content_security_policy].include?(node.name)) && !node.name.start_with?("skip_")

        # A condition on a named filter runs at that filter's position
        # in the chain, for the actions Rails actually selected.
        args = node.arguments&.arguments.to_a.reject { _1.is_a?(Prism::KeywordHashNode) }
        filter = args.first
        # A literal block with no other filter cannot be a condition
        # of a later named callback. Keep unknown registrations shared.
        method = if node.name.end_with?("_action")
                   if !node.block && args.one? && filter.is_a?(Prism::SymbolNode)
                     filter.unescaped
                   elsif (args.empty? && node.block.is_a?(Prism::BlockNode)) || (!node.block && args.one? && filter.is_a?(Prism::LambdaNode))
                     :block
                   end
                 end #: String? | :block
        # A sibling's request is independent. A shared registration or
        # a write in an ancestor or descendant may see the same request.
        target = node.receiver ? nil : owner
        separate.call(:params)
        found = effects[[target, method]] ||= Set.new
        [*node.arguments&.arguments, node.block].compact.each do |given|
          case given
          when Prism::SymbolNode, Prism::StringNode then next
          when Prism::KeywordHashNode
            given.elements.each do |option|
              unless option.is_a?(Prism::AssocNode) && (key = literal_name(option.key))
                found << nil
                next
              end
              next if %i[only except prepend].include?(key)
              next if node.name == :rate_limit && %i[to within store name scope].include?(key)

              value = option_body(option.value)
              path_name = option_name(value)
              if owner && path_name
                # Passing a condition list directly to Rails does not
                # itself introduce any new predicates.
                registrations << value.object_id
                local = path_name.start_with?("::") ? path_name : "#{owner}::#{path_name}"
                if options.key?(local)
                  value = options[local] || value
                elsif path_name.include?("::") && !path_name.start_with?("::")
                  value = options["::#{path_name}"] || value
                end
              end
              callback_option(value, found, separate)
            end
          when Prism::BlockNode, Prism::LambdaNode then in_callback(given, found, separate)
          else found << nil
          end
        end
      end

      # Prefer the actual predicates and block of a callback to a guess
      # from its registration. Include every block on an ambiguous line.
      hosts.each do |host|
        host.callbacks.each do |callback|
          conditions = callback.conditions
          next unless conditions && !conditions.empty?

          target = host.name
          separate.call(:params)

          registered = Set.new #: Set[Symbol?]
          conditions.each do |condition|
            if condition.is_a?(String)
              registered << condition.to_sym
            else
              predicate_effects(files[condition.path], condition.line, registered, separate)
            end
          end
          effects[[host.name, callback]] = registered
        end
      end
      effects
    end
    private_class_method :nameless

    #: (String?, Integer, Set[Symbol?], ^(Symbol, ?Symbol) -> bool) -> void
    def self.predicate_effects(text, line, registered, separate)
      matched = false
      if text
        discarded = Set.new #: Set[Integer]
        pending = [Trees.parse(text).value] #: Array[Prism::Node]
        while (node = pending.pop)
          next if node.location.start_line > line || node.location.end_line < line

          # A class-body assignment cannot supply a condition when its
          # local is never read and its value is not the class result.
          # Keep all candidates when the name also appears elsewhere.
          if node.is_a?(Prism::ClassNode) && (body = node.body).is_a?(Prism::StatementsNode)
            body.body.each do |statement|
              next if statement.equal?(body.body.last) || !statement.is_a?(Prism::LocalVariableWriteNode)
              next unless statement.location.start_line == line && statement.value.is_a?(Prism::LambdaNode)
              next unless text.scan(/#{Regexp.escape(statement.name.to_s)}/).one?

              discarded << statement.value.object_id
            end
          end
          next if discarded.include?(node.object_id)

          if node.location.start_line == line && (node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::BlockNode))
            in_callback(node, registered, separate)
            matched = true
            next # in_callback already follows nested blocks with their receivers.
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      registered << nil unless matched
    end
    private_class_method :predicate_effects

    #: (Prism::Node) -> Prism::Node
    def self.option_body(node)
      return node unless node.is_a?(Prism::ParenthesesNode)

      body = node.body
      return node unless body.is_a?(Prism::StatementsNode) && !body.body.empty?

      option_body(body.body.fetch(-1))
    end
    private_class_method :option_body

    #: (Prism::Node) -> String?
    def self.option_name(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.slice.gsub(/\s+/, "")
      when Prism::CallNode
        receiver = node.receiver
        args = node.arguments
        return unless node.name == :const_get && !node.block && args && args.arguments.one?
        return unless receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)

        name = literal_name(args.arguments.first) or return
        "#{receiver.slice}::#{name}"
      end
    end
    private_class_method :option_name

    # Conditions can be lists. A value supplied by another expression may
    # be an arbitrary callable, so there is no bound on what it can write.
    #: (Prism::Node, Set[Symbol?], ^(Symbol, ?Symbol) -> bool) -> void
    def self.callback_option(value, found, separate)
      value = option_body(value)
      case value
      when Prism::ArrayNode then value.elements.each { callback_option(_1, found, separate) }
      when Prism::BlockNode, Prism::LambdaNode then in_callback(value, found, separate)
      when Prism::CallNode
        block = value.block
        makes_proc = (value.receiver.nil? && %i[proc lambda].include?(value.name)) ||
                     (value.name == :new && %w[Proc ::Proc].include?(value.receiver&.slice.to_s))
        if makes_proc && !value.arguments && block.is_a?(Prism::BlockNode)
          in_callback(block, found, separate)
        elsif value.name == :freeze && !value.arguments && !block && (original = value.receiver)
          callback_option(original, found, separate)
        else
          found << nil
        end
      when Prism::SymbolNode then found << value.unescaped.to_sym
      else found << nil
      end
    end
    private_class_method :callback_option

    # A method can put its controller among the parameters, including
    # through a local or a multi-line expression. A call on self alone
    # does not hand self to anyone.
    # These operations can add or replace elements, including through
    # an alias of a request value or an element of another collection.
    COLLECTION_WRITES = %i[[]= store merge! update replace push append prepend unshift insert << concat fill map! collect! transform_keys! transform_values! default= default_proc=].to_set.freeze #: Set[Symbol]

    #: (Prism::Node) -> bool
    def self.controller_in_params?(root)
      scopes = [root]
      while (scope = scopes.pop)
        params = false
        mutation = false
        handed = false
        pending = [scope]
        while (node = pending.pop)
          # A helper on the right of an assignment may return self,
          # even when its definition lives in another file.
          if node.is_a?(Prism::CallNode) && COLLECTION_WRITES.include?(node.name)
            mutation = true if node.block || !node.arguments&.arguments.to_a.all? { callback_data?(_1) }
          end
          params = true if node.is_a?(Prism::CallNode) && %i[params session flash cookies headers env parameters query_parameters path_parameters request_parameters].include?(node.name)
          handed = true if node.is_a?(Prism::CallNode) && %i[itself controller_instance].include?(node.name)
          handed = true if node.is_a?(Prism::StringNode) && node.unescaped == "action_controller.instance"
          node.compact_child_nodes.each do |child|
            if child.is_a?(Prism::DefNode)
              scopes << child
            elsif child.is_a?(Prism::SelfNode)
              handed = true unless node.is_a?(Prism::CallNode) && node.receiver.equal?(child) || node.is_a?(Prism::DefNode)
            else
              pending << child
            end
          end
          return true if params && (handed || mutation)
        end
      end
      false
    end
    private_class_method :controller_in_params?

    # These readers on a controller return request objects, unless
    # the application replaces them (checked in harmless?).
    REQUEST_READERS = %i[request response session params cookies flash headers].to_set.freeze #: Set[Symbol]

    # Readers that select data, or return another container or scalar.
    # This list excludes calls that can yield self or run a user block.
    DATA_READERS = %i[
      [] fetch dig first last values keys dup clone freeze to_s to_i to_a to_h to_hash
      compact compact_blank flatten reverse reverse_each sort shuffle uniq take drop join to_unsafe_h to_unsafe_hash
      strip lstrip rstrip chomp chop split downcase upcase capitalize swapcase squish chars bytes lines
      gsub sub tr tr_s delete delete_prefix delete_suffix squeeze partition rpartition scan encode scrub
      byteslice chr to_str to_sym to_f + * % present? blank? empty? size length
      slice except permit permit! require with_indifferent_access stringify_keys symbolize_keys
    ].to_set.freeze #: Set[Symbol]

    # Follow copies and selections from literal data or request parameters.
    # Do not assume that an arbitrary call preserves the receiver: even
    # request.controller_instance can give the controller back.
    #: (Prism::Node?, ?(^(Symbol) -> bool)?) -> bool
    def self.callback_data?(node, separate = nil)
      case node
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? && callback_data?(body.body.first, separate)
      when Prism::InstanceVariableOrWriteNode then separate ? separate.call(node.name) : false
      when Prism::InterpolatedStringNode, Prism::RegularExpressionNode then true
      when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then true
      when Prism::ConstantReadNode, Prism::InstanceVariableReadNode then separate ? separate.call(node.name) : false
      when Prism::ArrayNode then node.elements.all? { callback_data?(_1, separate) }
      when Prism::HashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && callback_data?(_1.key) && callback_data?(_1.value) }
      when Prism::CallNode
        if (block = node.block)
          return false if node.arguments
          if block.is_a?(Prism::BlockNode)
            send_node = element_send(block)
            return %i[map collect].include?(node.name) && !send_node.nil? && DATA_READERS.include?(send_node.name) && callback_data?(node.receiver, separate)
          end
          # A selection only removes elements. A map replaces them
          # with the result of the call, which must itself be data.
          return callback_data?(node.receiver, separate) if %i[select reject filter keep_if delete_if sort_by].include?(node.name)
          return false unless %i[map collect filter_map].include?(node.name)

          name = literal_name(block.expression)
          return !name.nil? && DATA_READERS.include?(name) && callback_data?(node.receiver, separate)
        end

        source = node.receiver
        # The value returned by a library reader is distinct from the
        # controller. Its arguments are still visited for side effects.
        if source.is_a?(Prism::ConstantReadNode) || source.is_a?(Prism::ConstantPathNode)
          case source.slice.delete_prefix("::")
          when "Time", "Date", "DateTime" then return !node.arguments && %i[now current today].include?(node.name)
          when "ENV" then return %i[[] fetch].include?(node.name) && node.arguments&.arguments&.size == 1
          when "File" then return %i[basename dirname extname expand_path join].include?(node.name)
          end
        end
        if !source || source.is_a?(Prism::SelfNode)
          return false unless separate
          if node.name == :Array && (args = node.arguments) && args.arguments.one?
            return callback_data?(args.arguments.first, separate)
          end
          return !node.arguments && separate.call(node.name)
        end
        if separate && source.is_a?(Prism::CallNode) && %i[headers env].include?(source.name) && %i[[] fetch].include?(node.name)
          key = node.arguments&.arguments&.first
          return separate.call(key.name) if key.is_a?(Prism::ConstantReadNode) && node.arguments&.arguments&.one?
        end
        return false unless node.arguments&.arguments.to_a.all? { callback_data?(_1) }

        # Request headers expose the Rails environment, including the
        # controller itself. Keep only ordinary HTTP field names.
        if separate && source.is_a?(Prism::CallNode) && %i[headers env].include?(source.name) && !source.arguments && !source.block
          first = node.arguments&.arguments&.first
          return separate.call(:params) && %i[[] fetch].include?(node.name) && (first.is_a?(Prism::StringNode) || first.is_a?(Prism::SymbolNode)) && first.unescaped.match?(/\A[a-zA-Z0-9_-]+\z/)
        end
        if separate && source.is_a?(Prism::CallNode) && (source.receiver.nil? || source.receiver.is_a?(Prism::SelfNode)) && !source.arguments && !source.block
          return separate.call(:params) if %i[session flash cookies].include?(source.name) && %i[[] fetch dig to_h to_hash].include?(node.name)
          return separate.call(:params) if source.name == :request && %i[headers params parameters query_parameters path_parameters request_parameters].include?(node.name)
          return true if source.name == :request && %i[path path_info fullpath original_fullpath url original_url host port query_string request_method remote_ip user_agent referer referrer content_type media_type protocol port_string subdomain domain host_with_port].include?(node.name)
        end
        DATA_READERS.include?(node.name) && callback_data?(source, separate)
      else false
      end
    end
    private_class_method :callback_data?

    # Passing self to a helper does not let it escape when the only
    # use of the argument is a presence test. Still visit the helper.
    #: (Assigned::Code, String, Symbol) -> bool
    def self.observer?(code, target, name)
      method = code.find(target, name)&.last&.node or return false
      params = method.parameters
      return false unless params && params.compact_child_nodes.one? && (arg = params.requireds.first).is_a?(Prism::RequiredParameterNode)
      body = method.body
      return false unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      call.is_a?(Prism::CallNode) && %i[present? blank? nil?].include?(call.name) && !call.arguments && !call.block &&
        (read = call.receiver).is_a?(Prism::LocalVariableReadNode) && read.name == arg.name && !code.may_define?(call.name)
    end
    private_class_method :observer?

    # Only a single literal return supplies a known collection. Never
    # run an application method to find out what it returns.
    #: (Assigned::Code, String, Symbol, bool) -> bool
    def self.literal_binding?(code, target, name, parameters)
      definition = code.find(target, name)&.last or return false
      body = definition.node.body
      body.is_a?(Prism::StatementsNode) && body.body.one? && callback_data?(body.body.first, ->(reader) { reader == :params && parameters })
    end
    private_class_method :literal_binding?

    #: (Prism::Node?, Symbol) -> bool
    def self.receiver_rooted_at?(node, name)
      return receiver_rooted_at?(node.receiver, name) if node.is_a?(Prism::CallNode)

      node.is_a?(Prism::InstanceVariableReadNode) && node.name == name
    end
    private_class_method :receiver_rooted_at?

    # Mutating the contents of a literal array does not turn the array
    # itself into self. This evidence only covers sends without a block.
    #: (Array[String], Assigned::Code, String, Symbol, Set[String]) -> bool
    def self.container_receiver?(texts, code, target, name, controllers)
      unless name.to_s.start_with?("@")
        definition = code.find(target, name)&.last or return false
        body = definition.node.body
        return false unless body.is_a?(Prism::StatementsNode) && body.body.one? &&
                            (read = body.body.first).is_a?(Prism::InstanceVariableReadNode)
        name = read.name
      end
      literal_receiver?(texts, name, false, target, controllers, code, container: true)
    end
    private_class_method :container_receiver?

    # A literal container cannot be the controller itself. Check every
    # write and require literal contents. Reject reads that can pass
    # the container to another writer before a symbol block iterates.
    #: (Array[String], Symbol, bool, String?, Set[String], Assigned::Code, ?container: bool) -> bool
    def self.literal_receiver?(texts, name, parameters, target, controllers, code, container: false)
      data = ->(reader) { reader == :params && parameters } #: ^(Symbol) -> bool
      written = false
      texts.each do |text|
        next unless text.include?(name.to_s.delete_prefix("@"))
        return false if text.match?(/\b(?:attr_accessor|attr_writer|instance_variable_set)\b/)

        pending = [] #: Array[[Prism::Node, Prism::Node?, Prism::Node?]]
        Trees.parse(text).value.statements.body.each do |statement|
          if target && statement.is_a?(Prism::ClassNode) && statement.constant_path.is_a?(Prism::ConstantReadNode)
            other = "::#{statement.constant_path.name}"
            next if controllers.include?(other) && !code.chain(target).include?(other) && !code.chain(other).include?(target)
          end
          pending << [statement, nil, nil]
        end
        while (pair = pending.pop)
          node, parent, outer = pair
          if container && (node.is_a?(Prism::CallNode) || node.is_a?(Prism::InstanceVariableReadNode))
            node.compact_child_nodes.each { pending << [_1, node, parent] }
            next
          end
          case node
          when Prism::DefNode
            # The final assignment can return the field, including
            # through a branch. A caller can store or mutate that alias.
            if !container && (body = node.body).is_a?(Prism::StatementsNode) && (last = body.body.last)
              returns_field = last.breadth_first_search do |part|
                (part.is_a?(Prism::InstanceVariableWriteNode) || part.is_a?(Prism::InstanceVariableOrWriteNode)) && part.name == name
              end
              if returns_field
                reader = node.name
                return false if texts.any? do |source|
                  source.include?(reader.to_s) && Trees.parse(source).value.breadth_first_search do |use|
                    (use.is_a?(Prism::CallNode) && use.name == reader) || (use.is_a?(Prism::SymbolNode) && use.unescaped == reader.to_s)
                  end
                end
              end
            end
          when Prism::ParenthesesNode
            # Preserve the consumer of an assignment through grouping.
            # Parentheses do not discard the assigned object.
            if (group = node.body).is_a?(Prism::StatementsNode)
              group.body.each { |part| pending << [part, parent, outer] }
              next
            end
          when Prism::CallNode
            # A block can mutate an inner collection through its parameter.
            if (passed = node.block).is_a?(Prism::BlockNode) && receiver_rooted_at?(node.receiver, name)
              inner = passed.compact_child_nodes.dup
              while (child = inner.pop)
                return false if child.is_a?(Prism::SelfNode)
                if child.is_a?(Prism::CallNode) && (%i[itself controller_instance].include?(child.name) || COLLECTION_WRITES.include?(child.name))
                  return false
                end
                inner.concat(child.compact_child_nodes)
              end
            end
            # Reading a nested item can expose a mutable child. Follow
            # selections back to the field before allowing another use.
            next_read = parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) &&
                        (DATA_READERS.include?(parent.name) || %i[each map collect select reject filter filter_map sort_by any? all? none? one?].include?(parent.name))
            if !next_read && %i[first last [] fetch dig values].include?(node.name)
              return false if receiver_rooted_at?(node.receiver, name)
            end
          when Prism::InstanceVariableReadNode
            next unless node.name == name
            return false unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
            return false unless parent.arguments&.arguments.to_a.all? { callback_data?(_1) }
            return false unless (outer.is_a?(Prism::StatementsNode) && !parent.block && !parent.arguments) || DATA_READERS.include?(parent.name) || %i[each map collect select reject filter filter_map sort_by clear any? all? none? one?].include?(parent.name)
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
            if node.name == name
              if container
                value = node.value
                empty_set = value.is_a?(Prism::CallNode) && value.name == :new && !value.arguments && !value.block &&
                            (constant = value.receiver).is_a?(Prism::ConstantReadNode) && constant.name == :Set &&
                            texts.none? { _1.match?(/\b(?:(?:class|module)\s+(?:::)?(?:\w+::)*Set\b|Set\s*(?:=|\.new\s*=)|def\s+Set\.new\b)/) }
                return false unless empty_set || value.is_a?(Prism::ArrayNode) || value.is_a?(Prism::HashNode)
                written = true
                pending << [node.value, node, parent]
                next
              end
              # An assignment is also an expression. Reject passing its
              # result to a writer or retaining a second mutable alias.
              unless parent.is_a?(Prism::StatementsNode)
                return false unless parent.is_a?(Prism::CallNode) && parent.receiver &&
                                    (DATA_READERS.include?(parent.name) || %i[each map collect select reject filter filter_map sort_by any? all? none? one?].include?(parent.name))
              end
              value = node.value
              if value.is_a?(Prism::CallNode) && %i[dup clone].include?(value.name) && !value.arguments && !value.block &&
                 (source = value.receiver).is_a?(Prism::InstanceVariableReadNode) && source.name == name
                next
              end
              return false unless callback_data?(value, data)

              written = true
            end
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            return false if node.name == name
          end
          node.compact_child_nodes.each { pending << [_1, node, parent] }
        end
      end
      written
    end
    private_class_method :literal_receiver?

    # A direct send to the sole element parameter is the block form
    # of map(&:name). Only skip that send, never its siblings.
    #: (Prism::BlockNode) -> Prism::CallNode?
    def self.element_send(block)
      params = block.parameters
      return unless params.is_a?(Prism::BlockParametersNode) && (list = params.parameters)
      return unless list.compact_child_nodes.one? && (parameter = list.requireds.first).is_a?(Prism::RequiredParameterNode)

      body = block.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      return unless call.is_a?(Prism::CallNode) && !call.block && !call.arguments
      receiver = call.receiver
      call if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == parameter.name
    end
    private_class_method :element_send

    # In a predicate without assignments or nested scopes, every read
    # of the sole block parameter sees an element. Keep visiting the
    # calls: a helper that receives an element may write the controller.
    #: (Prism::BlockNode, Set[Integer]) -> bool
    def self.element_reads(block, elements)
      params = block.parameters
      if params.is_a?(Prism::BlockParametersNode) && (list = params.parameters)
        return false unless list.compact_child_nodes.size == list.requireds.size
        names = list.requireds.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) }
        return false unless names.size == list.requireds.size
      elsif params.is_a?(Prism::NumberedParametersNode)
        names = [:_1]
      end
      body = block.body
      return false unless body.is_a?(Prism::StatementsNode)

      data_reads(body.body.dup, names, elements, true)
    end
    private_class_method :element_reads

    # A write, a new scope or an unrecognized expression invalidates the
    # entire scan. Only mark reads after checking every reachable arm.
    #: (Array[Prism::Node], Array[Symbol]?, Set[Integer], bool) -> bool
    def self.data_reads(nodes, names, elements, implicit)
      reads = [] #: Array[Integer]
      while (node = nodes.pop)
        case node
        when Prism::LocalVariableReadNode
          reads << node.object_id if names&.include?(node.name)
        when Prism::ItLocalVariableReadNode
          reads << node.object_id if implicit
        when Prism::IfNode, Prism::UnlessNode, Prism::NextNode, Prism::CallNode, Prism::ArgumentsNode, Prism::AndNode, Prism::OrNode, Prism::ParenthesesNode, Prism::StatementsNode, Prism::ArrayNode
          nodes.concat(node.compact_child_nodes)
        when Prism::ConstantReadNode, Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::InstanceVariableReadNode
          next
        else return false
        end
      end
      reads.each { elements << _1 }
      !reads.empty?
    end
    private_class_method :data_reads

    # Rails may hand the block the controller, so a call on a local counts as
    # one on self.
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    # @rbs found: Set[Symbol?]
    #: (Prism::BlockNode | Prism::LambdaNode, Set[Symbol?], ^(Symbol, ?Symbol) -> bool) -> void
    def self.in_callback(block, found, separate)
      elements = Set.new #: Set[Integer]
      # A local immediately bound to a literal can be consumed by the
      # next statement without a call intervening.
      if (body = block.body).is_a?(Prism::StatementsNode)
        body.body.each_cons(2).with_index do |pair, index|
          first, second = pair
          next unless first.is_a?(Prism::LocalVariableWriteNode) && callback_data?(first.value, separate)
          data_reads(body.body.drop(index + 1), [first.name], elements, false)
          if second.is_a?(Prism::CallNode) && !second.block && (args = second.arguments) && args.arguments.one? &&
             (read = args.arguments.first).is_a?(Prism::LocalVariableReadNode) && read.name == first.name &&
             (!second.receiver || callback_data?(second.receiver, separate) || second.receiver.slice == "Rails.logger")
            elements << read.object_id
          end
          next unless second.is_a?(Prism::CallNode) && !second.arguments && (local = second.receiver).is_a?(Prism::LocalVariableReadNode)
          next unless local.name == first.name && (passed = second.block).is_a?(Prism::BlockArgumentNode) && passed.expression.is_a?(Prism::SymbolNode)
          elements << second.object_id if %i[each map collect select reject sort_by].include?(second.name)
        end
      end
      pending = block.compact_child_nodes.dup #: Array[Prism::Node]
      while (node = pending.pop)
        pending.concat(node.compact_child_nodes)
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          found << node.name
        when Prism::CallNode
          next if elements.include?(node.object_id)

          held = [Prism::SelfNode, Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode]
          if node.arguments&.arguments&.any? { held.include?(_1.class) && !elements.include?(_1.object_id) }
            found << nil unless !node.receiver && !node.block && node.arguments&.arguments&.one? && separate.call(node.name, :argument)
          end
          receiver = node.receiver
          next if receiver && elements.include?(receiver.object_id) && !node.block

          if !node.block && !node.arguments && %i[clear empty? size length].include?(node.name)
            if receiver.is_a?(Prism::InstanceVariableReadNode) ||
               (receiver.is_a?(Prism::CallNode) && !receiver.receiver && !receiver.arguments && !receiver.block)
              next if separate.call(receiver.name, :receiver)
            end
          end
          # A logger receives the message, not the action. Never infer
          # anything about elements yielded to a block from this fact.
          if !node.block && receiver.is_a?(Prism::CallNode) && !receiver.block && !receiver.arguments &&
             receiver.name == :logger && (owner = receiver.receiver) &&
             (owner.is_a?(Prism::ConstantReadNode) || owner.is_a?(Prism::ConstantPathNode)) && owner.slice.delete_prefix("::") == "Rails"
            next
          end
          # The method on a request object is not a controller call.
          # Still visit the receiver, arguments and body of any block.
          if receiver.is_a?(Prism::CallNode) && (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode)) &&
             REQUEST_READERS.include?(receiver.name) && !receiver.arguments && !receiver.block && !node.block
            next
          end
          # A symbol block on a literal collection runs on the elements.
          # An array containing self or an unknown value can call a writer.
          if callback_data?(receiver, separate)
            next unless (passed = node.block)
            if %i[any? all? none? one? each map collect select reject filter filter_map sort_by].include?(node.name) && !node.arguments
              next if passed.is_a?(Prism::BlockArgumentNode) && passed.expression.is_a?(Prism::SymbolNode)
              next if passed.is_a?(Prism::BlockNode) && element_reads(passed, elements)
              if passed.is_a?(Prism::BlockNode) && (send_node = element_send(passed))
                elements << send_node.object_id
                next
              end
            end
          end

          # A symbol passed to tap can call a writer on self. A receiver
          # such as itself can also return the controller.
          if (passed = node.block).is_a?(Prism::BlockArgumentNode)
            found << literal_name(passed.expression)
          end

          next if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
          next if receiver.is_a?(Prism::CallNode) && receiver.name == :new &&
                  (receiver.receiver.is_a?(Prism::ConstantReadNode) || receiver.receiver.is_a?(Prism::ConstantPathNode))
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
      # @rbs @nameless: Hash[[String?, String? | :block | Facts::ActionCallback], Set[Symbol?]]?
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


      #: (Assigned::Code, Hash[Symbol, Array[[String, Prism::DefNode]]], Array[Facts::Controller], String, Symbol, ?seen: Set[[String, Symbol]], ?written: Set[[String, Integer, String]], ?truths: Set[[String, Integer, Integer, String]], ?unwalked: Set[Symbol?], ?callbacks: Set[Symbol], ?blocks: HeldBlocks?, ?outside: OutsideWrites?, ?replaceable: Set[[String, Integer]], ?made: ^(String, Symbol) -> bool, ?kin: KinDefs?, ?ways_known: (^(String, Symbol, String) -> bool)?, ?after: bool, ?strays: Strays?, ?sets: Hash[[Integer, Array[String]], Array[String]], ?by_name: ^(String) -> Array[Integer], ?nameless: Hash[[String?, String? | :block | Facts::ActionCallback], Set[Symbol?]]?) -> void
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
        written_type(page.found, write, writes) if page.calls.all? { _1.location.start_offset > write.location.end_offset }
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

          # A condition can write even when the named callback never runs.
          return nil if callback.conditional && @nameless && !harmless?(host, callback)

          method = callback.method
          next if method.nil? && harmless?(host, callback)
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
      # does too. Blocks and conditions may write it as well. The block
      # of `allow_browser`, which a new application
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
        running.drop(last + 1).all? do |callback|
          next false if callback.conditional && @nameless && !harmless?(controller, callback)

          method = callback.method
          method ? guarding.include?(callback) || (answered?(controller, method) && !writes?(controller.name, method.to_sym)) : harmless?(controller, callback)
        end
      end

      # Whether no callback without a name can write the variable. No type
      # stands on this: the app's facts do not say which text a block is.
      #: (Facts::Controller, Facts::ActionCallback) -> bool
      def harmless?(controller, callback)
        method = callback.method
        effects = @nameless or return false
        if (registered = effects[[controller.name, callback]])
          return preserves?(controller, registered)
        end

        family = @code.chain(controller.name)
        effects.all? do |(owner, filter), names|
          next true if filter.is_a?(Facts::ActionCallback)
          next true if filter == :block ? method : filter && filter != method
          next true if owner && !family.include?(owner)

          preserves?(controller, names)
        end
      end

      #: (Facts::Controller, Set[Symbol?]) -> bool
      def preserves?(controller, names)
        return false if names.any? { |name| name && REQUEST_READERS.include?(name) && (@code.find(controller.name, name) || @modules.key?(name)) }

        names.none? { _1.nil? || _1 == @name || writes?(controller.name, _1) }
      end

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
