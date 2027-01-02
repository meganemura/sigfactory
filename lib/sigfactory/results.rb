# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require_relative "argument_answers"
require_relative "block_answers"
require_relative "doubts/captured_self"
require_relative "kept_arguments"

module Sigfactory
  # The result type of each method of the app's own, and the type of each
  # instance variable, from what the checker gave the bodies and the
  # written values of one round. It is pure: it knows no checker, no file,
  # and no Rails. A type it gives is the union of what the checker already
  # accepted, so the checker accepts the body at that type by construction;
  # what it cannot give that way stays untyped, with the reason a person
  # reads in `sigfactory untyped`.
  #
  # Nothing is typed from a call site: a result type never depends on who
  # calls the method.
  module Results
    # A def the checker read, with the type it gave the body ("nil" for no
    # body, "bot" for a body that ends in return), the source text of the
    # expression the body ends with (nil when the body is empty or unknown),
    # and the type of each return value that returns from the def, as the
    # text Steep prints. The owner is absolute ("::Shop::Order"), nil where
    # the def has none. built is true when the value the body ends with, or
    # a value it returns, is a hash the code builds with its keys written
    # out: a literal, or a merge of one.
    Result = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String?
      :name, #: String
      :singleton, #: bool
      :body, #: String
      :input, #: String?
      :body_text, #: String?
      :returns, #: Array[String]
      :built #: bool
    )

    class Result
      # @rbs path: String
      # @rbs line: Integer
      # @rbs owner: String?
      # @rbs name: String
      # @rbs singleton: bool
      # @rbs body: String
      # @rbs input: String?
      # @rbs body_text: String?
      # @rbs returns: Array[String]
      # @rbs built: bool
      #: (path: String, line: Integer, owner: String?, name: String, singleton: bool, body: String, body_text: String?, returns: Array[String], ?input: String?, ?built: bool) -> void
      def initialize(path:, line:, owner:, name:, singleton:, body:, body_text:, returns:, input: nil, built: false) = super
    end

    # A write of an instance variable, with the type of the value. within
    # is the def the write is in, nil at class level; it is not named
    # method, which would hide Object#method. built is true when the value
    # is a hash the code builds with its keys written out, as for Result.
    Assignment = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String?
      :name, #: String
      :type, #: String
      :input, #: String?
      :within, #: String?
      :singleton, #: bool
      :built #: bool
    )

    class Assignment
      # @rbs path: String
      # @rbs line: Integer
      # @rbs owner: String?
      # @rbs name: String
      # @rbs type: String
      # @rbs input: String?
      # @rbs within: String?
      # @rbs singleton: bool
      # @rbs built: bool
      #: (path: String, line: Integer, owner: String?, name: String, type: String, within: String?, singleton: bool, ?built: bool, ?input: String?) -> void
      def initialize(path:, line:, owner:, name:, type:, within:, singleton:, built: false, input: nil) = super
    end

    # A method the skeletons write for a class or module of the app's own.
    # declared is true when a signature the app reads, or one of the app's
    # own files, declares it: that declaration stands, and nothing here
    # writes over it. family holds the other owners of the app's whose
    # method of the name may answer on an object that has this one, and
    # library the owner of a method of the name this one overrides that a
    # signature declares, or that sigfactory writes from elsewhere than
    # the method's body.
    # and that may answer ahead of this one (Overrides).
    Method = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :overloaded, #: bool
      :declared, #: bool
      :family, #: Array[String]
      :library, #: String?
      :replaced, #: String?
      # Where a text takes the method as an object, which it can then run on
      # an object without the module.
      :taken, #: String?
      # What stands above the method, where its `super` looks, and the checker
      # does not see.
      :over, #: String?
      # The members of family that may answer ahead of this method on an
      # object that has it, in place of it: a class below, or a module mixed
      # in ahead. The others stand behind it wherever both are.
      :ahead #: Array[String]
    )

    class Method
      # @rbs owner: String
      # @rbs name: String
      # @rbs singleton: bool
      # @rbs overloaded: bool
      # @rbs declared: bool
      # @rbs family: Array[String]
      # @rbs library: String?
      # @rbs replaced: String?
      # @rbs taken: String?
      # @rbs over: String?
      # @rbs ahead: Array[String]
      #: (owner: String, name: String, singleton: bool, overloaded: bool, declared: bool, family: Array[String], library: String?, ?replaced: String?, ?taken: String?, ?over: String?, ?ahead: Array[String]) -> void
      def initialize(owner:, name:, singleton:, overloaded:, declared:, family:, library:, replaced: nil, taken: nil, over: nil, ahead: family) = super
    end

    # A method that Active Support's delegate makes: on owner, name calls
    # method on the target that `to:` names, and returns what it returns.
    # allow_nil is true where it returns nil for a nil target, false where
    # it raises then, and nil where the text does not settle which.
    Delegation = Data.define(
      :owner, #: String
      :name, #: String
      :method, #: String
      :to, #: String
      :allow_nil #: bool?
    )

    # What the pure step decided for a method: its result type, or nil
    # with the reason it stays untyped. pure says that two calls in a row
    # give the same value, as a delegate to a reader gives through a
    # reader, so Signatures writes it as such. steady says that
    # SteadyResults read so from the body. takes names the method whose
    # parameters a delegate has, `::User#name` or `::Issue.open`, since the
    # delegate hands its arguments on as they came.
    Decision = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :type, #: String?
      :reason, #: String?
      :pure, #: bool
      :steady, #: bool
      :takes #: String?
    )

    class Decision
      # @rbs owner: String
      # @rbs name: String
      # @rbs singleton: bool
      # @rbs type: String?
      # @rbs reason: String?
      # @rbs pure: bool
      # @rbs steady: bool
      # @rbs takes: String?
      #: (owner: String, name: String, singleton: bool, type: String?, reason: String?, pure: bool, ?steady: bool, ?takes: String?) -> void
      def initialize(owner:, name:, singleton:, type:, reason:, pure:, steady: false, takes: nil) = super
    end

    # The same for an instance variable of a class.
    Variable = Data.define(
      :owner, #: String
      :name, #: String
      :type, #: String?
      :reason #: String?
    )

    # What a method hands its block, a type for each place.
    Block = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :types #: Array[String]
    )

    # What Signatures writes from: every decision of a round. parameters
    # are Parameters' decisions, each for a parameter of a method, and
    # interfaces those of Interfaces, made after the last round for the
    # parameters that have none, and blocks what the blocks of the methods
    # take (BlockTypes), and answers the methods whose result their argument
    # decides (ArgumentAnswers), made last. library holds the methods of
    # libraries that no signature types and whose own bodies do (Reading).
    # The type that the rounds held for a method or an instance variable whose
    # type the signatures leave untyped, since a check would report its nil.
    # Only a rename tool reads it (CurrentAttributes.signed).
    Held = Data.define(
      :owner, #: String
      :name, #: String -- with the @ for a variable
      :singleton, #: bool
      :type #: String
    )

    Decisions = Data.define(
      :methods, #: Array[Decision]
      :variables, #: Array[Variable]
      :parameters, #: Array[Parameters::Decision]
      :interfaces, #: Array[Interfaces::Decision]
      :blocks, #: Array[Block]
      :answers, #: Array[ArgumentAnswers::Row]
      :library, #: Array[Decision]
      :read, #: Array[[String, String, bool]] -- the places whose type a body gave (Reading): owner, name, and whether it is the class's own
      :untyped_answers, #: Hash[String, String] -- method names whose answer holds for every value (EveryValue)
      :current #: Array[Held] -- what the rounds alone say of a value read straight from a CurrentAttributes attribute
    )

    class Decisions
      # @rbs methods: Array[Decision]
      # @rbs variables: Array[Variable]
      # @rbs parameters: Array[Parameters::Decision]
      # @rbs interfaces: Array[Interfaces::Decision]
      # @rbs blocks: Array[Block]
      # @rbs answers: Array[ArgumentAnswers::Row]
      # @rbs library: Array[Decision]
      # @rbs read: Array[[String, String, bool]]
      # @rbs untyped_answers: Hash[String, String]
      # @rbs current: Array[Held]
      #: (methods: Array[Decision], variables: Array[Variable], parameters: Array[Parameters::Decision], ?interfaces: Array[Interfaces::Decision], ?blocks: Array[Block], ?answers: Array[ArgumentAnswers::Row], ?library: Array[Decision], ?read: Array[[String, String, bool]], ?untyped_answers: Hash[String, String], ?current: Array[Held]) -> void
      def initialize(methods:, variables:, parameters:, interfaces: [], blocks: [], answers: [], library: [], read: [], untyped_answers: {}, current: []) = super
    end

    NONE = Decisions.new(methods: [], variables: [], parameters: [], interfaces: [], blocks: [], answers: [], library: [], read: [], untyped_answers: {}, current: []) #: Decisions

    # The types a result or a variable may not be. untyped as a whole would
    # say nothing; self, instance, and class mean another type in each
    # class that inherits the method; top, void, and bot are no value a
    # caller can use.
    UNWRITTEN = %w[untyped self instance class top void bot].freeze #: Array[String]

    # How Steep prints a type it keeps for a predicate, such as the result
    # of `nil?` or `!`: a value of it is true or false, so it is written as
    # bool.
    LOGIC = /<%[^%]*%>/ #: Regexp

    # The decisions for the methods, from the results of one round.
    # in_blocks holds the places ("path:line") of the defs written in a
    # block, and unfollowed those of the defs that read a local the checker
    # does not follow (Reassigned). loose holds, of those, the defs whose
    # only such local is one the checker typed while a part of its value is
    # untyped (Reassigned.loose), which a reason names apart: that local is
    # written once, and it is the untyped part that a fix must reach.
    #
    # A method answers for every method that may answer in its place: the
    # checker does not hold an override to the method it overrides, so a
    # caller that reaches a subclass's method through the superclass's type
    # gets the subclass's value. The type of each is the union of what its
    # own body gives and what those ahead of it give, and none where one of
    # them has no type (answered). An override of a library's method gets
    # its body's type too, whatever the library declares: that body is what
    # runs on the app's class, and a call that names the library's method
    # is not taken at its word (OverriddenCalls). supers holds the places of
    # the defs of a module that call `super`, which the checker reads as the
    # library's method and Ruby may run as one of the class's.
    # @rbs methods: Array[Method]
    # @rbs results: Array[Result]
    #
    # readers maps each of Ruby's own attribute readers that a checked file
    # leaves in place, by owner and name, to the instance variable it
    # returns, and variables are the round's decisions of those: such a
    # reader has no def for the checker to read, and returns its variable.
    #
    # forwards maps a method that calls another and returns its result,
    # with no def the checker reads, to the method it calls: Rails'
    # helper_method writes `controller.send(:name, ...)` into the
    # controller's HelperMethods module. It gets the type decided for the
    # method it calls, family included. unforwarded maps such a method to
    # why it is not followed, as where the app holds a helper_method that
    # nobody checked.
    #
    # class_forwards maps a class method that calls the instance method of
    # its class and returns its result, with no def the checker reads, to
    # that instance method: Active Support writes such a class method on a
    # subclass of CurrentAttributes for each instance method it defines.
    # class_unforwarded maps such a method to why it is not followed.
    #
    # delegations are the methods delegate makes. Each gets the type
    # decided for the method it calls on its target's class, where the
    # target is a method or an instance variable of its owner whose type is
    # one class, with nil where allow_nil says the delegate returns nil
    # for a nil target. undelegated is why none is followed, as where the
    # app holds a delegate that nobody checked. written gives the result
    # type sigfactory writes for a model's reader, by owner and name, as
    # an association's or a column's: a target or a called method with no
    # decision of its own takes it. nil_answers names the
    # methods nil answers: a nil target gets such a call, so its delegate
    # stays untyped.
    # @rbs in_blocks: Array[String]
    # @rbs unfollowed: Array[String]
    # @rbs loose: Array[String]
    # memos holds the defs ("path:line" and the name) whose body ends with
    # `@x ||= value`, each with the variable and the type the checker gave
    # that write's value.
    # @rbs memos: Hash[[String, String], [String, String]]
    # @rbs readers: Hash[[String, String], String]
    # @rbs variables: Array[Variable]
    # @rbs forwards: Hash[[String, String], [String, String]]
    # @rbs unforwarded: Hash[[String, String], String]
    # @rbs class_forwards: Hash[[String, String], [String, String]]
    # @rbs class_unforwarded: Hash[[String, String], String]
    # @rbs delegations: Array[Delegation]
    # @rbs undelegated: String?
    # @rbs nil_answers: Set[String]
    # @rbs written: Hash[[String, String], String]
    #
    # aliases maps a method that an alias makes, by owner, name, and
    # whether it is a singleton method, to the name of the def of its owner
    # it copies, where the text settles that (Outline.aliases). It has no
    # def for the checker to read, and returns what that def returns.
    # @rbs aliases: Hash[[String, String, bool], String]
    # writers holds the attribute writers that give back what they are
    # handed (KeptArguments).
    # @rbs writers: Set[[String, String, bool]]
    # away holds the places of the defs with a `return` in a block, where
    # self may be another object than the one the def runs on
    # (CapturedSelf).
    # @rbs away: Array[String]
    # raising holds the places of the defs whose every way through the body
    # ends in Kernel's raise.
    # @rbs raising: Array[String]
    # @rbs supers: Array[String]
    # @rbs under: Array[String]
    # @rbs early: Array[String]
    # viewed gives what a view answers under a name, where a delegate's
    # target is a view that the code hands on as one of its helper modules.
    # @rbs viewed: ^(String, String, Hash[[String, String, bool], Decision]) -> ViewAnswer?
    #: (Array[Method], Array[Result], ?in_blocks: Array[String], ?unfollowed: Array[String], ?loose: Array[String], ?memos: Hash[[String, String], [String, String]], ?readers: Hash[[String, String], String], ?variables: Array[Variable], ?forwards: Hash[[String, String], [String, String]], ?unforwarded: Hash[[String, String], String], ?class_forwards: Hash[[String, String], [String, String]], ?class_unforwarded: Hash[[String, String], String], ?delegations: Array[Delegation], ?undelegated: String?, ?nil_answers: Set[String], ?written: Hash[[String, String], String], ?aliases: Hash[[String, String, bool], String], ?writers: Set[[String, String, bool]], ?away: Array[String], ?raising: Array[String], ?supers: Array[String], ?under: Array[String], ?early: Array[String], ?viewed: ^(String, String, Hash[[String, String, bool], Decision]) -> ViewAnswer?) -> Array[Decision]
    def self.decide(methods, results, in_blocks: [], unfollowed: [], loose: [], memos: {}, readers: {}, variables: [], forwards: {}, unforwarded: {}, class_forwards: {}, class_unforwarded: {}, delegations: [], undelegated: nil, nil_answers: Set.new, written: {}, aliases: {}, writers: Set.new, away: [], raising: [], supers: [], under: [], early: [], viewed: ->(_klass, _name, _decisions) {})
      read = results.group_by { [_1.owner, _1.name, _1.singleton] }
      held = variables.to_h { [[_1.owner, _1.name], _1] } #: Hash[[String, String], Variable]
      blocks = in_blocks.to_set
      reassigned = unfollowed.to_set
      partial = loose.to_set
      turned = away.to_set
      above = supers.to_set
      below = under.to_set
      soon = early.to_set
      decided = methods.filter_map do |method|
        next if method.declared || method.overloaded || (method.name == "initialize" && !method.singleton)

        type, reason = verdict(method, read.fetch([method.owner, method.name, method.singleton], []), blocks, readers:, variables: held, unfollowed: reassigned, loose: partial, memos:, writers:, away: turned, supers: above, under: below, early: soon)
        [method, Decision.new(owner: method.owner, name: method.name, singleton: method.singleton, type: type, reason: reason, pure: false, steady: false, takes: nil)]
      end #: Array[[Method, Decision]]
      own = decided.map(&:last)
      asked = methods.to_h { [[_1.owner, _1.name, _1.singleton], _1] } #: Hash[[String, String, bool], Method]
      endless = raising.to_set
      stopping = asked.each_value.select { _1.replaced.nil? && _1.taken.nil? }.to_set { [_1.owner, _1.name, _1.singleton] } #: Set[[String, String, bool]]
      stops = results.select { endless.include?("#{_1.path}:#{_1.line}") && _1.body == "bot" && _1.returns.empty? }.to_set { [_1.owner.to_s, _1.name, _1.singleton] } & stopping #: Set[[String, String, bool]]
      given = own_types(own)
      kept = own.map { answered(_1, given, asked, stops) }
      return kept if forwards.empty? && unforwarded.empty? && class_forwards.empty? && class_unforwarded.empty? && delegations.empty? && aliases.empty?

      final = kept.to_h { [[_1.owner, _1.name, _1.singleton], _1] } #: Hash[[String, String, bool], Decision]
      # An alias returns what the def it copies returns. That def is a def
      # of the same owner, so its decision is already final here, family
      # included; an alias of an alias names the def itself.
      aliased = kept.map do |decision|
        key = [decision.owner, decision.name, decision.singleton] #: [String, String, bool]
        copied = aliases[key]
        next decision if copied.nil? || read.key?(key) || asked[key]&.replaced || asked[key]&.taken

        target = final.fetch([decision.owner, copied, decision.singleton], nil)
        next decision.with(type: nil, reason: "it is an alias of #{copied}, for which sigfactory decides no type, so sigfactory leaves its result untyped") unless target
        next decision.with(type: target.type, reason: nil, pure: target.pure) if target.type

        decision.with(type: nil, reason: "it is an alias of #{copied}, which stays untyped: #{target.reason}")
      end #: Array[Decision]
      final = aliased.to_h { [[_1.owner, _1.name, _1.singleton], _1] } #: Hash[[String, String, bool], Decision]
      made = delegations.to_h { [[_1.owner, _1.name], _1] } #: Hash[[String, String], Delegation]
      followed = aliased.map do |decision|
        key = [decision.owner, decision.name]
        next decision if decision.singleton || read.key?([decision.owner, decision.name, false]) || made.key?(key)

        if (why = unforwarded[key])
          next decision.with(type: nil, reason: "#{why}, so sigfactory leaves its result untyped")
        end
        target = forwards.fetch(key, nil) or next decision
        forwarded(decision, target, final.fetch([target[0], target[1], false], nil))
      end #: Array[Decision]
      # A delegate can call another delegate, so each pass settles one
      # more link of a chain, and a chain is no longer than the list.
      passes = 0
      while passes <= made.size
        passes += 1
        final = followed.to_h { [[_1.owner, _1.name, _1.singleton], _1] }
        before = followed
        followed = followed.map do |decision|
          delegation = made[[decision.owner, decision.name]]
          next decision if delegation.nil? || decision.singleton || read.key?([decision.owner, decision.name, false])
          next decision.with(type: nil, reason: "#{undelegated}, so sigfactory leaves its result untyped") if undelegated

          delegated(decision, delegation, final, held, nil_answers, written, viewed:)
        end #: Array[Decision]
        passes = made.size + 1 if followed == before
      end
      # A class method follows its instance method once that one has its
      # final type, a forward's or a delegate's included.
      unless class_forwards.empty? && class_unforwarded.empty?
        final = followed.to_h { [[_1.owner, _1.name, _1.singleton], _1] }
        followed = followed.map do |decision|
          key = [decision.owner, decision.name]
          next decision unless decision.singleton && !read.key?([decision.owner, decision.name, true])
          next decision.with(type: nil, reason: "#{class_unforwarded[key]}, so sigfactory leaves its result untyped") if class_unforwarded.key?(key)

          target = class_forwards.fetch(key, nil) or next decision
          # Delegation generates an assignment. Its value is the argument,
          # even when the instance writer returns something else.
          if decision.name.match?(/\A[a-zA-Z_]\w*=\z/)
            next decision.with(type: nil, reason: "the class writer returns its argument, whose type is unknown")
          end

          forwarded(decision, target, final.fetch([target[0], target[1], false], nil))
        end #: Array[Decision]
      end
      changed = followed.zip(kept).filter_map { |now, before| now unless now == before }.to_set
      return followed if changed.empty?

      # A method that a forward or a delegate typed answers for its family
      # as any other does, so each method behind one asks again.
      types = own_types(own).merge(own_types(changed.to_a))
      moved = changed.to_set { [_1.owner, _1.name, _1.singleton] }
      followed.map do |decision|
        key = [decision.owner, decision.name, decision.singleton] #: [String, String, bool]
        ahead = asked[key]&.ahead || [] #: Array[String]
        next decision if ahead.empty? || [decision.owner, *ahead].none? { moved.include?([_1, decision.name, decision.singleton]) }

        answered(decision.with(type: types[key]), types, asked, stops)
      end
    end

    # @rbs decisions: Array[Decision]
    #: (Array[Decision]) -> Hash[[String, String, bool], String?]
    def self.own_types(decisions) = decisions.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }

    # The decision with the type of every value a call of the method can
    # give: what its own body gives, joined with what each method gives that
    # may answer ahead of it on an object that has it. The checker finds a
    # method from the type of the receiver, and Ruby finds that one or one
    # ahead of it from the object. A method behind it answers through
    # `super` alone, where the checker finds that one itself. A body that
    # always raises gives no value, so it adds none (stops), unless a body
    # that no namespace lists may answer in its place.
    # @rbs decision: Decision
    # @rbs types: Hash[[String, String, bool], String?]
    # @rbs methods: Hash[[String, String, bool], Method]
    # @rbs stops: Set[[String, String, bool]]
    #: (Decision, Hash[[String, String, bool], String?], Hash[[String, String, bool], Method], Set[[String, String, bool]]) -> Decision
    def self.answered(decision, types, methods, stops)
      key = [decision.owner, decision.name, decision.singleton] #: [String, String, bool]
      ahead = methods[key]&.ahead || [] #: Array[String]
      return decision if ahead.empty?

      members = [decision.owner, *ahead].map { [_1, decision.name, decision.singleton] } #: Array[[String, String, bool]]
      return decision if decision.type.nil? && !stops.include?(key)

      giving = members.reject { stops.include?(_1) }
      return decision if giving.empty?

      given = giving.map { types[_1] }
      open = giving.zip(given).filter_map { |member, type| member[0] if type.nil? }
      left = "so sigfactory leaves its result untyped"
      return decision.with(type: nil, reason: "#{open.sort.join(", ")} may answer in its place and stays untyped, #{left}") unless open.empty?

      kinds = given.compact.uniq
      return decision.with(type: kinds.first, reason: nil, pure: false) if kinds.size == 1
      return decision.with(type: nil, reason: "#{ahead.sort.join(", ")} may answer in its place, and one of them returns its argument, #{left}") if kinds.include?(KeptArguments::TYPE)

      decision.with(type: union(kinds), reason: nil, pure: false)
    end

    # One class named from the root, as a type prints it, with whether nil
    # is beside it: `::Parcel`, `::Parcel?`, `::Parcel | nil`.
    TARGET = /\A(::[A-Z]\w*(?:::[A-Z]\w*)*)(\?| \| nil)?\z/ #: Regexp

    # What a call gives that any of the owners' methods of the name may answer:
    # the union of what is decided for each. nil where one of them is not
    # decided, gives back what it takes, or gives nothing to read.
    # @rbs owners: Array[String]
    # @rbs name: String
    # @rbs decisions: Hash[[String, String, bool], Decision]
    #: (Array[String], String, Hash[[String, String, bool], Decision]) -> String?
    def self.answered_by(owners, name, decisions)
      types = owners.map do |owner|
        type = decisions[["::#{owner}", name, false]]&.type
        return if type.nil? || type == "void" || [KeptArguments::TYPE, ArgumentAnswers::TYPE, BlockAnswers::TYPE].include?(type.delete_suffix("?"))

        CapturedSelf.copied(type, "::#{owner}") or return
      end
      types.uniq.size > 1 ? union(types) : types.first
    end

    # What a view answers under a name: the type, or, where that depends on the
    # arguments, the method of the library that answers.
    ViewAnswer = Data.define(
      :type, #: String?
      :takes #: String?
    )

    # What a delegate returns: what the method it calls returns on its
    # target's class, or untyped with why.
    # @rbs decision: Decision
    # @rbs delegation: Delegation
    # @rbs decisions: Hash[[String, String, bool], Decision]
    # @rbs variables: Hash[[String, String], Variable]
    # @rbs nil_answers: Set[String]
    # @rbs written: Hash[[String, String], String]
    # @rbs viewed: ^(String, String, Hash[[String, String, bool], Decision]) -> ViewAnswer?
    #: (Decision, Delegation, Hash[[String, String, bool], Decision], Hash[[String, String], Variable], Set[String], ?Hash[[String, String], String], ?viewed: ^(String, String, Hash[[String, String, bool], Decision]) -> ViewAnswer?) -> Decision
    def self.delegated(decision, delegation, decisions, variables, nil_answers, written = {}, viewed: ->(_klass, _name, _decisions) {})
      left = "so sigfactory leaves its result untyped"
      owner = delegation.owner
      to = delegation.to
      calls = "it calls #{delegation.method} on #{to}"
      untyped = ->(why) { decision.with(type: nil, reason: "#{calls}, #{why}, #{left}", pure: false) }
      # Reading an instance variable, a model's reader sigfactory writes,
      # or a pure delegate changes nothing, so the delegate is pure when
      # both its target and the method it calls are.
      steady = true
      target =
        if to.match?(/\A@[a-z_]\w*\z/)
          found = variables[[owner, to]] or return untyped.("for which sigfactory decides no type")
          found.type or return untyped.("which stays untyped: #{found.reason}")
        elsif to.match?(/\A[a-z_]\w*[?!]?\z/)
          found = decisions.fetch([owner, to, false], nil)
          if found
            steady = found.pure
            found.type or return untyped.("and #{owner}##{to} stays untyped: #{found.reason}")
          else
            written[[owner, to]] or return untyped.("and sigfactory decides no type for #{owner}##{to}")
          end
        else
          return untyped.("which is no method or instance variable of #{owner}")
        end
      matched = TARGET.match(target) or return untyped.("whose type is #{target}, not one class")
      klass = matched[1].to_s
      nilable = !matched[2].nil?
      return untyped.("which can be nil, and the text does not settle what the delegate does then") if nilable && delegation.allow_nil.nil?
      return untyped.("which can be nil, and nil answers #{delegation.method} itself") if nilable && nil_answers.include?(delegation.method)

      called = decisions.fetch([klass, delegation.method, false], nil)
      type =
        if called
          steady &&= called.pure
          called.type or return untyped.("and #{klass}##{delegation.method} stays untyped: #{called.reason}")

        else
          given = written.fetch([klass, delegation.method], nil)
          if given.nil? && (view = viewed.(klass, delegation.method, decisions))
            steady = false
            # The shapes of such a method stand in its own line.
            return untyped.("and what #{klass}##{delegation.method} gives depends on its arguments").with(takes: view.takes) if view.takes && !nilable

            given = view.type
          end
          given or return untyped.("and sigfactory decides no type for #{klass}##{delegation.method}")
        end
      return untyped.("which returns its argument") if type == KeptArguments::TYPE
      type = CapturedSelf.copied(type, klass) or return untyped.("and the type of #{klass}##{delegation.method} speaks of its own object")
      # Without allow_nil a nil target raises, so only allow_nil adds nil.
      type = "#{type} | nil" if nilable && delegation.allow_nil && !type.split(" | ").include?("nil") && !type.end_with?("?")
      decision.with(type: type, reason: nil, pure: steady)
    end

    # A method that calls another and returns its result gets the type of
    # the one it calls, or untyped for that one's reason.
    # @rbs decision: Decision
    # @rbs target: [String, String]
    # @rbs called: Decision?
    #: (Decision, [String, String], Decision?) -> Decision
    def self.forwarded(decision, target, called)
      name = "#{target[0]}##{target[1]}"
      left = "so sigfactory leaves its result untyped"
      return decision.with(type: nil, reason: "it returns what #{name} returns, for which sigfactory decides no type, #{left}") unless called
      return decision.with(type: nil, reason: "it returns what #{name} returns, which is the argument, #{left}") if called.type == KeptArguments::TYPE
      if (type = called.type)
        # The caller stands on another object, for which `self` is itself.
        type = CapturedSelf.copied(type, target[0]) or return decision.with(type: nil, reason: "it returns what #{name} returns, whose type `#{called.type}` speaks of its own object, #{left}")
        return decision.with(type: type, reason: nil)
      end

      decision.with(type: nil, reason: "it returns what #{name} returns, which stays untyped: #{called.reason}")
    end

    # Ruby's own attribute reader returns its instance variable, so its
    # result is the type decided for the variable, or untyped for the
    # variable's reason.
    # @rbs method: Method
    # @rbs variable: String
    # @rbs variables: Hash[[String, String], Variable]
    #: (Method, String, Hash[[String, String], Variable]) -> [String?, String?]
    def self.reader(method, variable, variables)
      left = "so sigfactory leaves its result untyped"
      found = variables.fetch([method.owner, variable], nil)
      return [nil, "it is Ruby's attribute reader of #{variable}, for which sigfactory decides no type, #{left}"] unless found
      return [found.type, nil] if found.type

      [nil, "it is Ruby's attribute reader of #{variable}, which stays untyped: #{found.reason}"]
    end

    # @rbs method: Method
    # @rbs defs: Array[Result]
    # @rbs blocks: Set[String]
    # @rbs readers: Hash[[String, String], String]
    # @rbs variables: Hash[[String, String], Variable]
    # @rbs unfollowed: Set[String]
    # @rbs loose: Set[String]
    # @rbs memos: Hash[[String, String], [String, String]]
    # @rbs writers: Set[[String, String, bool]]
    # @rbs away: Set[String]
    # @rbs supers: Set[String]
    # @rbs under: Set[String]
    # @rbs early: Set[String]
    #: (Method, Array[Result], Set[String], ?readers: Hash[[String, String], String], ?variables: Hash[[String, String], Variable], ?unfollowed: Set[String], ?loose: Set[String], ?memos: Hash[[String, String], [String, String]], ?writers: Set[[String, String, bool]], ?away: Set[String], ?supers: Set[String], ?under: Set[String], ?early: Set[String]) -> [String?, String?]
    def self.verdict(method, defs, blocks, readers: {}, variables: {}, unfollowed: Set.new, loose: Set.new, memos: {}, writers: Set.new, away: Set.new, supers: Set.new, under: Set.new, early: Set.new)
      left = "so sigfactory leaves its result untyped"
      return [nil, "#{method.replaced} may answer it in a class below, #{left}"] if method.replaced
      return [nil, "#{method.taken} takes it as an object and may run it on an object without the module, #{left}"] if method.taken
      return reader(method, readers.fetch([method.owner, method.name]), variables) if defs.empty? && !method.singleton && readers.key?([method.owner, method.name])
      return [KeptArguments::TYPE, nil] if defs.empty? && writers.include?([method.owner, method.name, method.singleton])
      return [nil, "the checker read no def of it, as with define_method or a file the check does not read, #{left}"] if defs.empty?
      return [nil, "the app's files define it #{defs.size} times, #{left}"] if defs.size > 1

      found = defs.fetch(0)
      place = "#{found.path}:#{found.line}"
      return [nil, "it is defined in a block at #{place}, which Ruby may run more than once or never, #{left}"] if blocks.include?(place)
      if method.library && supers.include?(place)
        return [nil, "its `super` at #{place} runs the method of the class that includes the module, which the checker reads as #{method.library}#{method.singleton ? "." : "#"}#{method.name}, #{left}"]
      end
      if early.include?(place) && (method.library || !method.family.empty?)
        return [nil, "a statement above the def at #{place} may call it before Ruby reads the def, #{left}"]
      end
      if method.over && under.include?(place)
        return [nil, "its `super` at #{place} may run a body the checker does not read (#{method.over}), #{left}"]
      end
      # The checker keeps a local at the type of its first write past a
      # write in a block, a loop, a rescue, or an ensure, without a word, so
      # the type it gives the body may be wrong.
      if loose.include?(place)
        return [nil, "a local it reads holds a value the checker typed while a part of it is untyped (the def at #{place}), so the type the local carries leaves that part out, #{left}"]
      end
      if unfollowed.include?(place)
        return [nil, "a local may be written in a parameter default, a block, a lambda, a loop, a rescue, or an ensure, or spread from a value that is no array literal (the def at #{place}), a write the checker does not follow, #{left}"]
      end

      # The write alone says nothing about a truthy old value. For a
      # single integer memo, require the variable decision for this
      # receiver to cover both the first call and all later reads.
      if !method.singleton && found.body == "untyped" && found.returns.empty?
        memo = /\A(@[a-z_]\w*)[ \t]*\|\|=[ \t]*[0-9]+\z/.match(found.body_text.to_s)
        if memo
          previous = variables[[method.owner, memo[1].to_s]]&.type
          return ["::Integer", nil] if ["::Integer", "::Integer | nil", "nil | ::Integer", "::Integer?"].include?(previous.to_s)
        end
      end

      # `@x ||= value` gives the old value where it is truthy, else the
      # value it writes. The checker types the
      # write alone, so the body takes the type decided for the variable,
      # which holds every value its writes store wherever they are, without
      # nil and false, joined with the write's own type. A variable with no
      # decided type, as one another class or a reflective write may change,
      # leaves the body untyped.
      if found.body == "untyped" && found.returns.empty? && (memo = memos[[place, method.name]])
        kept = memo_type(variables[[method.owner, method.singleton ? "self.#{memo[0]}" : memo[0]]]&.type, memo[1])
        return typed(kept, "its result", " (the def at #{place}), #{left}") if kept
      end

      ending = found.body_text ? "the value its body ends with (`#{found.body_text}`)" : "the value its body ends with"
      ends = found.body == "bot" ? [] : [[ending, found.body]] #: Array[[String, String]]
      values = ends + found.returns.map { ["a value it returns", _1] } #: Array[[String, String]]
      return [nil, "its body never returns a value (the def at #{place}), #{left}"] if values.empty?

      values.each do |value|
        refusal = unwritten(value[1], selfs: true) or next
        input = found.input
        why = input && value[0] == ending ? " because the #{input} is untyped" : ""
        return [nil, "#{value[0]} is #{refusal}#{why} (the def at #{place}), #{left}"]
      end
      type = union(values.map(&:last))
      if away.include?(place) && CapturedSelf.said?(type)
        return [nil, "its result would be `#{type}`, and a `return` in a block may give another self (the def at #{place}), #{left}"]
      end
      return [nil, "its result would be `#{type}`: #{KEYS_LOST} (the def at #{place}), #{left}"] if found.built && keys_lost?(type)

      typed(type, "its result", " (the def at #{place}), #{left}")
    end

    # The type of `@x ||= value` from the variable's decided type and the
    # type of the value: the variable's arms that are truthy, with the
    # value's. nil where either is not a type sigfactory writes.
    # @rbs variable: String?
    # @rbs value: String
    #: (String?, String) -> String?
    def self.memo_type(variable, value)
      return nil if variable.nil? || unwritten(variable) || unwritten(value)

      joined = arms(union(truthy(variable) + spelled(value)))
      joined -= %w[true false] if joined.include?("bool")
      union(joined)
    end

    # The arms of a type that a value tested as true can be: nil and false
    # go, bool keeps true, and an optional (`T?`) keeps T's truthy arms.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.truthy(type)
      spelled(type).flat_map do |arm|
        next ["true"] if arm == "bool"

        %w[nil false].include?(arm) ? [] : [arm]
      end
    end

    # The arms of a type with each optional (`T?`) spelled out as T's arms
    # and nil, and a predicate's type as bool, so arms can be compared.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.spelled(type)
      arms(type).flat_map do |arm|
        arm = arm.gsub(LOGIC, "bool")
        optional = arm.end_with?("?") && !arm.start_with?("^") && !arm.match?(/\A:[^:]/)
        optional ? spelled(arm.delete_suffix("?")) + ["nil"] : [arm]
      end
    end

    # The variables of the classes, from the writes of one round. declared
    # holds the variables (owner, name) a signature already declares, and
    # modules the owners that are modules. settled holds the variables
    # (owner, name) that every way into a method that reads them writes
    # first, as Assigned reads it: a before callback of an action, or each
    # call of a private method. Those get no nil for a read before a write.
    # related gives, for an owner, the other classes of the app's whose
    # instances run its methods or whose methods its instances run: the
    # classes it inherits from and the ones that inherit from it. A
    # variable that one of those writes too is one variable of two
    # classes, and is left out. ancestors gives, for an owner, the classes
    # of the app's it inherits from. Where the caller gives them, such a
    # variable is one variable of the family instead: the topmost class
    # that writes it gets the one type for every write below it, with
    # nil, since a class below may read it before any write, and a class
    # below gets no type of its own, so it reads the one it inherits.
    # reads gives, for each write, the variables its value reads, by path,
    # line, the name written, and the name read, and before the variables
    # the last round decided. Variables whose writes read each other, as
    # `@copy = @user.dup` and `@user = @copy` do, or one that reads itself,
    # form a cycle, and the rounds look for its least fixpoint: a write
    # that reads a variable of its cycle with no type yet is left out, so
    # the cycle starts from what its other writes give, not from untyped.
    # Once the variable it reads has a type, it counts as any other
    # write, and an untyped one keeps the variable untyped, which reaches
    # the rest of the cycle in the rounds after. A variable all of whose
    # writes wait so is untyped with NO_WRITE_TYPED, which the next round
    # reads as no type yet.
    # @rbs assignments: Array[Assignment]
    # @rbs declared: Array[[String, String]]
    # @rbs modules: Array[String]
    # @rbs attributes: Array[[String, String]]
    # @rbs settled: Array[[String, String]]
    # @rbs related: Hash[String, Array[String]]
    # @rbs reads: Array[[String, Integer, String, String]]
    # @rbs before: Array[Variable]
    # @rbs unchecked: Hash[String, String]
    # @rbs ancestors: Hash[String, Array[String]]?
    # hosted, where the caller gives it, is what is known of the classes
    # and modules. A
    # module's variable lives on the objects of the classes that mix the
    # module in, so its writes are every write that can land on such an
    # object (Receivers.lands?), the module's own and its hosts' alike,
    # with nil, since a host may read it before any write. A class's
    # variable takes the writes of the modules that can land on it too.
    # Without it, a module's variable stays untyped.
    # @rbs hosted: Receivers::Hierarchy?
    # mixins, where the caller gives it, says which modules each class mixes
    # in: a def of such a module, or of a module it mixes in, writes on the
    # class's objects, so a class's variable takes those writes too.
    # @rbs mixins: Receivers::Hierarchy?
    #: (Array[Assignment], ?declared: Array[[String, String]], ?modules: Array[String], ?settled: Array[[String, String]], ?related: Hash[String, Array[String]], ?attributes: Array[[String, String]], ?reads: Array[[String, Integer, String, String]], ?before: Array[Variable], ?unchecked: Hash[String, String], ?ancestors: Hash[String, Array[String]]?, ?hosted: Receivers::Hierarchy?, ?mixins: Receivers::Hierarchy?) -> Array[Variable]
    def self.variables(assignments, declared: [], modules: [], settled: [], related: {}, attributes: [], reads: [], before: [], unchecked: {}, ancestors: nil, hosted: nil, mixins: nil)
      known = declared.to_set
      within = modules.to_set
      external = attributes.to_set
      first = settled.to_set
      reading = reading_of(reads)
      decisions = before.to_h { [[_1.owner, _1.name], _1] } #: Hash[[String, String], Variable]
      writers = assignments.group_by(&:name).transform_values { |writes| writes.map { _1.owner.to_s }.to_set }
      cycles = cycles_of(assignments, reading)
      grouped = assignments.group_by { [_1.owner.to_s, _1.name] }
      grouped.filter_map do |_key, writes|
        owner = writes.fetch(0).owner.to_s
        name = writes.fetch(0).name
        next if owner.empty? || known.include?([owner, name])

        family = false
        if ancestors
          up = ancestors.fetch(owner, [])
          # The topmost class that writes it holds the family's one type.
          next if up.any? { writers.fetch(name).include?(_1) }

          below = (related.fetch(owner, []) - up).select { writers.fetch(name).include?(_1) }.sort
          family = !below.empty?
          writes = writes + below.flat_map { grouped.fetch([_1, name]) }
          shared = nil
        else
          shared = related.fetch(owner, []).sort.find { writers.fetch(name).include?(_1) }
        end
        in_module = within.include?(owner)
        writer = nil #: String?
        # RBS refuses a variable that a module declares where a class
        # reaches the module along two paths, as a view class does a helper
        # through two HelperMethods modules (InstanceVariableDuplicationError),
        # so only a module with one path from one class gets a type.
        two_paths = hosted && in_module && !one_path?(hosted, owner.delete_prefix("::"))
        if hosted && !two_paths
          # A module's variable takes every write that can land on a host's
          # object; a class's takes the modules' writes that can land on it.
          # A class takes the writes of the modules it or a class of its
          # lineage mixes in. Receivers.shared? would also count a module
          # that an unknown subclass might mix in, which every class above
          # a library's has; the rounds never counted those for a class,
          # and the switch keeps that as it was.
          mixed = in_module ? Set.new : mixed_modules(hosted, [owner, *related.fetch(owner, [])].map { _1.delete_prefix("::") })
          landing = assignments.select do |write|
            other = write.owner.to_s
            next false unless write.name == name && !other.empty?

            in_module ? Receivers.lands?(hosted, owner.delete_prefix("::"), other.delete_prefix("::")) : within.include?(other) && mixed.include?(other.delete_prefix("::"))
          end
          writes = (writes + landing).uniq
          reader = owner.delete_prefix("::")
          writer = external.find do |klass, variable|
            other = klass.delete_prefix("::")
            variable == name && (within.include?(owner) ? Receivers.lands?(hosted, reader, other) : Receivers.shared?(hosted, reader, other)) && !(within.include?(klass) && unmixed?(hosted, reader, other))
          end&.first
          # A host may read a module's variable before any write, unless the
          # caller found that each of them writes it first.
          family ||= in_module && !first.include?([owner, name])
          in_module = false
        end
        if mixins && !hosted && !in_module
          lineage = [owner, *related.fetch(owner, [])].map { _1.delete_prefix("::") }
          mixed = mixed_modules(mixins, lineage)
          landing = assignments.select { |write| write.name == name && within.include?(write.owner.to_s) && mixed.include?(write.owner.to_s.delete_prefix("::")) }
          writes = (writes + landing).uniq
          # An attribute writer of such a module stores other values too.
          writer = mixed.map { "::#{_1}" }.find { external.include?([_1, name]) }
        end
        writer ||= [owner, *related.fetch(owner, [])].find { external.include?([_1, name]) }
        # A file the checker gave no answer for may write it with any value.
        unread = unchecked.fetch(name, nil)
        type, reason = if two_paths
                         [nil, "a module writes it, and a class may mix the module in along more than one path, or a class of a library mixes it in, where RBS may refuse a variable the module declares, so sigfactory leaves it untyped"]
                       elsif unread
                         [nil, "#{unread} names it, and the checker gave no answer for that file, so sigfactory leaves it untyped"]
                       elsif writer
                         [nil, "an attribute writer on #{writer} can store other values in #{name}, so sigfactory leaves it untyped"]
                       elsif shared
                         [nil, "#{shared}, which shares the instances of #{owner} through inheritance, writes it too, so sigfactory leaves it untyped"]
                       else
                         later = waiting(writes, [owner, *related.fetch(owner, [])], reading, cycles, decisions)
                         variable(writes, in_module, !family && first.include?([owner, name]), later: later)
                       end
        Variable.new(owner: owner, name: name, type: type, reason: reason)
      end.sort_by { [_1.owner, _1.name] }
    end

    # Whether RBS can hold a variable the module declares. RBS raises
    # InstanceVariableDuplicationError where a class or a module reaches the
    # module along two paths, since its ancestors keep both copies where
    # Ruby keeps one; any number of classes that each reach it once is
    # fine. Paths count superclasses, includes, prepends, and extends alike,
    # so a class that both includes and extends the module is refused,
    # though RBS keeps those two apart. Every class known to mix it in must
    # be one the hierarchy holds, since the paths above a library's class are
    # unknown. A module that code outside the hierarchy may mix in
    # (Hierarchy.open) is no such case: RBS reads the signatures alone, which
    # hold no mixin that nobody knows, and Placed.settle takes in the writes
    # that may land on its variables.
    # Rails mixes a view's helpers in through modules of its own, so a
    # module that lands on a view keeps the narrower rule (lone_path?).
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs name: String
    #: (Receivers::Hierarchy, String) -> bool
    def self.one_path?(hierarchy, name)
      landed = Set[name]
      queue = [name]
      while (at = queue.pop)
        hierarchy.hosts.fetch(at, []).each do |host|
          return lone_path?(hierarchy, name) if hierarchy.views.include?(host)

          if hierarchy.modules.include?(host)
            queue << host if landed.add?(host)
          elsif !hierarchy.parents.key?(host)
            return false
          end
        end
      end
      counts = {} #: Hash[String, Integer]
      [*hierarchy.parents.keys, *hierarchy.modules].all? { paths(hierarchy, _1, name, counts, Set.new) <= 1 }
    end

    # How many paths lead from a class or module to the module named, as
    # far as the hierarchy holds them. A module that extends itself
    # (`extend self`) adds no path to another module. Ruby refuses any other
    # cycle, so one the hierarchy holds counts as two and is refused.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs from: String
    # @rbs to: String
    # @rbs counts: Hash[String, Integer]
    # @rbs walking: Set[String]
    #: (Receivers::Hierarchy, String, String, Hash[String, Integer], Set[String]) -> Integer
    def self.paths(hierarchy, from, to, counts, walking)
      return 1 if from == to
      return counts.fetch(from) if counts.key?(from)
      return 0 unless hierarchy.parents.key?(from) || hierarchy.modules.include?(from)
      return 2 unless walking.add?(from)

      parent = hierarchy.parents.fetch(from, nil)
      up = parent ? paths(hierarchy, parent, to, counts, walking) : 0
      total = up + (hierarchy.mixins.fetch(from, []) - [from]).sum { paths(hierarchy, _1, to, counts, walking) }
      walking.delete(from)
      counts[from] = total
    end

    # Whether one class mixes the module in, along one path: one host, a
    # class or a module that is so itself.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs name: String
    # @rbs seen: Set[String]
    #: (Receivers::Hierarchy, String, ?Set[String]) -> bool
    def self.lone_path?(hierarchy, name, seen = Set.new)
      return false unless seen.add?(name)

      hosts = hierarchy.hosts.fetch(name, [])
      return false unless hosts.size == 1

      host = hosts.fetch(0)
      return true if hierarchy.parents.key?(host) || hierarchy.views.include?(host)

      hierarchy.modules.include?(host) && lone_path?(hierarchy, host, seen)
    end

    # The modules of Ruby and its standard libraries that every object has.
    EVERYWHERE = %w[Kernel PP::ObjectMixin JSON::Ext::Generator::GeneratorMethods::Object].to_set.freeze #: Set[String]

    # Whether a module of the texts is mixed into nothing they show, so its
    # attribute writer runs on no object of the reader's class. The class's
    # superclasses must all be known, since a library's class may mix in a
    # module that the texts only reopen. Workspace.mixed_writes counts a
    # writer whose module a text may mix in unseen.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs reader: String
    # @rbs writer: String
    #: (Receivers::Hierarchy, String, String) -> bool
    def self.unmixed?(hierarchy, reader, writer)
      return false if EVERYWHERE.include?(writer) || hierarchy.open.include?(writer) || !hierarchy.modules.include?(writer)

      !hierarchy.hosts.key?(writer) && !hierarchy.modules.include?(reader) && Receivers.ancestry(hierarchy.parents, reader).last
    end

    # The modules the classes mix in, those that a class of a library above
    # them does because the project's code told it to, and the modules those
    # mix in.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs classes: Array[String]
    #: (Receivers::Hierarchy, Array[String]) -> Set[String]
    def self.mixed_modules(hierarchy, classes)
      found = Set.new #: Set[String]
      queue = classes.flat_map { hierarchy.mixins.fetch(_1, []) }
      above = classes.flat_map { Receivers.lineage(hierarchy, _1).first }.uniq - classes
      hierarchy.hosts.each { |name, hosts| queue << name if hosts.intersect?(above) && hierarchy.modules.include?(name) } unless above.empty?
      while (name = queue.pop)
        queue.concat(hierarchy.mixins.fetch(name, [])) if found.add?(name)
      end
      found
    end

    # A callback writes on the controller that runs it. Count all writes
    # that can reach that receiver, even those in another module or a
    # subclass. An answer on the module remains separate. With ancestors,
    # as in variables, a class whose ancestor also runs such a callback for
    # the name declares none: the ancestor's row holds the family's type.
    # A write of a cycle waits as in variables.
    # @rbs decisions: Array[Variable]
    # @rbs assignments: Array[Assignment]
    # @rbs concerns: Array[Assigned::Concern]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs declared: Array[[String, String]]
    # @rbs attributes: Array[[String, String]]
    # @rbs unchecked: Hash[String, String]
    # @rbs ancestors: Hash[String, Array[String]]?
    # @rbs reads: Array[[String, Integer, String, String]]
    # @rbs before: Array[Variable]
    #: (Array[Variable], Array[Assignment], Array[Assigned::Concern], Receivers::Hierarchy, Array[[String, String]], ?attributes: Array[[String, String]], ?unchecked: Hash[String, String], ?ancestors: Hash[String, Array[String]]?, ?reads: Array[[String, Integer, String, String]], ?before: Array[Variable]) -> Array[Variable]
    def self.with_concerns(decisions, assignments, concerns, hierarchy, declared, attributes: [], unchecked: {}, ancestors: nil, reads: [], before: [])
      return decisions if concerns.empty?

      rows = decisions.to_h { |row| [[row.owner, row.name], row] } #: Hash[[String, String], Variable]
      by_name = assignments.group_by(&:name)
      reading = reading_of(reads)
      cycles = cycles_of(assignments, reading)
      last = before.to_h { [[_1.owner, _1.name], _1] } #: Hash[[String, String], Variable]
      run = concerns.to_set { [_1.owner, _1.name] }
      concerns.group_by { [_1.owner, _1.name] }.each_value do |callbacks|
        owner = callbacks.fetch(0).owner
        name = callbacks.fetch(0).name
        next if declared.include?([owner, name])

        if ancestors&.fetch(owner, [])&.any? { run.include?([_1, name]) }
          rows.delete([owner, name])
          next
        end

        writes = by_name.fetch(name, []).select do |write|
          writer = write.owner
          !writer || Receivers.shared?(hierarchy, owner.delete_prefix("::"), writer.delete_prefix("::"))
        end
        missing = callbacks.find do |callback|
          writes.none? { |write| callback.wrote?(write) }
        end
        # A callback cannot rule out a later write the checker never saw.
        writer = attributes.find do |klass, variable|
          variable == name && Receivers.shared?(hierarchy, owner.delete_prefix("::"), klass.delete_prefix("::"))
        end
        unread = unchecked.fetch(name, nil)
        reason = if unread
                   "#{unread} names it, and the checker gave no answer for that file, so sigfactory leaves it untyped"
                 elsif writer
                   "an attribute writer on #{writer.first} can store other values in #{name}, so sigfactory leaves it untyped"
                 end
        reason ||= "the checker gave no write at #{missing.path}:#{missing.line}, so sigfactory leaves it untyped" if missing
        # Keep the location of an untyped write even when a filter
        # would also prevent us from relying on the callback.
        later = waiting(writes, [owner], reading, cycles, last)
        # A read that can come before the callback's write gives nil.
        type, why = writes.empty? ? [nil, reason] : variable(writes, false, callbacks.none?(&:reason), later: later)
        if reason
          type = nil
          why ||= reason
        end
        rows[[owner, name]] = Variable.new(owner:, name:, type:, reason: why)
      end
      rows.values.sort_by { [_1.owner, _1.name] }
    end

    # The variables each write reads, by path, line, and the name written.
    # @rbs reads: Array[[String, Integer, String, String]]
    #: (Array[[String, Integer, String, String]]) -> Hash[[String, Integer, String], Array[String]]
    def self.reading_of(reads)
      reading = {} #: Hash[[String, Integer, String], Array[String]]
      reads.each { |path, line, written, read| (reading[[path, line, written]] ||= []) << read }
      reading
    end

    # The writes that wait: each reads a variable of its cycle that has no
    # type yet, on the owner, a class the caller names, or the writer.
    # One the last round left untyped for a reason of its own counts.
    # @rbs writes: Array[Assignment]
    # @rbs owners: Array[String]
    # @rbs reading: Hash[[String, Integer, String], Array[String]]
    # @rbs cycles: Hash[String, Set[String]]
    # @rbs decisions: Hash[[String, String], Variable]
    #: (Array[Assignment], Array[String], Hash[[String, Integer, String], Array[String]], Hash[String, Set[String]], Hash[[String, String], Variable]) -> Array[Assignment]
    def self.waiting(writes, owners, reading, cycles, decisions)
      # What a line reads is known, not which of its writes of a name does.
      several = writes.group_by { [_1.path, _1.line, _1.name, _1.owner] }.reject { |_, one| one.one? }.each_value.flat_map(&:itself).to_set
      writes.select do |write|
        next false if several.include?(write)

        reading.fetch([write.path, write.line, write.name], []).any? do |read|
          next false unless cycles.fetch(write.name, Set.new).include?(read)

          rows = [*owners, write.owner.to_s].filter_map { decisions.fetch([_1, read], nil) }.first(1)
          # What a module reads has its row on the classes that hold it.
          rows = decisions.each_value.select { _1.name == read } if rows.empty?
          rows.all? { _1.type.nil? && _1.reason == NO_WRITE_TYPED }
        end
      end
    end

    # The rows of a cycle that lost their type for another reason than the
    # wait for the cycle's own variables, though a write of the variable has
    # a type. A write that reads something an earlier round had no type for
    # yet, such as the result of a method, keeps its variable untyped, and
    # the rest of the cycle then reads an untyped value for good. Once all
    # else has settled, the rounds may look for the cycle's fixpoint again
    # without these rows, as if no write had been read.
    # @rbs assignments: Array[Assignment]
    # @rbs reads: Array[[String, Integer, String, String]]
    # @rbs variables: Array[Variable]
    #: (Array[Assignment], Array[[String, Integer, String, String]], Array[Variable]) -> Array[Variable]
    def self.stuck(assignments, reads, variables)
      cycles = cycles_of(assignments, reading_of(reads)).reject { |_, names| names.empty? }
      return [] if cycles.empty?

      typed = assignments.select { cycles.key?(_1.name) && _1.type != "untyped" }.to_set(&:name)
      names = cycles.select { |_, each| each.intersect?(typed) }.keys.to_set
      variables.select { _1.type.nil? && _1.reason != NO_WRITE_TYPED && names.include?(_1.name) }
    end

    # The variables that no write ever typed (NO_WRITE_TYPED), where another
    # variable has a type and a write of it still waits for one of them. A
    # write waits because its cycle may type what it reads later. Once the
    # rounds have settled nothing will, and the type leaves out what that
    # write gives: with `@tag = one ? @other : :plain`, the symbol.
    # @rbs assignments: Array[Assignment]
    # @rbs reads: Array[[String, Integer, String, String]]
    # @rbs variables: Array[Variable]
    # @rbs related: Hash[String, Array[String]]
    #: (Array[Assignment], Array[[String, Integer, String, String]], Array[Variable], Hash[String, Array[String]]) -> Array[Variable]
    def self.never_typed(assignments, reads, variables, related)
      never = variables.select { _1.type.nil? && _1.reason == NO_WRITE_TYPED }
      return [] if never.empty?

      reading = reading_of(reads)
      cycles = cycles_of(assignments, reading)
      writes = assignments.group_by(&:name)
      decisions = variables.to_h { [[_1.owner, _1.name], _1] } #: Hash[[String, String], Variable]
      left_out = variables.any? do |row|
        next false if row.type.nil?

        [[row.owner], [row.owner, *related.fetch(row.owner, [])]].any? { |owners| waiting(writes.fetch(row.name, []), owners, reading, cycles, decisions).any? }
      end
      left_out ? never : []
    end

    # The variables that have a type in one of two rounds and none in the
    # other, each with its type.
    # @rbs before: Array[Variable]
    # @rbs after: Array[Variable]
    #: (Array[Variable], Array[Variable]) -> Array[Variable]
    def self.taking_turns(before, after)
      rows = before.to_h { [[_1.owner, _1.name], _1] }
      after.filter_map do |row|
        other = rows.fetch([row.owner, row.name], nil)
        next if other.nil? || row.type.nil? == other.type.nil?

        row.type.nil? ? other : row
      end
    end

    # The last round's variables, where one whose type came a round late
    # waits again (NO_WRITE_TYPED). `@copy` had no type while the method that
    # its write calls had no result. Now the write has its type, but what
    # `@user = @copy` gave was read before that, so it is untyped once more.
    # Counting it would take the type of @user, and the one of `@copy` along
    # in the round after, and so on for good. The write that a row's reason
    # names says that it is such a one: it has a type by now, or it reads
    # another such variable. A write that is untyped by itself keeps its
    # variable untyped, and all that read it. In a round that changes nothing
    # no row is such a one, so the rounds end where they would without this.
    # @rbs rows: Array[Variable]
    # @rbs assignments: Array[Assignment]
    # @rbs reads: Array[[String, Integer, String, String]]
    # @rbs related: Hash[String, Array[String]]
    #: (Array[Variable], Array[Assignment], Array[[String, Integer, String, String]], Hash[String, Array[String]]) -> Array[Variable]
    def self.waiting_rows(rows, assignments, reads, related)
      reading = reading_of(reads)
      cycles = cycles_of(assignments, reading)
      writes = assignments.select { cycles.fetch(_1.name, Set.new).any? }.group_by(&:name)
      # A reason names a line, which may hold other writes of the name. One
      # that says KEYS_LOST names a write that has a type and gives none.
      blamed = {} #: Hash[Variable, Array[Assignment]]
      rows.each do |row|
        next if row.type || (reason = row.reason).nil? || reason.include?(KEYS_LOST)

        named = writes.fetch(row.name, []).select { reason.start_with?("the value written at #{_1.path}:#{_1.line} is ") }
        untyped = named.select { write_reason(_1) }
        blamed[row] = untyped if named.one? || (untyped.empty? && named.any?)
      end
      late = blamed.select { |_, untyped| untyped.empty? }.keys.to_set #: Set[Variable]
      return rows if late.empty?

      loop do
        found = rows.map { late.include?(_1) ? _1.with(reason: NO_WRITE_TYPED) : _1 }
        decisions = found.to_h { [[_1.owner, _1.name], _1] } #: Hash[[String, String], Variable]
        more = blamed.keys.reject { late.include?(_1) }.select do |row|
          untyped = blamed.fetch(row)
          [[row.owner], [row.owner, *related.fetch(row.owner, [])]].all? { |owners| waiting(untyped, owners, reading, cycles, decisions).size == untyped.size }
        end
        return found if more.empty?

        late.merge(more)
      end
    end

    # The reason a variable of a cycle keeps while no write gets a type.
    NO_WRITE_TYPED = "no write was typed: each write reads a variable of its cycle that no write from outside the cycle types, so sigfactory leaves it untyped" #: String

    # The reason of such a variable once the rounds have settled without a
    # type for it, so the writes that read it wait no longer.
    NEVER_TYPED = "no write was typed, and other variables read it, so sigfactory leaves it untyped" #: String

    # For each variable name, the names of the variables in its cycle: the
    # ones its writes read, directly or through other writes, that read it
    # back. A variable that reads itself is in its own cycle.
    # @rbs assignments: Array[Assignment]
    # @rbs reading: Hash[[String, Integer, String], Array[String]]
    #: (Array[Assignment], Hash[[String, Integer, String], Array[String]]) -> Hash[String, Set[String]]
    def self.cycles_of(assignments, reading)
      written = assignments.to_set(&:name)
      edges = {} #: Hash[String, Set[String]]
      assignments.each do |write|
        reading.fetch([write.path, write.line, write.name], []).each do |read|
          (edges[write.name] ||= Set.new) << read if written.include?(read)
        end
      end
      reached = edges.keys.to_h do |from|
        seen = Set.new #: Set[String]
        queue = edges.fetch(from).to_a
        while (name = queue.pop)
          queue.concat(edges.fetch(name, Set.new).to_a) if seen.add?(name)
        end
        [from, seen]
      end
      reached.to_h { |from, seen| [from, seen.select { reached.fetch(_1, Set.new).include?(from) }.to_set] }
    end

    # @rbs writes: Array[Assignment]
    # @rbs in_module: bool
    # @rbs settled: bool
    # @rbs later: Array[Assignment]
    #: (Array[Assignment], bool, bool, ?later: Array[Assignment]) -> [String?, String?]
    def self.variable(writes, in_module, settled, later: [])
      left = "so sigfactory leaves it untyped"
      return [nil, "a module writes it, and each class that includes the module holds its own, #{left}"] if in_module

      writes = writes.sort_by { [_1.path, _1.line] }
      outside = writes.find { _1.within.nil? || _1.singleton }
      return [nil, "it is written outside an instance method at #{outside.path}:#{outside.line}, #{left}"] if outside

      # A cycle that no write from outside it types has nothing to start from.
      return [nil, NO_WRITE_TYPED] if !writes.empty? && later.size == writes.size

      writes -= later
      writes.each do |write|
        reason = write_reason(write) or next
        return [nil, reason]
      end
      types = writes.map(&:type)
      lost = writes.find { _1.built && keys_lost?(_1.type) }
      return [nil, "the value written at #{lost.path}:#{lost.line} is `#{lost.type}`: #{KEYS_LOST}, #{left}"] if lost

      # Only Assigned sees whether a write in initialize can be skipped.
      types << "nil" unless settled
      typed(union(types), "its type", ", #{left}")
    end

    # @rbs write: Assignment
    #: (Assignment) -> String?
    def self.write_reason(write)
      refusal = unwritten(write.type) or return
      input = write.input ? " (first unknown: `#{write.input}`)" : ""
      "the value written at #{write.path}:#{write.line} is #{refusal}#{input}, so sigfactory leaves it untyped"
    end

    # An open hierarchy keeps possible writes in the type decision. Only
    # a write on this class or in its actual callback can explain it by
    # name. Do this after convergence: reasons also take part in a round.
    # @rbs variables: Array[Variable]
    # @rbs assignments: Array[Assignment]
    # @rbs concerns: Array[Assigned::Concern]
    #: (Array[Variable], Array[Assignment], Array[Assigned::Concern]) -> Array[Variable]
    def self.explain_concerns(variables, assignments, concerns)
      return variables if concerns.empty?

      by_name = assignments.group_by(&:name)
      by_owner = concerns.group_by { [_1.owner, _1.name] }
      variables.map do |row|
        callbacks = by_owner[[row.owner, row.name]]
        next row if row.type || !row.reason || !callbacks

        writes = by_name.fetch(row.name, []).select { _1.within && !_1.singleton }
        next row unless writes.any? { write_reason(_1) == row.reason }

        reasons = writes.filter_map do |write|
          next unless write.owner == row.owner || callbacks.any? { _1.wrote?(write) }

          write_reason(write)
        end.uniq
        next row if reasons.include?(row.reason)

        reason = reasons.one? ? reasons.fetch(0) : "the checker cannot tell which write reaches #{row.owner}, so sigfactory leaves it untyped"
        row.with(reason: reason)
      end
    end

    # Whether a round changed nothing: the same decisions, variables, and
    # parameters, in any order.
    # @rbs before: Decisions
    # @rbs after: Decisions
    #: (Decisions, Decisions) -> bool
    def self.settled?(before, after)
      before.methods.to_set == after.methods.to_set && before.variables.to_set == after.variables.to_set &&
        before.parameters.to_set == after.parameters.to_set
    end

    # Whether a round kept each type and gave one to a row that had none. As
    # many such rounds can follow each other as there are rows, so a chain of
    # them ends by itself, where a type that grows or comes and goes may never.
    # Rows that come and go with no type say nothing.
    # @rbs before: Decisions
    # @rbs after: Decisions
    #: (Decisions, Decisions) -> bool
    def self.grew?(before, after)
      with_types(before).proper_subset?(with_types(after))
    end

    # The rows with a type, each with it.
    #: (Decisions) -> Set[Array[String | bool | nil]]
    def self.with_types(found)
      methods = found.methods.filter_map { [_1.owner, _1.name, _1.singleton, _1.type] if _1.type } #: Array[Array[String | bool | nil]]
      variables = found.variables.filter_map { [_1.owner, _1.name, _1.type] if _1.type } #: Array[Array[String | bool | nil]]
      parameters = found.parameters.filter_map { [_1.owner, _1.method, _1.parameter, _1.type] if _1.type } #: Array[Array[String | bool | nil]]
      (methods + variables + parameters).to_set
    end
    private_class_method :with_types

    # Whether a round only gave types to rows that had none, or more classes
    # to rows that had one, as where a method that several others read gains
    # one of theirs a round. A list that is built in itself (`@rows =
    # [@rows]`) never ends that way, so the caller holds the number.
    # @rbs before: Decisions
    # @rbs after: Decisions
    #: (Decisions, Decisions) -> bool
    def self.grown?(before, after)
      pairs = [
        [before.methods.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }, after.methods.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }],
        [before.variables.to_h { [[_1.owner, _1.name], _1.type] }, after.variables.to_h { [[_1.owner, _1.name], _1.type] }],
        [before.parameters.to_h { [[_1.owner, _1.method, _1.parameter], _1.type] }, after.parameters.to_h { [[_1.owner, _1.method, _1.parameter], _1.type] }]
      ] #: Array[[Hash[Array[untyped], String?], Hash[Array[untyped], String?]]]
      # Filling an array result can coincide with the next link of an
      # unrelated chain. Give the checker another full round only while
      # some previously untyped row acquires a type. This is a scheduling
      # decision, never a reason to keep either type. LONGEST still applies.
      filled = false
      pairs.each_with_index do |(old, current), index|
        old.each do |key, type|
          next unless type

          value = current[key]
          return false unless value
          next if type == value || (arms(type) - arms(value)).empty?
          return false unless index.zero? && type == "::Array[untyped]" && /\A::Array\[(?:::[A-Z]\w*)+\]\z/.match?(value)

          filled = true
        end
      end
      return pairs.any? { |old, current| current.any? { |key, type| type && !old[key] } } if filled

      pairs.any? { |old, current| current.any? { |key, type| type && !(arms(type) - arms(old[key].to_s)).empty? } }
    end

    # The rows with a type, each by what names it, whatever the type is.
    # @rbs found: Decisions
    #: (Decisions) -> Set[Array[String | bool]]
    def self.typed_rows(found)
      methods = found.methods.filter_map { [_1.owner, _1.name, _1.singleton] if _1.type } #: Array[Array[String | bool]]
      variables = found.variables.filter_map { [_1.owner, _1.name] if _1.type } #: Array[Array[String | bool]]
      parameters = found.parameters.filter_map { [_1.owner, _1.method, _1.parameter, "parameter"] if _1.type } #: Array[Array[String | bool]]
      (methods + variables + parameters).to_set
    end

    # The type, or nil and the reason when RBS cannot read it: the checker
    # prints some types it keeps for itself.
    # @rbs type: String
    # @rbs what: String
    # @rbs tail: String
    #: (String, String, String) -> [String?, String?]
    def self.typed(type, what, tail)
      RBS::Parser.parse_type(type, require_eof: true)
      [type, nil]
    rescue RBS::ParsingError
      [nil, "#{what} would be `#{type}`, which RBS cannot read#{tail}"]
    end

    # Why a hash the code builds with its keys written out is not typed by
    # what the checker gives it. The checker widens such a hash to
    # Hash[Symbol, X], which is true but refuses the keyword and record
    # calls the code makes with it, as a model's create(attributes) does.
    KEYS_LOST = "the checker does not keep the keys of this hash, and that type would refuse the keyword calls the code makes with it" #: String
    
    # Whether an arm of the type is a hash keyed by Symbol, as the checker
    # gives a literal or a merge of one once it widens the keys.
    # @rbs type: String
    #: (String) -> bool
    def self.keys_lost?(type) = arms(type).any? { _1.start_with?("::Hash[::Symbol,") }
    
    # The hash of a method whose values are hashes with lost keys, with
    # nothing said of what is in it, nil where one is anything else.
    # @rbs types: Array[String]
    #: (Array[String]) -> String?
    def self.lost_hash(types)
      all = types.flat_map { spelled(_1) }.uniq - ["bot"]
      hashes = all.select { _1.start_with?("::Hash[") }
      return nil if hashes.empty? || (all - hashes - ["nil"]).any?

      all.include?("nil") ? "::Hash[untyped, untyped] | nil" : "::Hash[untyped, untyped]"
    end

    # Why the type may not be written, as the words a reason ends with, or
    # nil when it may. selfs is true for a method's result, where
    # self is written: it means the object that the method is called on.
    # @rbs type: String
    # @rbs selfs: bool
    #: (String, ?selfs: bool) -> String?
    def self.unwritten(type, selfs: false)
      arms = arms(type)
      return "untyped" if arms.include?("untyped")

      bad = arms.find { UNWRITTEN.include?(_1) && !(selfs && _1 == "self") }
      bad && "#{bad}, which sigfactory does not write as a type"
    end

    # The union of the types, the same whatever order they come in, with
    # each arm once and nil last.
    # @rbs types: Array[String]
    #: (Array[String]) -> String
    def self.union(types)
      arms = types.flat_map { arms(_1) }.map { _1.gsub(LOGIC, "bool") }.uniq
      arms -= %w[true false] if arms.include?("bool")
      nil_arm = arms.delete("nil")
      arms = arms.sort.map { _1.start_with?("^") ? "(#{_1})" : _1 }
      arms << "nil" if nil_arm
      arms.join(" | ")
    end

    # The classes whose every object a condition takes as true, and which no
    # module or class above nil and false stands for.
    ALWAYS_TRUE = %w[::String ::Symbol ::Integer ::Float ::Array ::Hash].to_set.freeze #: Set[String]

    # Whether a condition takes every value of the type as true. Object,
    # Kernel, and an interface can hold nil without naming it, so only these
    # classes count.
    # @rbs type: String?
    #: (String?) -> bool
    def self.always_true?(type)
      return false unless type

      arms(type.delete_prefix("(").delete_suffix(")")).all? { ALWAYS_TRUE.include?(_1.strip.sub(/\[.*\]\z/m, "")) }
    end

    # A proc type with parameters that nobody knows, as a block of a method
    # has them. The checkers print `^ -> untyped` for `^(?) -> untyped`, and
    # RBS reads that as a proc that takes nothing, which refuses the call
    # `rule.call(order)`.
    OPEN_PROC = /\^ (?=->|\[self: |\??\{)/ #: Regexp

    # The arms of a union as Steep prints it, split where a bar stands
    # outside brackets, braces, parentheses, and string literals. A proc
    # type is an arm like any other: a union that it gives has parentheses.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.arms(type)
      text = type.strip.gsub(OPEN_PROC, "^(?) ")
      text = text[1...-1].to_s.strip while wrapped?(text)
      return [text] unless text.include?("|")

      arms = [] #: Array[String]
      depth = 0
      quote = nil #: String?
      start = 0
      text.each_char.with_index do |char, index|
        if quote
          quote = nil if char == quote
        elsif char == '"' || char == "'"
          quote = char
        elsif "([{".include?(char)
          depth += 1
        elsif ")]}".include?(char)
          depth -= 1
        elsif char == "|" && depth.zero?
          arms << text[start...index].to_s.strip
          start = index + 1
        end
      end
      arms << text[start..].to_s.strip
      arms.flat_map { _1 == text ? [_1] : arms(_1) }
    end

    # The class of a literal type, by its text.
    LITERAL_CLASSES = [[/\A-?\d+\z/, "::Integer"], [/\A"(?:[^"\\]|\\.)*"\z/, "::String"], [/\A:\w+[?!=]?\z/, "::Symbol"]].freeze #: Array[[Regexp, String]]

    # What a generic class or a tuple holds, in a type's text.
    HELD = /\[(?:[^\[\]]|\g<0>)*\]/ #: Regexp

    # The type arguments of a generic class's text, split where a comma
    # stands outside brackets.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.arms_of_arguments(text)
      inner = text[(text.index("[").to_i + 1)...-1].to_s
      return [inner.strip] unless inner.include?(",")

      found = [] #: Array[String]
      depth = 0
      start = 0
      inner.each_char.with_index do |char, index|
        depth += 1 if "([{".include?(char)
        depth -= 1 if ")]}".include?(char)
        next unless char == "," && depth.zero?

        found << inner[start...index].to_s.strip
        start = index + 1
      end
      found << inner[start..].to_s.strip
    end

    # Whether one pair of parentheses holds the whole text.
    # @rbs text: String
    #: (String) -> bool
    def self.wrapped?(text)
      return false unless text.start_with?("(") && text.end_with?(")")

      depth = 0
      text.each_char.with_index do |char, index|
        depth += 1 if char == "("
        depth -= 1 if char == ")"
        return false if depth.zero? && index < text.size - 1
      end
      true
    end
  end
end
