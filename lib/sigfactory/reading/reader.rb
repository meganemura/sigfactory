# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "body"
require_relative "classes"
require_relative "constants"
require_relative "signed"
require_relative "sources"
require_relative "values"
require_relative "writes"

module Sigfactory
  module Reading
    # What a method gives and what an instance variable holds, read from the
    # texts that the booted app runs, its libraries' included.
    #
    # A call goes to every method that a class of its receiver, or one below
    # it, answers with; the answer is all that their bodies give. The bodies
    # are read again until no value grows, so a method that calls itself needs
    # no rule. Whatever the texts do not show is unknown, and so is all that
    # it reaches: nothing is dropped as code that no run comes to.
    class Reader
      # More bodies than these at one call, or in one answer, are not read.
      BODIES = 12 #: Integer
      # A method that more classes than these below the receiver answer with is
      # read with the whole receiver as self.
      SELVES = 4 #: Integer
      READINGS = 4000 #: Integer
      ROUNDS = 20 #: Integer
      SENDS = Writes::SENDS #: Array[Symbol]
      RECORD = "ActiveRecord::Base" #: String
      # The methods that a line may call that gives a constant of a library its
      # value: arithmetic, and `freeze`, which gives its receiver back.
      LOADED = %i[+ - * / ** % << >> | & -@ freeze].freeze #: Array[Symbol]
      # The classes whose library makes objects with allocate on a class that
      # its text does not show: a record that a query loads, and a connection
      # in a test of Action Cable.
      ALLOCATED = [RECORD, "ActionCable::Connection::Base"].freeze #: Array[String]
      # Calls whose block may run on another object, or later.
      REBINDS = %i[
        new proc lambda send public_send __send__ define_method define_singleton_method instance_exec instance_eval class_exec
        module_exec class_eval module_eval
      ].freeze #: Array[Symbol]

      # The bodies of the last answer.
      attr_reader :used #: Set[Entry]
      attr_reader :classes #: Classes
      attr_reader :signed #: Signed

      # @rbs @classes: Classes
      # @rbs @signed: Signed
      # @rbs @sources: Sources
      # @rbs @writes: Writes
      # @rbs @constants: Constants
      # @rbs @naming: Array[String] -- the constants whose lines are being read
      # @rbs @held: Set[[String, bool, Symbol]]
      # @rbs @held_variables: Set[[String, Symbol]]
      # @rbs @replaced: ^(Entry, Set[Atom]) -> (:late | :signed)?
      # @rbs @standard: String
      # @rbs @withdrawn: Set[Symbol]
      # @rbs @bodies: Hash[untyped, Body]
      # @rbs @seen: Set[untyped]
      # @rbs @open: Set[untyped] -- the bodies that are being read
      # @rbs @used: Set[Entry]
      # @rbs @written: Hash[Prism::Node, Unknown | Set[Atom]]
      # @rbs @moved: bool
      # @rbs @done: Hash[untyped, Body] -- the bodies of the answers that came to an end
      # @rbs @settled: Hash[Prism::Node, Unknown | Set[Atom]] -- what they write
      # @rbs @lost: Hash[untyped, Unknown] -- the bodies of an unknown value
      # @rbs @lost_writes: Hash[Prism::Node, Unknown]
      # @rbs @answers: Hash[[Atom, Symbol, String?], Unknown | Hash[Entry, Set[Atom]]]

      # @rbs classes: Classes
      # @rbs signed: Signed
      # @rbs sources: Sources
      # @rbs writes: Writes
      # @rbs constants: Constants
      # @rbs held: Set[[String, bool, Symbol]] -- the methods whose body another rule does not trust
      # @rbs held_variables: Set[[String, Symbol]]
      # @rbs standard: String -- the folder of Ruby's own library
      # @rbs withdrawn: Set[Symbol] -- the premises that do not hold (Premises)
      # @rbs &replaced: (Entry, Set[Atom]) -> (:late | :signed)? -- why its body is not read on the value: code of the app may put another method in its place, or its signature speaks for it
      #: (Classes, Signed, Sources, Writes, Constants, ?held: Set[[String, bool, Symbol]], ?held_variables: Set[[String, Symbol]], ?standard: String, ?withdrawn: Set[Symbol]) { (Entry, Set[Atom]) -> (:late | :signed)? } -> void
      def initialize(classes, signed, sources, writes, constants, held: Set.new, held_variables: Set.new, standard: RbConfig::CONFIG["rubylibdir"].to_s, withdrawn: Set.new, &replaced)
        @withdrawn = withdrawn
        @classes = classes
        @signed = signed
        @sources = sources
        @writes = writes
        @constants = constants
        @naming = []
        @held = held
        @held_variables = held_variables
        @standard = standard
        @replaced = replaced
        @bodies = {}
        @seen = Set.new
        @open = Set.new
        @used = Set.new
        @done = {}
        settled = {} #: Hash[Prism::Node, Unknown | Set[Atom]]
        @settled = settled.compare_by_identity
        @lost = {}
        lost_writes = {} #: Hash[Prism::Node, Unknown]
        @lost_writes = lost_writes.compare_by_identity
        @answers = {}
        forget
        @moved = false
      end

      # What the method gives on an object of the class, or on the class
      # itself, whatever it is called with.
      # @rbs owner: String
      # @rbs itself: bool
      # @rbs name: Symbol
      # @rbs given: Given?
      #: (String, bool, Symbol, ?given: Given?) -> (Unknown | Set[Atom])
      def result(owner, itself, name, given: nil)
        on = Set[Atom.new(itself: itself, name: owner, exact: false)]
        # Each class that has a module may write the method over, and a class
        # that comes later may not.
        own = @classes.answer(owner, itself, name) unless itself || @classes.class?(owner)
        settle do
          value = call(on, name, given, :any)
          own ? Values.join(value, run(own, on, given, :any)) : value
        end
      end

      # What a variable of the class's objects holds.
      # @rbs owner: String
      # @rbs name: Symbol
      #: (String, Symbol) -> (Unknown | Set[Atom])
      def variable(owner, name)
        settle { held(name, Set[Atom.new(itself: false, name: owner, exact: false)]) }
      end

      # @rbs &: () -> (Unknown | Set[Atom])
      #: () { () -> (Unknown | Set[Atom]) } -> (Unknown | Set[Atom])
      def settle(&)
        @bodies = {}
        @used = Set.new
        forget
        ROUNDS.times do
          @seen = Set.new
          @open = Set.new
          @moved = false
          value = yield
          return value if value.is_a?(Unknown)
          next if @moved

          # No value of the bodies of this round can grow, whatever is asked
          # next. One that an early round alone read may have more to come.
          @done.update(@bodies.select { |key, _| @seen.include?(key) })
          @settled.update(@written)
          return value
        end
        Values.unknown("no end of the rounds")
      rescue SystemStackError
        Values.unknown("too deep")
      end
      private :settle

      # Keeps what an answer that came to an end wrote: a variable that another
      # one read on the way to an unknown value may have more to come.
      #: () -> void
      def forget
        written = {} #: Hash[Prism::Node, Unknown | Set[Atom]]
        @written = written.compare_by_identity.update(@settled)
      end
      private :forget

      # Says that a value grew, so that the bodies are read once more.
      #: () -> void
      def move = @moved = true

      # The value of a call on a receiver.
      # @rbs on: Unknown | Set[Atom]
      # @rbs name: Symbol
      # @rbs given: Given?
      # @rbs block: Block | :any | nil
      # @rbs after: String?
      #: (Unknown | Set[Atom], Symbol, Given?, (Block | :any)?, ?after: String?) -> (Unknown | Set[Atom])
      def call(on, name, given, block, after: nil)
        return on if on.is_a?(Unknown)

        reached = reached(on, name, after)
        return reached if reached.is_a?(Unknown)

        reached.reduce(Values::NONE) do |all, (entry, (atoms, narrow))|
          value = run(entry, atoms, given, block, self_of: narrow)
          # A signature speaks of the method that it was read from, never of
          # the one that answers in its place.
          value = @signed.said(atoms, name) || value if value.is_a?(Unknown) && after.nil? && @replaced.call(entry, atoms) != :late
          all = Values.join(all, value)
          return all if all.is_a?(Unknown)

          all
        end
      end

      # The methods that a call may reach, each with the receivers whose call
      # reaches it and what self is in it.
      # @rbs on: Set[Atom]
      # @rbs name: Symbol
      # @rbs after: String?
      #: (Set[Atom], Symbol, String?) -> (Unknown | Hash[Entry, [Set[Atom], Set[Atom]]])
      def reached(on, name, after)
        found = {} #: Hash[Entry, [Set[Atom], Set[Atom]]]
        on.each do |atom|
          entries = @answers[[atom, name, after]] ||= answers(atom, name, after)
          return entries if entries.is_a?(Unknown)

          entries.each do |entry, narrow|
            atoms, all = found[entry] ||= [Set.new, Set.new]
            atoms << atom
            all.merge(narrow)
          end
          return Values.unknown("#{name} has more than #{BODIES} bodies") if found.size > BODIES
        end
        found
      end
      private :reached

      # The methods that a call on the atom may reach, each with what self is
      # in it.
      # @rbs atom: Atom
      # @rbs name: Symbol
      # @rbs after: String?
      #: (Atom, Symbol, String?) -> (Unknown | Hash[Entry, Set[Atom]])
      def answers(atom, name, after)
        return Values.unknown("a value of any class") if Values.object_of?(atom, Values::ROOTS) && !atom.exact
        return Values.unknown("a class no text names") if Values.object_of?(atom, %w[Class Module])
        return Values.unknown("a copy of a class") if atom.itself && %i[dup clone].include?(name)

        classes = @classes.of(atom)
        return Values.unknown("no class of #{atom.name}") if classes.empty?

        found = {} #: Hash[Entry, Array[[String, bool]]]
        classes.each do |owner, itself|
          entry = @classes.answer(owner, itself, name, after: after)
          if entry.nil?
            # nil raises on a name it lacks, so nothing comes back from there,
            # unless code that runs later gives it one.
            missing = @classes.answer(owner, false, :method_missing) if owner == "NilClass" && !itself
            next if missing && missing.owner == "BasicObject" && [missing, missing.with(name: name)].none? { @replaced.call(_1, Set[atom]) }

            return Values.unknown("no method #{name} on #{owner}")
          end
          (found[entry] ||= []) << [owner, itself]
          return Values.unknown("#{name} has more than #{BODIES} bodies") if found.size > BODIES
        end
        found.to_h { |entry, holders| [entry, narrowed(atom, entry, holders)] }
      end
      private :answers

      # What self is in a method that a call on the atom reaches: the atom,
      # where the method stands above it, and else the classes below it whose
      # objects answer with the method. A body of SafeBuffer that a String may
      # reach calls what SafeBuffer alone has.
      # @rbs atom: Atom
      # @rbs entry: Entry
      # @rbs holders: Array[[String, bool]] -- the classes below the atom that answer with it
      #: (Atom, Entry, Array[[String, bool]]) -> Set[Atom]
      def narrowed(atom, entry, holders)
        whole = Set[atom] #: Set[Atom]
        return whole if holders.include?([atom.name, atom.itself]) || @classes.ancestors(atom.name, atom.itself).include?(entry.itself ? "<#{entry.owner}>" : entry.owner)

        names = holders.to_set
        tops = holders.reject { |name, itself| @classes.ancestors(name, itself).any? { |above| above != name && above != "<#{name}>" && names.include?([itself ? above.delete_prefix("<").delete_suffix(">") : above, itself]) } }
        tops.size > SELVES ? whole : tops.to_set { |name, itself| Atom.new(itself: itself, name: name, exact: @classes.single?(name)) }.freeze
      end
      private :narrowed

      # @rbs entry: Entry
      # @rbs asked: Set[Atom] -- the receivers of the call
      # @rbs given: Given?
      # @rbs block: Block | :any | nil
      # @rbs self_of: Set[Atom] -- those of them that the method runs on
      #: (Entry, Set[Atom], Given?, (Block | :any)?, ?self_of: Set[Atom]) -> (Unknown | Set[Atom])
      def run(entry, asked, given, block, self_of: asked)
        on = self_of
        return Values.unknown("code of the app may answer #{entry.name} in place of #{entry.owner}'s") if @replaced.call(entry, asked)
        return made(on) if entry.name == :new && !textual?(entry) && (entry.owner == "Class" && !entry.itself || entry.owner == "String" && entry.itself)

        unless textual?(entry)
          if entry.owner == "Kernel" || entry.owner == "BasicObject"
            return classes_of(on) if entry.name == :class
            return Values.unknown("what ends a loop") if entry.name == :loop
            return Values.unknown("a computed name") if SENDS.include?(entry.name)
          end
          return call(on, :to_s, Given.new(positional: [], keywords: {}), nil) if entry.owner == "Exception" && entry.name == :message
          return @signed.result(entry, on, given, block)
        end
        if standard?(entry)
          value = @signed.result(entry, on, given, block)
          return value unless value.is_a?(Unknown)
        end
        read(entry, on, given, block)
      end
      private :run

      # Whether the method has a text that shows what it does.
      # @rbs entry: Entry
      #: (Entry) -> bool
      def textual?(entry)
        place = entry.place
        place.is_a?(Array) && !place[0].start_with?("<internal:")
      end

      # @rbs entry: Entry
      #: (Entry) -> bool
      def standard?(entry)
        place = entry.place
        place.is_a?(Array) && place[0].start_with?("#{@standard}/")
      end
      private :standard?

      # The objects that `new` makes: of each class below too. A record has no
      # row yet, and what the signatures say of one that has does not hold.
      # @rbs on: Set[Atom]
      #: (Set[Atom]) -> (Unknown | Set[Atom])
      def made(on)
        found = on.select(&:itself).map { _1.with(itself: false) }.to_set.freeze
        return Values.unknown("new of any class") unless found.size == on.size

        found.any? { @classes.ancestors(_1.name, false).include?(RECORD) } ? Values.unknown("a record with no row") : found
      end
      private :made

      # @rbs on: Set[Atom]
      #: (Set[Atom]) -> Set[Atom]
      def classes_of(on)
        on.map { |atom| atom.itself ? Atom.new(itself: false, name: @classes.class?(atom.name) ? "Class" : "Module", exact: true) : atom.with(itself: true) }.to_set.freeze
      end
      private :classes_of

      # The value that the text of a method gives.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs given: Given?
      # @rbs block: Block | :any | nil
      # @rbs writes: bool -- whether it is read for what it writes
      #: (Entry, Set[Atom], Given?, (Block | :any)?, ?writes: bool) -> (Unknown | Set[Atom])
      def read(entry, on, given, block, writes: false)
        return Values.unknown("a guard holds #{entry.owner}##{entry.name}") if @held.include?([entry.owner, entry.itself, entry.name])

        place = entry.place
        return Values.unknown("#{entry.name} has no text") unless place.is_a?(Array)

        found = @sources.at(place)
        case found
        when Unknown then return found
        when Sources::Reads
          @used << entry
          return held(found.variable, on)
        when Sources::Forwards
          @used << entry
          return forwarded(found, on, entry.name, given, block)
        end
        key = [entry, on, given, block]
        done = @done[key]
        @used << entry if done
        return done.value if done

        # A value can only grow, and nothing is more than an unknown one.
        lost = @lost[key] unless writes
        return lost if lost

        body = @bodies[key]
        return body.value if body && @seen.include?(key)
        return Values.unknown("more than #{READINGS} bodies") if @bodies.size > READINGS

        @seen << key
        @used << entry
        body ||= (@bodies[key] = Body.new(self, entry, found, on, given, block))
        @open << key
        body.read
        @open.delete(key)
        value = body.value
        @lost[key] = value if value.is_a?(Unknown)
        value
      end
      private :read

      # @rbs found: Sources::Forwards
      # @rbs on: Set[Atom]
      # @rbs name: Symbol
      # @rbs given: Given?
      # @rbs block: Block | :any | nil
      #: (Sources::Forwards, Set[Atom], Symbol, Given?, (Block | :any)?) -> (Unknown | Set[Atom])
      def forwarded(found, on, name, given, block)
        to = if found.to.match?(/\A@\w+\z/) then held(found.to.to_sym, on)
        elsif found.to.match?(/\A[a-z_]\w*\z/) then call(on, found.to.to_sym, Given.new(positional: [], keywords: {}), nil)
        else Values.unknown("a forwarder to #{found.to}")
        end
        return to if to.is_a?(Unknown)
        return call(to, name, given, block) unless found.optional && Values.nilable?(to)

        Values.join(call(Values.some(to), name, given, block), Values::NIL)
      end
      private :forwarded

      # What a variable of the objects holds: every write of the name that
      # may land on them, and nil where one may be read before.
      # @rbs name: Symbol
      # @rbs on: Set[Atom]
      #: (Symbol, Set[Atom]) -> (Unknown | Set[Atom])
      def held(name, on)
        classes = on.flat_map { @classes.of(_1) }.uniq
        line = classes.flat_map { @classes.ancestors(_1, _2) }.to_set
        holder = line.find { @held_variables.include?([_1.delete_prefix("<").delete_suffix(">"), name]) }
        return Values.unknown("a guard holds #{name} of #{holder}") if holder

        said = @signed.variable(classes, name)
        return said if said

        # The text of such a writer need not show the name.
        return Values.unknown("#{name} has a writer") if line.any? { @classes.writer?(_1, name) }
        return Values.unknown("compiled code may write #{name}") if @writes.compiled?(name, line)
        return Values.unknown("a loader may write #{name}") if @withdrawn.include?(:restored) || @writes.revived?
        return Values.unknown("a library may write #{name} by a name of the app's") if @writes.handed?(name, line)

        found = @writes.of(name).reduce(Values::NONE) do |all, site|
          next all unless site.on.nil? || line.include?(site.on)

          value = Values.join(all, written(name, site))
          return value if value.is_a?(Unknown)

          value
        end
        classes.all? { |owner, itself| !itself && born?(owner, name) } ? found : Values.join(found, Values::NIL)
      end

      # The value that one site writes.
      # @rbs name: Symbol
      # @rbs site: Writes::Site
      #: (Symbol, Writes::Site) -> (Unknown | Set[Atom])
      def written(name, site)
        definition = site.definition
        on = site.on
        why = case site.kind
        when :writer then "has a writer"
        when :named then "is written by its name"
        when :computed then "may be written by a computed name (#{File.basename(site.path)})"
        end
        why ||= "is written where no class shows (#{File.basename(site.path)})" unless on
        why ||= "is written outside a def" unless definition
        return Values.unknown("#{name} #{why}") if why || on.nil? || definition.nil?

        itself = on.start_with?("<")
        owner = itself ? on[1..-2].to_s : on
        entry = Entry.new(owner: owner, itself: itself, name: definition.name, place: [site.path, definition.location.start_line, definition.name])
        on_it = Set[Atom.new(itself: itself, name: owner, exact: false)]
        lost = @lost_writes[site.node]
        return lost if lost

        read(entry, on_it, nil, :any, writes: true)
        value = @written.fetch(site.node, nil)
        if value.nil?
          # The def is being read, as where `@count += 1` asks what @count
          # holds, and the next round knows what this one wrote.
          return Values.unknown("#{name} is written in a def that is not read (#{definition.name})") unless @open.include?([entry, on_it, nil, :any])

          move
          return Values::NONE
        end

        value.is_a?(Unknown) ? @lost_writes[site.node] = Values.unknown("#{name}: #{value.why}") : value
      end
      private :written

      # Keeps what a write of a variable gave.
      # @rbs node: Prism::Node
      # @rbs value: Unknown | Set[Atom]
      #: (Prism::Node, Unknown | Set[Atom]) -> void
      def write(node, value)
        before = @written.fetch(node, nil)
        now = before ? Values.join(before, value) : value
        move if before.nil? || Values.moved?(now, before)
        @written[node] = now
      end

      # Whether every initialize of the class surely writes the variable
      # before any code can see the object.
      # @rbs owner: String
      # @rbs name: Symbol
      #: (String, Symbol) -> bool
      def born?(owner, name)
        return false if @withdrawn.include?(:allocated) || @writes.allocated?(owner) || @classes.ancestors(owner, false).intersect?(ALLOCATED)

        after = nil #: String?
        BODIES.times do
          entry = @classes.answer(owner, false, :initialize, after: after)
          place = entry&.place
          return false unless entry && place.is_a?(Array)

          found = @sources.at(place)
          return false unless found.is_a?(Sources::Def)
          return false if Sources.any?(found.node) { _1.is_a?(Prism::ReturnNode) }
          # Defaults run before the first assignment in the body.
          return false if found.node.parameters&.then { shows?(_1, name) }

          body = found.node.body
          statements = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
          at = statements.index { |node| (node.is_a?(Prism::InstanceVariableWriteNode) && node.name == name) || node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) }
          return false unless at && statements.take(at).none? { shows?(_1, name) }

          first = statements.fetch(at)
          return !shows?(first.value, name) if first.is_a?(Prism::InstanceVariableWriteNode)
          return false if first.is_a?(Prism::SuperNode) && first.arguments&.then { shows?(_1, name) }

          after = entry.owner
        end
        false
      end
      private :born?

      # Whether the code may read the variable, or run something that sees the
      # object.
      # @rbs node: Prism::Node
      # @rbs name: Symbol
      #: (Prism::Node, Symbol) -> bool
      def shows?(node, name)
        Sources.any?(node) do |each|
          case each
          when Prism::SelfNode, Prism::BlockNode, Prism::BlockArgumentNode, Prism::LambdaNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then true
          when Prism::CallNode then each.receiver.nil?
          when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then each.name == name
          else false
          end
        end
      end
      private :shows?

      # Whether every method that the call may reach runs its block with the
      # self it was written with: Ruby's own by its signature, and one whose
      # body only runs it.
      # @rbs on: Unknown | Set[Atom]
      # @rbs name: Symbol
      # @rbs depth: Integer
      #: (Unknown | Set[Atom], Symbol, ?Integer) -> bool
      def keeps_self?(on, name, depth = 0)
        return false if on.is_a?(Unknown) || depth > 3 || REBINDS.include?(name)

        on.all? do |atom|
          next false if Values.object_of?(atom, %w[Class Module]) || Values::ROOTS.include?(atom.name) && !atom.exact

          classes = @classes.of(atom)
          next false if classes.size > Classes::MANY

          classes.map { @classes.answer(_1, _2, name) }.uniq.all? do |entry|
            next false unless entry
            next @signed.keeps_self?(entry) unless textual?(entry)

            place = entry.place
            found = place.is_a?(Array) ? @sources.at(place) : nil
            found.is_a?(Sources::Def) && only_yields?(found.node, Set[atom], depth)
          end
        end
      end

      # Whether the def does nothing with its block but run it: by yield, by
      # call, or by handing it to such a method of its own.
      # @rbs node: Prism::DefNode
      # @rbs on: Set[Atom]
      # @rbs depth: Integer
      #: (Prism::DefNode, Set[Atom], Integer) -> bool
      def only_yields?(node, on, depth)
        parameters = node.parameters
        name = parameters&.block&.name
        return false if parameters&.block && name.nil?
        return false if parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)

        fine = Set.new.compare_by_identity #: Set[Prism::Node?]
        other = Sources.any?(node.body || node) do |each|
          case each
          when Prism::ForwardingSuperNode, Prism::SuperNode then true
          when Prism::ConstantReadNode then each.name == :Proc
          when Prism::LocalVariableReadNode then each.name == name && !fine.include?(each)
          when Prism::CallNode
            next true if each.receiver.nil? && %i[proc lambda binding].include?(each.name)

            fine << each.receiver if each.name == :call
            handed = each.block
            if handed.is_a?(Prism::BlockArgumentNode) && (each.receiver.nil? || each.receiver.is_a?(Prism::SelfNode)) && keeps_self?(on, each.name, depth + 1)
              fine << handed.expression
            end
            false
          else false
          end
        end
        !other
      end
      private :only_yields?

      # What a constant holds: a class or a module, what the app's signatures
      # say of it, or what the line of a library that writes it gives.
      # @rbs written: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> (Unknown | Set[Atom])
      def constant(written, nesting)
        return Values.unknown("another value may be in #{written}") if @withdrawn.include?(:constants)

        path = @classes.constant(written, nesting)
        return path if path.is_a?(Unknown)
        return Set[Atom.new(itself: true, name: path, exact: true)].freeze if @classes.holds?(path)

        @signed.constant(path) || constant_of_library(path)
      end

      # What the line that writes the constant gives, where the booted app
      # holds such a value.
      # @rbs path: String
      #: (String) -> (Unknown | Set[Atom])
      def constant_of_library(path)
        return Values.unknown("constant #{path}") if @naming.include?(path)

        line = @constants.line(path)
        return line if line.is_a?(Unknown)

        @naming.push(path)
        value = given_by(line.value, line.nesting)
        @naming.pop
        return Values.unknown("constant #{path}: #{value.why}") if value.is_a?(Unknown)

        _, name, itself = @classes.values.fetch(path)
        held = @classes.ancestors(name, false)
        value.any? { _1.itself == itself && (_1.name == name || (!itself && !_1.exact && held.include?(_1.name))) } ? value : Values.unknown("constant #{path} holds another value")
      end
      private :constant_of_library

      # The value of a line that runs while a library loads: a literal, another
      # constant, and what the methods of LOADED give on them. Any other call
      # may have run another method then than the one that answers now.
      # @rbs node: Prism::Node?
      # @rbs nesting: Array[String]
      #: (Prism::Node?, Array[String]) -> (Unknown | Set[Atom])
      def given_by(node, nesting)
        case node
        when Prism::TrueNode then Values::TRUE
        when Prism::FalseNode then Values::FALSE
        when Prism::NilNode then Values::NIL
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.one? ? given_by(body.body.first, nesting) : Values.unknown("more than one line")
        when Prism::ConstantReadNode, Prism::ConstantPathNode then constant(node.slice, nesting)
        when Prism::CallNode
          return Values.unknown("a call of #{node.name} while a library loads") if node.receiver.nil? || node.block || node.safe_navigation? || !LOADED.include?(node.name)

          values = [node.receiver, *(node.arguments&.arguments || [])].map { given_by(_1, nesting) }
          lost = values.find { _1.is_a?(Unknown) }
          lost || call(values.first || Values::NONE, node.name, Given.new(positional: values.drop(1), keywords: {}), nil)
        else
          Body::LITERALS.key?(node.class) ? Values.one(Body::LITERALS.fetch(node.class)) : Values.unknown("a line of another form")
        end
      end
      private :given_by
    end
  end
end
