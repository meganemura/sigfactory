# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "literal"
require_relative "closed_world"
require_relative "names/computed_names"
require_relative "names/data_names"
require_relative "names/elsewhere"
require_relative "facts"
require_relative "doubts/captured_self"
require_relative "outline"
require_relative "results"
require_relative "placed_arguments"
require_relative "names/ruby_calls"
require_relative "names/settled_sends"
require_relative "specs"
require_relative "trees"

module Sigfactory
  # The parameter types of the app's own private methods and of each
  # initialize, from every call that can reach the method. It is pure: the
  # calls the checker reached, the names found in the text of the checked
  # code, and the methods in; a type or the reason it stays untyped out,
  # per parameter. It knows no checker, no file, and no Rails.
  #
  # A parameter's type is a claim about every caller, so it is written only
  # when every call that can reach the method is seen, resolved by the
  # checker, and passes a typed value. Ruby limits who can call a private
  # method to the instances of its class (an implicit self or `self.`), so
  # those calls are a fact of the text; `new` hands its arguments to
  # initialize. Anything that may reach the method without the checker
  # saying so leaves every parameter untyped, with that place as the
  # reason.
  module Parameters
    # A call the checker read. kind is "typed" when the checker resolved
    # it, else "untyped" (its receiver is untyped), "no_method", "error",
    # or "unknown". receiver is the node of the receiver as the parser
    # names it ("self", "lvar", "const"), nil for a call with none, and
    # receiver_type the type the checker gave it. reached holds the methods
    # a typed call reached ("::Shop#price", "::Shop.new"). Each argument
    # is its node and the type the checker gave it; keywords hold the
    # `name: value` pairs by name. spread names what keeps the arguments
    # from being matched to parameters one by one (a splat, a keyword
    # splat, forwarded arguments), nil when nothing does.
    Call = Data.define(
      :path, #: String
      :line, #: Integer
      :name, #: String
      :kind, #: String
      :receiver, #: String?
      :receiver_type, #: String?
      :reached, #: Array[String]
      :arguments, #: Array[[String, String]]
      :keywords, #: Hash[String, String]
      :spread, #: String?
      :placed, #: PlacedArguments::Placed?
      :gives #: String?
    )

    class Call
      # @rbs path: String
      # @rbs line: Integer
      # @rbs name: String
      # @rbs kind: String
      # @rbs receiver: String?
      # @rbs receiver_type: String?
      # @rbs reached: Array[String]
      # @rbs arguments: Array[[String, String]]
      # @rbs keywords: Hash[String, String]
      # @rbs spread: String?
      # @rbs placed: PlacedArguments::Placed? -- what a splat leaves in its place, nil where that is not known
      # @rbs gives: String? -- the type of its result, nil where it holds for one overload alone or is not known
      #: (path: String, line: Integer, name: String, kind: String, receiver: String?, receiver_type: String?, reached: Array[String], arguments: Array[[String, String]], keywords: Hash[String, String], spread: String?, ?placed: PlacedArguments::Placed?, ?gives: String?) -> void
      def initialize(path:, line:, name:, kind:, receiver:, receiver_type:, reached:, arguments:, keywords:, spread:, placed: nil, gives: nil) = super
    end

    # The methods a typed call reached. The checkers write the places of a
    # tuple and the keys of a record as methods of their own and name no
    # declaration for them, though Array or Hash answers the call, and a
    # definition of the code may stand in place of theirs (ReplacedCalls).
    # @rbs reached: Array[String]
    # @rbs name: String
    # @rbs type: String?
    #: (Array[String], String, String?) -> Array[String]
    def self.answered(reached, name, type)
      return reached unless reached.empty? && type

      Results.arms(type).filter_map { |arm| { "[" => "::Array##{name}", "{" => "::Hash##{name}" }[arm[0].to_s] }.uniq.sort
    end

    # A name found in the text of the checked code: a symbol or a string
    # that something may call by name ("symbol", "string"), or a call of
    # the send family whose name is no literal ("dynamic", or "public" when
    # the call reaches public methods alone). owner is the class or module
    # it is written in ("::Shop"), nil at the top. A "relay" passes
    # another selector through a literal dispatch primitive. Its final
    # visibility, receiver and argument count are not established.
    #
    # A "published" name is one a `public` or `protected` names, so a call on
    # any receiver may reach the method it makes callable there, nil where
    # the text does not give it. A "hides" name is a def of the app's own
    # that takes the place of `private` or its kind. A "block" name is one a call with no
    # receiver, or on self, writes in a block: the checker reads it on the
    # self of the code around, and instance_eval may run it on another. It
    # is "iterated" where only calls of KEEPERS take the blocks around it,
    # which around names, and an iterator that the checked code defines itself
    # and that may run its block on another object is a "defines" name.
    # A "super" name is the method a super hands its arguments up from, where
    # the classes do not say what stands above it (Frame), nil where the text
    # does not give the name; around has the class it is on, where the text
    # says which, or LET in a block of RSpec's `let`, and a "lets" name is a
    # def of the checked code by the name of one. A "loose" name is a computed send in a block,
    # whose self may be any object. A "made" name is one that Rails makes of
    # what a class macro takes. A "run" name is a word of a string that
    # is run as code, or of one given to ERB, nil where the text does not
    # give the string. A "partly" name
    # is one of which the text gives the start and the end, with a null
    # character where the rest stands. An "affix" is a word of Elsewhere::JOINERS.
    # A "matcher" name is a predicate that a matcher of RSpec calls on the
    # value it is given, with what the matcher takes.
    # A "builds" name is the string "new" where the call may run it as a
    # method: the word is a value of many a hash and comparison, so no other
    # string of it counts. An "again" name is a call of initialize written
    # out, which runs it on an object that new has built already. A "taker"
    # is a call that takes `new` as the name of an action (ACTION_TAKERS), a
    # "builder" one a computed send on a self that may be a class, in owner or,
    # where it is nil, anywhere, and
    # a "given" name is one that an alias or a delegator makes a method of.
    #
    # passes is, for a call of the send family, how many positional
    # arguments it hands the method it names, nil when that is not plain
    # (a splat, a keyword, or for any other name), and 0 for a name by which
    # a library runs a method with no argument (DataNames::BARE), and for a
    # "block" or an "iterated" one of a call written with none.
    Name = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String?
      :name, #: String?
      :how, #: String
      :passes, #: Integer?
      :around #: Array[String]
    )

    # The names of the texts, found by how they stand there and by the word.
    # Each method asks for a few of them in every round, and a large app has
    # tens of thousands: a walk over all of them for each method took a
    # minute of a run.
    class Names
      # @rbs @names: Array[Name]
      # @rbs @said: Hash[Array[String], Array[Name]]
      # @rbs @words: Hash[Array[String], Hash[String?, Array[[Name, Integer]]]]

      # The classes that the methods know, each with the ones above it.
      attr_reader :classes #: Set[String]

      # @rbs names: Array[Name]
      # @rbs classes: Set[String]
      #: (Array[Name], ?Set[String]) -> void
      def initialize(names, classes = Set.new)
        @names = names
        @classes = classes
        @said = {}
        @words = {}
      end

      # The names that stand in one of the ways, in the order of the texts.
      # @rbs hows: Array[String]
      #: (Array[String]) -> Array[Name]
      def said(hows) = @said[hows] ||= @names.select { hows.include?(_1.how) }

      # Those of them that are one of the words, in the same order.
      # @rbs hows: Array[String]
      # @rbs words: Array[String?]
      #: (Array[String], Array[String?]) -> Array[Name]
      def spelled(hows, words)
        by_word = @words[hows] ||= said(hows).each_with_index.to_a.group_by { |name, _| name.name }
        words.uniq.flat_map { by_word.fetch(_1, []) }.sort_by(&:last).map(&:first)
      end
    end

    # A method whose parameters may be typed here: a private instance
    # method, or an initialize. callers holds the classes and modules whose
    # instances run it: its owner and every one that inherits or includes
    # it. open is the reason every parameter stays untyped whatever the
    # calls say, nil when the calls decide.
    #
    # A public class method is named
    # `self.name`, so its decisions key apart from an instance method of the
    # same name without a field the results file would carry for every
    # row. Its callers are the types a call of its name may be made on:
    # `singleton(...)` of the class and of each class that inherits it.
    # forwarders are the declarations whose bodies pass their arguments on
    # to it unchanged, as a relation or a collection proxy of a model
    # passes a call of the model class method name to that method, so a
    # call that reaches one of them reaches the method too. above holds the
    # superclasses and modules the callers' instances also run code of.
    # unfollowed gives, by the kind of a rest (`rest`, `keyrest`), why the
    # body may change the list of values or hand it on whole (Rests), nil
    # where it does neither: a type of each value then says nothing of what
    # the body reads. unasked names what may run the method with no argument
    # where no call says so, and the method then leaves each value to its
    # default.
    Method = Data.define(
      :owner, #: String
      :name, #: String
      :parameters, #: Array[Facts::Parameter]
      :callers, #: Array[String]
      :open, #: String?
      :forwarders, #: Array[String]
      :above, #: Array[String]
      :unfollowed, #: Hash[String, String]
      :unasked #: String?
    )

    class Method
      # @rbs owner: String
      # @rbs name: String
      # @rbs parameters: Array[Facts::Parameter]
      # @rbs callers: Array[String]
      # @rbs open: String?
      # @rbs forwarders: Array[String]
      # @rbs above: Array[String]
      # @rbs unfollowed: Hash[String, String]
      # @rbs unasked: String?
      #: (owner: String, name: String, parameters: Array[Facts::Parameter], callers: Array[String], open: String?, ?forwarders: Array[String], ?above: Array[String], ?unfollowed: Hash[String, String], ?unasked: String?) -> void
      def initialize(owner:, name:, parameters:, callers:, open:, forwarders: [], above: [], unfollowed: {}, unasked: nil) = super
    end

    # Where a node is written: the kind of the body around it, and the def
    # it is in. In a "class" body with a plain superclass, a def overrides
    # only what the classes say. A "module" may be prepended anywhere, and a
    # "loose" body (a block, a singleton) belongs to an object or a class
    # that the text does not name. An "own" body defines on the class itself.
    #
    # data has the literals of the text that a call takes as plain data
    # (DataNames), each with what would take that away. sure says that the
    # nesting spells the name of the class around it. on is that class where a
    # def there, or a define_method in blocks that keep self, defines on it
    # whatever the kind, and unnamed says that the node is in a define_method
    # whose name the text does not give.
    #
    # steady says that self is the class around: the body itself, or a method
    # of its own, there or in the ClassMethods of a module, and in a block that
    # a list there runs, which rest names where it is what `*names` takes. The
    # block of a define_method there runs on the objects of the class, and
    # objects is the class or the module.
    Frame = Data.define(
      :kind, #: String
      :name, #: String?
      :sure, #: bool
      :data, #: Hash[Prism::Node, Array[String]]
      :on, #: String?
      :unnamed, #: bool
      :steady, #: bool
      :rest, #: Symbol?
      :objects #: String?
    )

    # What was decided for one parameter: its type, or nil with the reason.
    Decision = Data.define(
      :owner, #: String
      :method, #: String
      :parameter, #: String
      :type, #: String?
      :reason #: String?
    )

    # The calls that hand a method its name as a value: one of these with
    # a name that is no literal may call any private method of self, or of
    # its receiver.
    # The sends and method objects are ClosedWorld's, which every rule reads.
    BY_NAME = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, :define_method, :alias_method, :try, :try!].map(&:to_s).uniq.freeze #: Array[String]

    # The calls that may run a method that a string among their arguments
    # names: these, the folds, and any call with no receiver.
    HANDS_ON = [*BY_NAME, "inject", "reduce"].freeze #: Array[String]

    # A Method object can receive its arguments later. Only immediate
    # dispatch consumes one selector and forwards the remaining arguments.
    IMMEDIATE = %w[send __send__ public_send try try!].freeze #: Array[String]

    # The ones among them that call public methods alone: Ruby's public_send
    # and public_method refuse a private method, and Active Support's try
    # calls public_send. Such a call cannot reach a private method or an
    # initialize, so it opens only a public method.
    PUBLIC_BY_NAME = %w[public_send public_method public_instance_method try try!].freeze #: Array[String]

    # Calls whose symbols name a method only to change how it is called:
    # `private :price` does not call price.
    VISIBILITY = %w[private public protected private_constant private_class_method].freeze #: Array[String]

    # Calls that ask whether a method is there and hand it to nobody.
    ASKING = %w[respond_to? method_defined? public_method_defined? private_method_defined? protected_method_defined?].freeze #: Array[String]

    # The ones among them that open a private method to a receiver.
    PUBLISHING = %w[public protected].freeze #: Array[String]

    # The methods of Ruby's collections, and of every object, that call
    # their block on the self it was written with. Active Record and Active
    # Support answer several of them, and hand the block on as it came.
    ITERATORS = %w[each each_with_index each_with_object each_entry each_slice each_cons each_pair each_key each_value reverse_each
                   map map! collect flat_map filter_map select select! filter filter! reject reject! partition group_by index_by
                   find detect find_index index rindex any? all? none? one? count sum inject reduce min_by max_by minmax_by sort sort_by
                   sort_by! uniq zip to_h to_set transform_values transform_values! transform_keys delete_if keep_if take_while
                   drop_while chunk_while slice_when times upto downto step loop tap then fetch
                   find_each find_in_batches in_batches].freeze #: Array[String]

    # The calls of a test class's body whose block Active Support runs on an
    # object of the class, which is the self the checker gives it, and the
    # helpers of Minitest and Rails that yield to theirs where it stands.
    TESTS = %w[test setup teardown].freeze #: Array[String]
    YIELDERS = %w[assert_difference assert_no_difference assert_changes assert_no_changes assert_raises assert_raise assert_nothing_raised assert_throws
                  assert_output assert_silent capture_io stub_const travel travel_to travel_back freeze_time
                  perform_enqueued_jobs assert_enqueued_jobs assert_no_enqueued_jobs assert_enqueued_with assert_performed_jobs assert_no_performed_jobs assert_performed_with
                  assert_emails assert_no_emails assert_enqueued_emails assert_no_enqueued_emails assert_enqueued_email_with
                  assert_broadcasts assert_no_broadcasts assert_broadcast_on
                  assert_queries_count assert_no_queries assert_queries_match assert_no_queries_match].freeze #: Array[String]
    KEEPERS = (ITERATORS + TESTS + YIELDERS).freeze #: Array[String]

    # The classes whose methods every object runs, and the top of a file,
    # where a def is a method of Object.
    EVERYONE = ["", "::Object", "::Kernel", "::BasicObject"].freeze #: Array[String]

    # The calls whose block becomes the body of a method.
    BODIES = %i[define_method define_singleton_method].freeze #: Array[Symbol]

    # RSpec's calls that make their block the method of a name: `let(:order) { }`.
    # A super in it runs the method of that name of the group around.
    LETS = %w[let let! subject subject!].freeze #: Array[String]
    # What stands for the class of a super in such a block.
    LET = "let" #: String

    # The calls that run their block as the body of the class they are on.
    ON_SELF = %i[class_eval class_exec].freeze #: Array[Symbol]

    # The types of a receiver that may be an instance of any class.
    ANY = %w[untyped top ::Object ::BasicObject ::Kernel].freeze #: Array[String]

    # The kinds of parameters a type is written for: a block stays untyped.
    # The type of a rest is the type of each value in it.
    TYPED_KINDS = %w[req opt keyreq key rest keyrest].freeze #: Array[String]

    # The kinds that hold any number of values.
    RESTS = %w[rest keyrest].freeze #: Array[String]

    # A type with a list or a hash in it. The body reads each value of a rest
    # under the name that a block gives it, and a change of the value by that
    # name is not followed back to the call.
    CHANGEABLE = /::(?:Array|Hash|Set)\b|\A[\[{]|\| [\[{]/ #: Regexp

    # The decisions for the parameters of the methods.
    # @rbs methods: Array[Method]
    # @rbs calls: Array[Call]
    # @rbs names: Array[Name]
    # @rbs elsewhere: Elsewhere?
    # @rbs unchecked: Hash[String, String]
    # @rbs fitted: Array[[Regexp, String]]? -- the names put together in the texts, where SPELLED_CALLERS is taken
    # @rbs defaults: Hash[[String, String, String], String]? -- the type of each literal default, by owner, method, and parameter, where a call with no known receiver is weighed by what it passes
    # @rbs kept: Hash[[String, bool], UnsharedObjects::Kept] -- the classes whose objects no library holds, by name and whether the methods are the class's own
    #: (Array[Method], Array[Call], Array[Name], ?elsewhere: Elsewhere?, ?unchecked: Hash[String, String], ?fitted: Array[[Regexp, String]]?, ?defaults: Hash[[String, String, String], String]?, ?kept: Hash[[String, bool], UnsharedObjects::Kept]) -> Array[Decision]
    def self.decide(methods, calls, names, elsewhere: nil, unchecked: {}, fitted: nil, defaults: nil, kept: {})
      by_name = calls.group_by(&:name)
      classes = methods.flat_map(&:callers).to_set
      all = Names.new(names, classes)
      written = fitted ? Names.new(spelled(names), classes) : all
      sends = by_value(calls)
      # A call that takes its name from a value names nothing itself.
      named_sends = fitted ? sends.reject { BY_NAME.include?(_1.name) && !%w[sym str].include?(_1.arguments.first&.first) } : sends
      methods.flat_map do |method|
        typed = method.parameters.select { TYPED_KINDS.include?(_1.kind) && _1.name }
        next [] if typed.empty?

        if (held = kept.fetch([method.owner, false], nil))
          next settle(method, typed, held, by_name, all, defaults || {}, public: false)
        end

        # A reason the checked code gives holds whichever checker read it,
        # so it comes before a file one checker gave no answer for: the
        # same code then gets the same reason from Steep and from scarp.
        # The premise is about private methods: a new reaches initialize by
        # another way than its name.
        premised = !fitted.nil? && method.name != "initialize"
        loose = defaults && unresolved(method, by_name)
        empty = [] #: Array[String]
        reason = method.open || opening(method, by_name, premised ? named_sends : sends, premised ? written : all, weighed: loose, empty:) ||
                 (premised ? assembled(method, fitted || []) : nil) || outside(method, elsewhere, spelled: premised, empty:) || unread(method, unchecked)
        if reason
          next typed.map { Decision.new(owner: method.owner, method: method.name, parameter: _1.name.to_s, type: nil, reason: reason) }
        end

        types(run_with(method, empty), reaching(method, by_name), loose: loose || [], defaults: defaults || {}).map do |parameter, (type, why)|
          Decision.new(owner: method.owner, method: method.name, parameter: parameter, type: type, reason: why)
        end
      end
    end

    # Research, on only with SIGFACTORY_SPELLED_CALLERS=1: what the
    # parameters of a private method take for granted, which a run can
    # withdraw. A call by a computed name (a send of a value, a string with
    # an interpolation run as code) may reach any method, so one such line
    # anywhere leaves every private method of the app open. The premise
    # says that none of them reaches a private method whose name no text
    # spells. What a text does spell still opens the method: its name as a
    # symbol or a string, in a file the check does not read too, and an
    # interpolated string or symbol that its name fits (Parameters.fitted).
    # A type the callers do not all give stays untyped as before.
    SPELLED_CALLERS = "no code calls a private method of the app's own by a name that is put together at run time and written nowhere" #: String

    # The texts that hold an interpolated string or symbol, or a word of
    # one, that some name fits: each as a pattern with its place, in which
    # an interpolation stands for any part of a name. An interpolation
    # with no part of a name beside it spells nothing, and is the
    # premise's to answer for.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[[Regexp, String]]
    def self.fitted(texts)
      texts.flat_map do |path, text| #$ [Regexp, String]
        next [] unless text.include?("\#{")

        found = [] #: Array[[Regexp, String]]
        run = Set.new #: Set[Integer]
        nodes = [Prism.parse(path.end_with?(".erb") ? Elsewhere.ruby_of(text) : text).value] #: Array[Prism::Node]
        while (node = nodes.pop)
          nodes.concat(node.compact_child_nodes)
          run << node.arguments&.arguments&.first&.location&.start_offset.to_i if node.is_a?(Prism::CallNode) && ClosedWorld::STRING_EVALS.include?(node.name)
          next unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

          # A call takes the whole string as the name, so a text with more
          # in it is none; code in a string may call each of its words.
          words = spelled_words(node.parts)
          next unless run.include?(node.location.start_offset) || words == [filled(node.parts)]

          words.each do |word|
            next unless word.include?("\0") && word.match?(/[^\0]/)

            found << [/\A#{word.split("\0", -1).map { Regexp.escape(_1) }.join(".*")}\z/, "#{path}:#{node.location.start_line}"]
          end
        end
        found
      end
    end

    # The words of an interpolated string that may name a method, with a
    # null character where a value is put in.
    # @rbs parts: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[String]
    def self.spelled_words(parts) = filled(parts).scan(/[a-zA-Z_\0[^\x00-\x7F]][\w\0[^\x00-\x7F]]*[?!=]?/).map(&:to_s).uniq

    # The text of an interpolated string with a null character where a
    # value is put in, and a space for one the text writes itself.
    # @rbs parts: Array[Prism::Node]
    #: (Array[Prism::Node]) -> String
    def self.filled(parts) = parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub.tr("\0", " ") : "\0" }.join

    # The names a run reads under the premise: a computed name is left
    # out, and code in a string counts for the words it spells.
    # @rbs names: Array[Name]
    #: (Array[Name]) -> Array[Name]
    def self.spelled(names)
      names.reject { _1.name.nil? && %w[dynamic loose relay public published run builder].include?(_1.how) }
    end

    # Why a name put together from the texts may be the method's, nil when
    # none fits it.
    # @rbs method: Method
    # @rbs fitted: Array[[Regexp, String]]
    #: (Method, Array[[Regexp, String]]) -> String?
    def self.assembled(method, fitted)
      _, place = fitted.find { |pattern, _| pattern.match?(method.name) }
      place && "a name put together at #{place} may be #{method.name}, so sigfactory leaves its parameters untyped"
    end

    # The parameters of the app's public methods, from every call of the
    # method's name. A gem has callers that no text shows, so only an app's
    # are decided so.
    #
    # A public method may be called on any receiver and from anywhere. The
    # method says itself (open) where something outside the app's text may
    # run it: a library whose text calls the name with arguments that fit or
    # holds it as a value (LibraryNames), Rails, or a view that is not read.
    # In the app's text a symbol, a string, a call of the send family, or a
    # file the check does not read that holds the name keeps the parameters
    # untyped. Every call that is left passes its arguments, whether the
    # checker resolved it or not: where the receiver is not known and the
    # arguments fit, the call may reach the method, and it has to pass what
    # the others do (Parameters.types).
    #
    # What no text shows is taken for granted, and a run can withdraw it.
    CLOSED_WORLD = "no library calls a public method of the app's own by a name that neither its text nor the app's writes as a whole" #: String

    # @rbs methods: Array[Method]
    # @rbs calls: Array[Call]
    # @rbs names: Array[Name]
    # @rbs unread: Hash[String, String]
    # @rbs defaults: Hash[[String, String, String], String] -- the type of each literal default, by owner, method, and parameter
    # @rbs kept: Hash[[String, bool], UnsharedObjects::Kept] -- as decide takes it
    #: (Array[Method], Array[Call], Array[Name], Hash[String, String], ?defaults: Hash[[String, String, String], String], ?kept: Hash[[String, bool], UnsharedObjects::Kept]) -> Array[Decision]
    def self.decide_public(methods, calls, names, unread, defaults: {}, kept: {})
      by_name = calls.group_by(&:name)
      sends = by_value(calls)
      all = Names.new(names)
      methods.flat_map do |method|
        typed = method.parameters.select { TYPED_KINDS.include?(_1.kind) && _1.name }
        next [] if typed.empty?

        if (held = kept.fetch([method.owner, method.name.start_with?("self.")], nil))
          next settle(method, typed, held, by_name, all, defaults, public: true)
        end

        place = unread.fetch(word_of(method), nil)
        empty = [] #: Array[String]
        reason = if method.open
                   "#{method.open}, so sigfactory leaves its parameters untyped"
                 else
                   public_opening(method, by_name, sends, all, empty) ||
                     (place ? "#{place} names it, and the check does not read that file, so sigfactory leaves its parameters untyped" : nil)
                 end
        if reason
          next typed.map { Decision.new(owner: method.owner, method: method.name, parameter: _1.name.to_s, type: nil, reason: reason) }
        end

        types(run_with(method, empty), reaching(method, by_name), loose: loose(method, by_name, all), defaults:, public: true).map do |parameter, (type, why)|
          Decision.new(owner: method.owner, method: method.name, parameter: parameter, type: type, reason: why)
        end
      end
    end

    # The method with the first of what runs it with no argument.
    # @rbs method: Method
    # @rbs empty: Array[String]
    #: (Method, Array[String]) -> Method
    def self.run_with(method, empty) = empty.empty? ? method : method.with(unasked: method.unasked || empty.first)
    private_class_method :run_with

    # The parameters of a method whose object, or whose class for a method of
    # its own, no library holds (UnsharedObjects). So a name that some text
    # spells, and a send by a computed name, count only where the texts show
    # that they run on one. A call of the name on a value that nobody knows
    # counts as it does for any public method: the texts are followed by a list
    # of ways, and such a call may be the end of one that is not on it. A matcher
    # of RSpec counts too: a group makes its subject from the class it is told,
    # so no text shows the object that the matcher runs the predicate on.
    # @rbs method: Method
    # @rbs typed: Array[Facts::Parameter]
    # @rbs held: UnsharedObjects::Kept
    # @rbs by_name: Hash[String, Array[Call]]
    # @rbs names: Names
    # @rbs defaults: Hash[[String, String, String], String]
    # @rbs public: bool
    #: (Method, Array[Facts::Parameter], UnsharedObjects::Kept, Hash[String, Array[Call]], Names, Hash[[String, String, String], String], public: bool) -> Array[Decision]
    def self.settle(method, typed, held, by_name, names, defaults, public:)
      bare = called_as(method)
      left = "so sigfactory leaves its parameters untyped"
      sites = (held.calls | held.maybe).select { _3 == bare }
      there = by_name.fetch(bare, [])
      sure = reaching(method, { bare => there })
      read = there.to_set { [_1.path, _1.line, _1.name] }
      open = unsettled(method, held, by_name, names, public:) - sure
      reason = if method.open then method.open.to_s.end_with?(left) ? method.open : "#{method.open}, #{left}"
               elsif held.named.include?(bare) then "a text calls #{bare} on it by its name, #{left}"
               elsif !public && (why = published(method, names)) then "#{why}, #{left}"
               elsif (place = sites.find { !read.include?(_1) }) then "the check does not read the call at #{place[0]}:#{place[1]}, #{left}"
               elsif (why = through_super(method, names) || in_a_string(method, names)) then "#{why}, #{left}"
               elsif public && (matcher = names.spelled(%w[matcher], [bare]).first) then "a matcher at #{matcher.path}:#{matcher.line} may run #{bare}, #{left}"
               elsif sure.empty? && open.empty? then "no call the checker read reaches it, #{left}"
               end
      return typed.map { Decision.new(owner: method.owner, method: method.name, parameter: _1.name.to_s, type: nil, reason: reason) } if reason

      types(method, sure, loose: open, defaults:, public:).map do |parameter, (type, why)|
        Decision.new(owner: method.owner, method: method.name, parameter: parameter, type: type, reason: why)
      end
    end

    # The calls of the name that may reach a method of a kept object, though the
    # checker does not say what they reach. A private method runs on self alone.
    # A `new` says which other class it builds. A call on self runs on a kept
    # object only where the texts say that it may.
    # @rbs method: Method
    # @rbs held: UnsharedObjects::Kept
    # @rbs by_name: Hash[String, Array[Call]]
    # @rbs names: Names
    # @rbs public: bool
    #: (Method, UnsharedObjects::Kept, Hash[String, Array[Call]], Names, public: bool) -> Array[Call]
    def self.unsettled(method, held, by_name, names, public:)
      known = held.calls | held.maybe
      loose(method, by_name, names).reject do |call|
        alone = call.receiver.nil? || call.receiver == "self"
        if method.name == "initialize" then builds_another?(call, method.callers.to_set, method.above)
        elsif !public then !alone
        else alone && !known.include?([call.path, call.line, call.name])
        end
      end
    end

    # How many positional arguments a call of the send family hands the
    # method it names, when that count is plain: no splat, no keyword, and
    # a call that consumes its selector at once (IMMEDIATE). nil otherwise,
    # as for a method object, which takes its arguments later.
    # @rbs call: Call
    #: (Call) -> Integer?
    def self.passed(call)
      plain = IMMEDIATE.include?(call.name) && !call.spread && call.keywords.empty? && !call.arguments.empty?
      plain ? call.arguments.size - 1 : nil
    end

    # Whether a send by a computed name that hands on count arguments and no
    # keyword can run the method. With none, one that a parameter requires
    # is missing, and Ruby raises before the body runs. With any, the name
    # may be `send` or `method`, which takes the first of them for the name
    # of what it runs (`x.send(name, other).call(1, 2)`), so the count says
    # nothing. Neither does nil, a count that is not plain.
    # @rbs method: Method
    # @rbs count: Integer?
    #: (Method, Integer?) -> bool
    def self.accepts?(method, count)
      return true if count.nil? || count.positive?

      method.parameters.none? { %w[req keyreq].include?(_1.kind) }
    end

    # Where the text runs a method by its name, for a reason.
    # @rbs sent: Name | Call
    #: (Name | Call) -> String
    def self.run_at(sent) = "a call at #{sent.path}:#{sent.line}"

    # Whether a send that hands on count arguments may hand the method a
    # value. One that passes nothing and can run it leaves each parameter to
    # its default, and a rest empty: where notes it as such a run.
    # @rbs method: Method
    # @rbs count: Integer?
    # @rbs empty: Array[String] -- what runs the method with no argument, filled here
    # @rbs where: String
    #: (Method, Integer?, Array[String], String) -> bool
    def self.hands?(method, count, empty, where)
      return false unless accepts?(method, count)
      return true unless count&.zero?

      empty << where
      false
    end

    # Whether a call written with these arguments can run the method, as
    # Ruby 3 binds them: the positional count fits the required, optional,
    # and rest parameters, each keyword written is one the method names or
    # a keyword rest takes, and each required keyword is written. Keywords
    # to a method with no keyword parameter arrive as one more positional
    # hash. A splat, a keyword splat, or forwarded arguments may fit
    # anything. A call that cannot bind raises before the body runs, so it
    # passes the parameters nothing.
    # @rbs method: Method
    # @rbs call: Call
    #: (Method, Call) -> bool
    def self.takes?(method, call)
      !!call.spread || binds?(method, call.arguments.size, call.keywords.keys)
    end

    # The same for so many plain arguments and these keywords.
    # @rbs method: Method
    # @rbs positional: Integer
    # @rbs written: Array[String]
    #: (Method, Integer, Array[String]) -> bool
    def self.binds?(method, positional, written)
      parameters = method.parameters
      kinds = parameters.map(&:kind)
      keyed = kinds.any? { %w[key keyreq keyrest].include?(_1) }
      return false if kinds.include?("nokey") && !written.empty?

      unless keyed
        positional += 1 unless written.empty?
        written = [] #: Array[String]
      end
      required = kinds.count("req")
      return false unless positional >= required && (kinds.include?("rest") || positional <= required + kinds.count("opt"))

      named = parameters.select { %w[key keyreq].include?(_1.kind) }.map { _1.name.to_s }
      return false if !kinds.include?("keyrest") && !(written - named).empty?

      parameters.select { _1.kind == "keyreq" }.all? { written.include?(_1.name.to_s) }
    end

    # How the reason of a method starts that no call may reach.
    UNREACHED = "no call the checker read reaches it" #: String

    # The first reason a call the checker did not resolve may reach the
    # public method, nil when every call of its name is resolved and one
    # reaches it.
    # @rbs method: Method
    # @rbs by_name: Hash[String, Array[Call]]
    # @rbs sends: Array[Call] -- as by_value gives them
    # @rbs names: Names
    # @rbs empty: Array[String] -- as hands? fills it
    #: (Method, Hash[String, Array[Call]], Array[Call], Names, ?Array[String]) -> String?
    def self.public_opening(method, by_name, sends, names, empty = [])
      left = "so sigfactory leaves its parameters untyped"
      relay = names.said(%w[relay]).first
      return "a dispatch at #{relay.path}:#{relay.line} can forward another method name, #{left}" if relay

      bare = called_as(method)
      named = names.spelled(%w[symbol string], [bare]).find { hands?(method, _1.passes, empty, run_at(_1)) }
      if named
        spelled = named.how == "symbol" ? ":#{bare}" : "\"#{bare}\""
        return "#{spelled} at #{named.path}:#{named.line} names it, and something may call it by that name, #{left}"
      end
      hides = names.said(%w[hides]).first
      return "the def of #{hides.name} at #{hides.path}:#{hides.line} may call the names it is given, #{left}" if hides

      callers = method.callers.to_set
      dynamic = names.said(%w[dynamic public]).find { (callers.include?(_1.owner.to_s) || EVERYONE.include?(_1.owner.to_s)) && hands?(method, _1.passes, empty, run_at(_1)) }
      return "a call at #{dynamic.path}:#{dynamic.line} names the method it calls at run time, #{left}" if dynamic

      # An enumerator or a delegator of a computed name runs a public method too.
      loose = names.said(%w[loose]).find { hands?(method, _1.passes, empty, run_at(_1)) }
      return "a call at #{loose.path}:#{loose.line} names the method it calls at run time, #{left}" if loose

      sent = sends.find do |call|
        next false unless by_name_on_any?(call, callers)

        hands?(method, passed(call), empty, run_at(call))
      end
      return "a call of #{sent.name} at #{sent.path}:#{sent.line} names its method at run time, #{left}" if sent

      ran = through_super(method, names) || in_a_string(method, names) || in_part(method, names, empty) || joined(method, names, empty, open: true)
      return "#{ran}, #{left}" if ran

      "#{UNREACHED}, #{left}" if reaching(method, by_name).empty? && loose(method, by_name, names).empty?
    end

    # Why a library may run the method by a name that it joins, so that no
    # text holds the name (Elsewhere.joined). open says that the method is
    # public: the calls of a route's name, of NESTED, and of SECRET reach no
    # other, and KeyedWriters answers for a public writer.
    # @rbs method: Method
    # @rbs names: Names
    # @rbs empty: Array[String] -- as hands? fills it
    # @rbs open: bool
    #: (Method, Names, Array[String], ?open: bool) -> String?
    def self.joined(method, names, empty, open: false)
      bare = called_as(method)
      takes = binds?(method, 1, [])
      word = ->(words) { names.spelled(%w[affix], words).first }
      matcher = names.spelled(%w[matcher], [bare]).find { hands?(method, _1.passes, empty, run_at(_1)) }
      return "a matcher at #{matcher.path}:#{matcher.line} may run #{bare}" if matcher && open

      Elsewhere.joined(bare).each do |how|
        case how
        when :writer then return "a library may join the name #{bare} and hand it a value" if takes && !open
        when :callback then return "Rails may run #{bare} on an object given as a callback" if takes
        when :route then return "Rails may run #{bare} for a link to a record" if open && method.parameters.any? { %w[req opt rest].include?(_1.kind) }
        when :guard then return "Devise may run #{bare} with options" if takes || binds?(method, 0, %w[force])
        when :nested, :secret
          asked = word.([how == :nested ? Elsewhere::NESTED : Elsewhere::SECRET])
          return "#{asked.name} at #{asked.path}:#{asked.line} may run #{bare} with a value" if asked && open && takes
        when :affix
          affix = word.(Elsewhere::AFFIXES)
          return "the prefix or suffix of attribute methods at #{affix.path}:#{affix.line} may make the name #{bare}" if affix
        end
      end
      nil
    end
    private_class_method :joined

    # Why a call by a name that the text gives in part may run the method.
    # Such a name is never `send`, so the method takes just what is passed.
    # @rbs method: Method
    # @rbs names: Names
    # @rbs empty: Array[String] -- as hands? fills it
    #: (Method, Names, ?Array[String]) -> String?
    def self.in_part(method, names, empty = [])
      asked = [called_as(method), method.name]
      name = names.said(%w[partly]).find do |each|
        # A part of a name may end inside a character, and another name may
        # hold bytes that are no text, as a string literal can.
        head, tail = each.name.to_s.b.split("\0", 2)
        next false unless head && tail && asked.any? { Elsewhere.ends?([head, tail], _1.b) }

        count = each.passes
        count.nil? || (binds?(method, count, []) && hands?(method, count, empty, run_at(each)))
      end or return
      "a call at #{name.path}:#{name.line} names the method it calls at run time"
    end

    # The calls of the name that may reach the method, though the checker
    # does not say what they reach: the receiver has no type, or one that
    # names no class. Ruby matches the arguments before the body runs, so a
    # call whose arguments do not fit passes nothing. A call with no receiver
    # in a block is one of them too: the checker reads it on the self of the
    # code around, and the block may run on another object.
    # @rbs method: Method
    # @rbs by_name: Hash[String, Array[Call]]
    # @rbs names: Names
    #: (Method, Hash[String, Array[Call]], Names) -> Array[Call]
    def self.loose(method, by_name, names)
      calls = by_name.fetch(called_as(method), [])
      return [] if calls.empty?

      moved = moved_places(called_as(method), names)
      target = target(method)
      calls.select do |call|
        open = call.kind != "typed" || call.reached.empty? || call.reached.any? { _1[/\A(.+?)[#.][^#.]*\z/, 1].to_s.split("::").last.to_s.start_with?("_") }
        open ||= (call.receiver.nil? || call.receiver == "self") && moved.include?([call.path, call.line]) && !call.reached.include?(target)
        open && takes?(method, call)
      end
    end

    # The lines where a block that may run on another object calls the name on
    # self.
    # @rbs bare: String
    # @rbs names: Names
    #: (String, Names) -> Set[[String, Integer]]
    def self.moved_places(bare, names)
      moving = names.said(%w[defines]).filter_map(&:name).to_set
      names.spelled(%w[block iterated], [bare]).filter_map do |name|
        place = [name.path, name.line] #: [String, Integer]
        place if name.how == "block" || name.around.any? { moving.include?(_1) }
      end.to_set
    end

    # The same for a private method, which only a call on self reaches, and
    # for initialize, which a new on a value of no known class may run.
    # @rbs method: Method
    # @rbs by_name: Hash[String, Array[Call]]
    #: (Method, Hash[String, Array[Call]]) -> Array[Call]
    def self.unresolved(method, by_name)
      callers = method.callers.to_set
      by_name.fetch(called_as(method), []).select do |call|
        next false if call.kind == "typed" || !takes?(method, call)

        method.name == "initialize" ? !builds_another?(call, callers, method.above) : call.receiver.nil? || call.receiver == "self"
      end
    end

    # The public methods, by owner and name, that only calls on self the
    # checker resolved can reach: Guarded then reads every way in, as it
    # does for a private method. A public method may be called on any
    # receiver, so each call of its name counts, whatever its receiver,
    # and a call that reaches it on another receiver keeps it out, since
    # the walk does not see what that caller did to the variable. unread
    # holds, by name, a file the check does not read that names it: a
    # template, a test, or a script may call it there.
    # @rbs methods: Array[Method]
    # @rbs calls: Array[Call]
    # @rbs names: Array[Name]
    # @rbs unread: Hash[String, String]
    #: (Array[Method], Array[Call], Array[Name], Hash[String, String]) -> Set[[String, Symbol]]
    def self.seen(methods, calls, names, unread)
      by_name = calls.group_by(&:name)
      sends = by_value(calls)
      all = Names.new(names)
      methods.each_with_object(Set.new) do |method, found|
        # A class method has no instance variables of the instance to guard.
        next if method.open || method.name.start_with?("self.") || unread.key?(word_of(method))
        empty = [] #: Array[String]
        next if opening(method, by_name, sends, all, any_receiver: true, empty:) || !empty.empty?

        found << [method.owner, method.name.to_sym]
      end
    end

    # Why a file the check does not read may call the method, nil when none
    # may. A class below hands initialize what its own new takes, and one
    # above may build it (`self.class.new`, `new` in a class method).
    # @rbs method: Method
    # @rbs elsewhere: Elsewhere?
    # @rbs spelled: bool
    # @rbs empty: Array[String] -- as hands? fills it
    #: (Method, Elsewhere?, ?spelled: bool, ?empty: Array[String]) -> String?
    def self.outside(method, elsewhere, spelled: false, empty: [])
      why = elsewhere&.reason(method.name, method.callers + method.above, built: method.name == "initialize", spelled:) do |passed|
        passed.is_a?(Elsewhere::Built) ? binds?(method, passed.count, passed.keywords) : hands?(method, passed, empty, "a file the check does not read")
      end or return nil
      "#{why}, so sigfactory leaves its parameters untyped"
    end

    # Why a file the checker gave no answer for may call the method, nil
    # when none names it. unchecked holds each word of such a file with
    # the file: the calls in it are not among the calls the checker
    # answered with, so they cannot be weighed.
    # @rbs method: Method
    # @rbs unchecked: Hash[String, String]
    #: (Method, Hash[String, String]) -> String?
    def self.unread(method, unchecked)
      path = unchecked.fetch(word_of(method), nil) or return nil
      "#{path} names it, and the checker gave no answer for that file, so sigfactory leaves its parameters untyped"
    end

    # Each word of the texts that may name a method or an instance
    # variable, with the first path that holds it.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.words(texts)
      found = {} #: Hash[String, String]
      texts.each { |path, text| text.scrub.scan(/@?#{Literal::WORD}[?!]?/o) { |word| found[word.to_s] ||= path } }
      found
    end

    # The methods a call of the method reaches as the checker names them.
    # @rbs method: Method
    #: (Method) -> String
    def self.target(method)
      return "#{method.owner}.new" if method.name == "initialize"

      class_method = method.name.delete_prefix("self.")
      class_method == method.name ? "#{method.owner}##{method.name}" : "#{method.owner}.#{class_method}"
    end

    # The name a caller writes to reach the method.
    # @rbs method: Method
    #: (Method) -> String
    def self.called_as(method) = method.name == "initialize" ? "new" : method.name.delete_prefix("self.")

    # The word that a call of the method puts in a text: `shop.price = 1`
    # calls `price=`, and no word of it holds the sign.
    # @rbs method: Method
    #: (Method) -> String
    def self.word_of(method) = called_as(method).chomp("=")

    # @rbs method: Method
    # @rbs by_name: Hash[String, Array[Call]]
    #: (Method, Hash[String, Array[Call]]) -> Array[Call]
    def self.reaching(method, by_name)
      target = target(method)
      targets = [target, *method.forwarders]
      by_name.fetch(called_as(method), []).select { |call| call.kind == "typed" && call.reached.any? { targets.include?(_1) } }
    end

    # The first reason a call may reach the method without the checker
    # saying so, or nil when every call that can reach it is one the
    # checker resolved.
    # @rbs method: Method
    # @rbs by_name: Hash[String, Array[Call]]
    # @rbs sends: Array[Call] -- as by_value gives them
    # @rbs names: Names
    # @rbs any_receiver: bool
    # @rbs weighed: Array[Call]? -- the unresolved calls that may reach it, where the caller of this method weighs what they pass
    # @rbs empty: Array[String] -- as hands? fills it
    #: (Method, Hash[String, Array[Call]], Array[Call], Names, ?any_receiver: bool, ?weighed: Array[Call]?, ?empty: Array[String]) -> String?
    def self.opening(method, by_name, sends, names, any_receiver: false, weighed: nil, empty: [])
      left = "so sigfactory leaves its parameters untyped"
      relay = names.said(%w[relay]).first
      return "a dispatch at #{relay.path}:#{relay.line} can forward another method name, #{left}" if relay

      if RubyCalls.may_run?(method.name, method.parameters.map(&:kind))
        return "Ruby itself may call a method named #{method.name}, private or not, #{left}"
      end

      callers = method.callers.to_set
      # `C.method(:new)`, `alias make new`, and `public_send(:new, 1)` reach
      # an initialize with no call of new for the checker to report.
      asked = called_as(method)
      named = names.spelled(%w[symbol string builds], [method.name, asked]).find do |name|
        next false unless name.name == method.name ? %w[symbol string].include?(name.how) : %w[symbol builds].include?(name.how)

        hands?(method, name.passes, empty, run_at(name))
      end
      if named
        spelled = named.how == "symbol" ? ":#{named.name}" : "\"#{named.name}\""
        return "#{spelled} at #{named.path}:#{named.line} names it, and something may call it by that name, #{left}"
      end

      reason = published(method, names) || in_a_block(method, callers, names, empty) || through_super(method, names) || in_a_string(method, names) || in_part(method, names, empty) || joined(method, names, empty)
      return "#{reason}, #{left}" if reason

      # A send by a computed name that passes no argument hands on no value, as
      # public_opening reads it.
      selves = callers | method.above | EVERYONE
      dynamic = names.said(%w[loose dynamic public]).find do |name|
        next false unless name.how == "loose" || ((name.how == "dynamic" || (any_receiver && name.how == "public")) && selves.include?(name.owner.to_s))

        hands?(method, name.passes, empty, run_at(name))
      end
      # `def self.build(way) = public_send(way, 1)` runs it where way is "new".
      dynamic ||= names.said(%w[builder]).find { |name| (name.owner.nil? || selves.include?(name.owner)) && accepts?(method, name.passes) } if method.name == "initialize"
      return "a call at #{dynamic.path}:#{dynamic.line} names the method it calls at run time, #{left}" if dynamic

      # `Order.public_send(way, 1)` runs initialize where way is "new".
      builds = method.name == "initialize"
      sent = sends.find { by_name_on_any?(_1, callers, builds:) && (any_receiver || builds || !PUBLIC_BY_NAME.include?(_1.name)) && hands?(method, passed(_1), empty, run_at(_1)) }
      return "a call of #{sent.name} at #{sent.path}:#{sent.line} on a receiver that may be any object names its method at run time, #{left}" if sent

      initialize = method.name == "initialize"
      target = target(method)
      by_name.fetch(called_as(method), []).each do |call|
        on_self = call.receiver.nil? || call.receiver == "self"
        if call.kind == "typed"
          next unless any_receiver && !on_self && call.reached.include?(target)

          return "the call at #{call.path}:#{call.line} reaches it on another receiver, #{left}"
        end
        # A private method is reached through self alone; another receiver's
        # call of the name is not this method.
        next unless initialize || any_receiver || on_self
        next if initialize && builds_another?(call, callers, method.above)
        next if weighed && (weighed.include?(call) || !takes?(method, call))

        return "the checker could not resolve the call at #{call.path}:#{call.line} (#{call.kind}), which may reach it, #{left}"
      end
      if initialize
        # `def reset = initialize(0)` runs it again on the same object, and
        # the calls that count for it are those of new.
        again = names.said(%w[again]).first
        return "the call at #{again.path}:#{again.line} runs an initialize again, #{left}" if again

        # `alias render public_send` makes `render :new, 1` a send.
        taker = names.said(%w[taker]).find { names.spelled(%w[given], [_1.name]).any? }
        return "#{taker.name} at #{taker.path}:#{taker.line} may be another method under that name and call new, #{left}" if taker

        built = sends.find { builds?(_1, callers) }
        return "#{built.name} at #{built.path}:#{built.line} may build an instance without a call of new sigfactory sees, #{left}" if built
      end
      return "no call the checker read reaches it, #{left}" if (weighed.nil? || weighed.empty?) && reaching(method, by_name).empty?

      nil
    end

    # The calls that copy an object, or a class with its methods.
    COPIES = %w[clone dup].freeze #: Array[String]

    # The owners whose methods every class and module answers.
    EVERYONES = %w[::Object ::Kernel ::BasicObject].freeze #: Array[String]

    # Why a call on any receiver may reach a private method: some class, a
    # subclass of the owner for one, makes the name public again. The
    # receiver of an unresolved call is unknown, so the name counts wherever
    # the class that makes it public runs the method, and in any class where
    # some text copies one (`Shelf = Crate.clone`).
    # @rbs method: Method
    # @rbs names: Names
    #: (Method, Names) -> String?
    def self.published(method, names)
      return if method.name == "initialize"

      anywhere = EVERYONES.include?(method.owner) || names.said(%w[copied]).any?
      name = names.spelled(["published", "published here"], [nil, method.name]).find do |each|
        anywhere || each.how == "published" || method.callers.include?(each.owner.to_s)
      end
      return unless name

      "a visibility call at #{name.path}:#{name.line} may make it public"
    end

    # Why a call the checker resolved to another method may reach this one:
    # it has no receiver and sits in a block of a class that is no caller,
    # and the block may run on an instance of one. A call written with no
    # argument runs no method that needs one.
    # @rbs method: Method
    # @rbs callers: Set[String]
    # @rbs names: Names
    # @rbs empty: Array[String] -- as hands? fills it
    #: (Method, Set[String], Names, Array[String]) -> String?
    def self.in_a_block(method, callers, names, empty)
      bare = called_as(method)
      inside = names.spelled(%w[block iterated], [bare]).select { !callers.include?(_1.owner.to_s) && accepts?(method, _1.passes) }
      return if inside.empty?

      moving = names.said(%w[defines]).filter_map(&:name).to_set
      name = inside.find { (_1.how == "block" || _1.around.any? { |iterator| moving.include?(iterator) }) && hands?(method, _1.passes, empty, run_at(_1)) } or return
      "the block around the call of #{bare} at #{name.path}:#{name.line} may run on another object"
    end

    # Why a super may hand the method arguments no call of it shows: a def
    # of the name in a prepended module, a class made at run time, or a
    # singleton stands in front of it. What the classes' own defs do is
    # read from the hierarchy, before the calls. A `new` in front of a class's
    # own hands initialize its arguments, and a class method is written there
    # by its bare name. Of a "new" name, the text shows whose own it is.
    #
    # A super in what `define_method` makes in a class body goes to a class or
    # a module above that class, so it reaches only a method that the class's
    # own objects answer. One in a block of RSpec's `let(:order)` reaches a
    # method of the name `order`.
    # @rbs method: Method
    # @rbs names: Names
    #: (Method, Names) -> String?
    def self.through_super(method, names)
      moved = names.said(%w[defines]).any?
      lets = names.said(%w[lets]).any?
      name = names.spelled(%w[super], [nil, called_as(method), method.name]).find do |each|
        on = each.around.first
        on.nil? || moved || !names.classes.include?(on) || method.callers.include?(on)
      end
      name ||= names.said(%w[super]).find { _1.around == [LET] } if lets
      # A `new` of a class's own builds that class or one below it.
      name ||= names.said(%w[new]).find { (method.callers + method.above).include?(_1.owner.to_s) } if method.name == "initialize"
      return unless name

      "the super at #{name.path}:#{name.line} may hand it other values"
    end

    # Why code in a string may call the method: the checker reads no string.
    # @rbs method: Method
    # @rbs names: Names
    #: (Method, Names) -> String?
    def self.in_a_string(method, names)
      # A class that the string makes may call an initialize through super.
      asked = [called_as(method), method.name]
      name = names.spelled(%w[run made], [nil, *asked]).first or return
      return "Rails makes a name of what the macro at #{name.path}:#{name.line} takes, and may call it by that" if name.how == "made"

      "the string run as code at #{name.path}:#{name.line} may call it"
    end

    # The calls that may run a method of another name than their own: the ones
    # by_name_on_any? and builds? ask about. Every method asks them, so they
    # are taken from the calls once.
    # @rbs calls: Array[Call]
    #: (Array[Call]) -> Array[Call]
    def self.by_value(calls) = calls.select { BY_NAME.include?(_1.name) || BUILDERS.include?(_1.name) }

    # The calls that builds? may answer for.
    BUILDERS = %w[new to_set allocate].freeze #: Array[String]

    # Whether an unresolved call of new is written on a constant whose type
    # the checker still knows as one class that is none of the callers. Such
    # a call builds that class, so it cannot reach a caller's initialize
    # even when the checker refused its arguments. A new on self, whose class
    # the text gives (SelfArguments.building), builds that class or one below
    # it, so above, the classes and modules over the callers, must not hold it
    # either. A receiver of any other shape may hold a caller class at run
    # time, and stays open.
    # @rbs call: Call
    # @rbs callers: Set[String]
    # @rbs above: Array[String]
    #: (Call, Set[String], Array[String]) -> bool
    def self.builds_another?(call, callers, above)
      built = call.receiver_type.to_s[/\Asingleton\((::[A-Z]\w*(?:::[A-Z]\w*)*)\)\z/, 1]
      return false if built.nil? || callers.include?(built)

      call.receiver == "const" || ([nil, "self"].include?(call.receiver) && !above.include?(built))
    end

    # Whether the call hands a method name that is no literal to the send
    # family on a receiver that may be an instance of one of the callers.
    # A call on self or with no receiver is read from the text instead.
    # @rbs call: Call
    # @rbs callers: Set[String]
    # @rbs builds: bool -- whether it is about initialize, which a call of new by its name runs too
    #: (Call, Set[String], ?builds: bool) -> bool
    def self.by_name_on_any?(call, callers, builds: false)
      return false unless BY_NAME.include?(call.name) && call.receiver && call.receiver != "self"
      # Each takes a name, so `request.method` with nothing handed to it is
      # another method of the name.
      return false if call.arguments.empty? && call.spread.nil?

      first = call.arguments.first
      return false if first && %w[sym str].include?(first[0])

      arms = call.kind == "typed" ? Results.arms(call.receiver_type.to_s) : ["untyped"]
      # Box.instance_method(n) reads a method of a Box, even though
      # the receiver of this call is the class object, and Box.send(n) may
      # build one.
      unbound = builds || %w[instance_method public_instance_method].include?(call.name)
      arms.any? do |arm|
        next true if ANY.include?(arm)
        # No public_send reaches the initialize of an object that is there.
        next true if callers.include?(arm) && !(builds && PUBLIC_BY_NAME.include?(call.name))
        next false unless unbound

        %w[::Module ::Class].include?(arm) || callers.any? { arm == "singleton(#{_1})" }
      end
    end

    # Whether the call may make an instance of one of the callers other
    # than through their new: `Class.new(C)` makes a class that inherits
    # C's initialize, and `C.allocate` an instance with no initialize run
    # at all, and `values.to_set(C)` calls C.new in Ruby's own code. An
    # untyped class may be any of them.
    # @rbs call: Call
    # @rbs callers: Set[String]
    #: (Call, Set[String]) -> bool
    def self.builds?(call, callers)
      type = if call.name == "new" && call.reached.include?("::Class.new")
               call.arguments.first&.last or return false
             elsif call.name == "to_set"
               call.arguments.first&.last or return false
             elsif call.name == "allocate"
               call.kind == "typed" ? call.receiver_type.to_s : "untyped"
             else
               return false
             end
      Results.arms(type).any? { _1 == "untyped" || callers.include?(_1[/\Asingleton\((.*)\)\z/, 1].to_s) }
    end

    # The types of the defaults, by the owner, the method, and the parameter:
    # the ones that are written as literals, and the ones that found gives by
    # the path and the offset of the expression (DefaultValues). A call that
    # leaves the parameter out passes that value. A method that is defined
    # twice may take either.
    # @rbs methods: Hash[String, Array[Needs::Method]]
    # @rbs found: Hash[[String, Integer], String]
    #: (Hash[String, Array[Needs::Method]], ?Hash[[String, Integer], String]) -> Hash[[String, String, String], String]
    def self.defaults(methods, found = {})
      types = {} #: Hash[[String, String, String], String]
      methods.each do |key, defs|
        # Needs names a class method Crate.pack, and a decision self.pack.
        owner = key[/\A(.+)[#.]/, 1] or next
        name = key.delete_prefix(owner).then { _1.start_with?(".") ? "self#{_1}" : _1.delete_prefix("#") }

        nodes = defs.flat_map do |each|
          optional(each.node).map { |name, value| [name, literal(value) || found[[each.path, value.location.start_offset]]] }
        end #: Array[[Symbol, String?]]
        nodes.group_by(&:first).each do |parameter, rows|
          written = rows.map(&:last)
          types[[owner, name, parameter.to_s]] = Results.union(written.compact) if written.size == defs.size && written.all?
        end
      end
      types
    end

    # The parameters of a def that have a default, each with its expression.
    # @rbs method: Prism::DefNode
    #: (Prism::DefNode) -> Array[[Symbol, Prism::Node]]
    def self.optional(method)
      list = [*(method.parameters&.optionals || []), *(method.parameters&.keywords || [])]
      list.filter_map do |node|
        case node
        when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode then [node.name, node.value]
        end
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.literal(node)
      case node
      when Prism::NilNode then "nil"
      when Prism::TrueNode, Prism::FalseNode then "bool"
      when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
      when Prism::SymbolNode then "::Symbol"
      when Prism::IntegerNode then "::Integer"
      when Prism::FloatNode then "::Float"
      end
    end

    # For each typed parameter, the union of what the calls pass, or nil
    # and the first reason it cannot be. A loose call may reach the method or
    # not: it has to pass what the others pass.
    # @rbs method: Method
    # @rbs calls: Array[Call]
    # @rbs loose: Array[Call]
    # @rbs defaults: Hash[[String, String, String], String]
    # @rbs public: bool
    #: (Method, Array[Call], ?loose: Array[Call], ?defaults: Hash[[String, String, String], String], ?public: bool) -> Array[[String, [String?, String?]]]
    def self.types(method, calls, loose: [], defaults: {}, public: false)
      left = "so sigfactory leaves it untyped"
      typed = method.parameters.select { TYPED_KINDS.include?(_1.kind) && _1.name }
      # The checker holds a default to the type, whether a call leaves the
      # parameter out or not.
      passed = typed.to_h { [_1.name.to_s, [defaults.fetch([method.owner, method.name, _1.name.to_s], nil)].compact] } #: Hash[String, Array[String]]
      refused = typed.filter_map do |parameter|
        why = method.unfollowed[parameter.kind] and [parameter.name.to_s, "#{why}, #{left}"]
      end.to_h #: Hash[String, String]
      if (runner = method.unasked)
        typed.each do |parameter|
          name = parameter.name.to_s
          refused[name] ||= "#{runner} may run it with no argument, which leaves it to its default, #{left}" if passed.fetch(name).empty? && %w[opt key].include?(parameter.kind)
        end
      end
      sure = calls.to_set(&:object_id)
      known = {} #: Hash[String, Array[String]]
      (calls.sort_by { [_1.path, _1.line] } + loose.sort_by { [_1.path, _1.line] }).each do |call|
        place = "#{call.path}:#{call.line}"
        surely = sure.include?(call.object_id)
        call = fresh(folded(method.parameters, call))
        matched = call.spread ? in_place(method.parameters, call) : match(method.parameters, call)
        if call.spread && matched
          typed.each { |each| refused[each.name.to_s] ||= "the call at #{place} passes #{call.spread}, which sigfactory does not match to parameters, #{left}" unless matched.key?(each.name.to_s) }
        elsif matched.nil?
          typed.each { refused[_1.name.to_s] ||= "the arguments of the call at #{place} do not match its parameters, #{left}" }
          next
        end
        # An instance variable a guard
        # holds, as a before_action that stops the request without it does,
        # still reads with nil in the rounds, since the guard's note comes
        # after them; so a public method's parameter that takes such a value
        # stays untyped rather than take a nil it may never get. A type is
        # matched to the argument by its text, which can only refuse more.
        held = call.arguments.filter_map { _2 if public && _1 == "ivar" && Results.arms(_2).include?("nil") }
        more = beyond(method.parameters, call)
        given = [] #: Array[[String, String?]]
        typed.each do |parameter|
          name = parameter.name.to_s
          if RESTS.include?(parameter.kind)
            more.fetch(parameter.kind).each { given << [name, _1] }
          elsif matched.key?(name)
            given << [name, matched[name] || defaults.fetch([method.owner, method.name, name], nil)]
          end
        end
        lists = typed.select { RESTS.include?(_1.kind) }.map { _1.name.to_s }
        given.each do |name, type|
          if type.nil?
            refused[name] ||= "the call at #{place} leaves it to its default, #{left}"
          elsif lists.include?(name) && type.match?(CHANGEABLE)
            refused[name] ||= "the value passed at #{place} is a list or a hash, which the body may change, #{left}"
          elsif held.include?(type)
            refused[name] ||= "the value passed at #{place} is an instance variable that may be nil there, and a guard may hold it, which sigfactory notes only after the rounds, #{left}"
          elsif (refusal = Results.unwritten(type))
            refused[name] ||= "the value passed at #{place} is #{refusal}, #{left}"
          elsif CapturedSelf.said?(type) && (method.name == "initialize" || ![nil, "self"].include?(call.receiver))
            refused[name] ||= "the value passed at #{place} is `#{type}`, which speaks of the caller's own object, #{left}"
          elsif surely
            passed.fetch(name) << type
          else
            # The receiver of this call may be another class's object, so a
            # type that no other call passes may be none of this method's.
            # The checker would then refuse the body for a value it never gets.
            known[name] ||= passed.fetch(name).flat_map { Results.arms(_1) }
            strange = Results.arms(type) - known.fetch(name)
            if strange.empty? || known.fetch(name).all? { _1 == "nil" }
              known[name] |= Results.arms(type)
              passed.fetch(name) << type
            else
              refused[name] ||= "the call at #{place} passes #{strange.first} and may reach it, on a receiver the checker does not know, #{left}"
            end
          end
        end
      end
      typed.map do |parameter|
        name = parameter.name.to_s
        next [name, [nil, refused[name]]] if refused.key?(name)
        next [name, [nil, "no call that sigfactory reads passes a value to it, #{left}"]] if RESTS.include?(parameter.kind) && passed.fetch(name).empty?

        type = Results.union(absorbed(passed.fetch(name)))
        # Each value has its own place in the list, and the body may read each
        # by its place. A type of all of them together would refuse that body.
        next [name, [nil, "its calls pass values of several classes (#{type}), and each may have its own place, #{left}"]] if RESTS.include?(parameter.kind) && Results.arms(type.to_s).size > 1

        [name, Results.typed(type, "its type", ", #{left}")]
      end
    end

    # The call as a method with no keyword parameter gets it: Ruby hands it the
    # keywords as one hash behind the other arguments. What that hash holds
    # is left open (fresh), as for a literal.
    # @rbs parameters: Array[Facts::Parameter]
    # @rbs call: Call
    #: (Array[Facts::Parameter], Call) -> Call
    def self.folded(parameters, call)
      return call if call.spread || call.keywords.empty? || parameters.any? { %w[key keyreq keyrest nokey].include?(_1.kind) }

      call.with(arguments: [*call.arguments, ["hash", "untyped"]], keywords: {})
    end

    # What a list or a hash written at the call is, whatever is in it.
    LITERALS = { "array" => "::Array[untyped]", "hash" => "::Hash[untyped, untyped]" }.freeze #: Hash[String, String]

    # The call with the class of each list and hash that it writes out and
    # the checker gives no type, as it gives one that holds an untyped value.
    # @rbs call: Call
    #: (Call) -> Call
    def self.fresh(call)
      return call if call.arguments.none? { |node, type| type == "untyped" && LITERALS.key?(node) }

      call.with(arguments: call.arguments.map { |node, type| [node, type == "untyped" ? LITERALS.fetch(node, type) : type] })
    end

    # The types without each list or hash type beside one that says nothing
    # of its elements, since the checker reads an element of both by both.
    # @rbs types: Array[String]
    #: (Array[String]) -> Array[String]
    def self.absorbed(types)
      arms = types.flat_map { Results.arms(_1) }
      LITERALS.each_value do |open|
        head = open[/\A[^\[]+\[/].to_s
        arms.reject! { _1.start_with?(head) && _1 != open } if arms.include?(open)
      end
      arms
    end

    # The types that a call with a splat surely passes, by the parameter:
    # those in front of every splat, and the keywords behind the last one.
    # Where only keywords are splatted into a method that takes keywords,
    # each plain argument has its place.
    # @rbs parameters: Array[Facts::Parameter]
    # @rbs call: Call
    #: (Array[Facts::Parameter], Call) -> Hash[String, String?]
    def self.in_place(parameters, call)
      placed = call.placed or return {}

      keyed = parameters.any? { %w[key keyreq keyrest].include?(_1.kind) }
      found = if placed.moving || !keyed
                parameters.take_while { _1.kind == "req" }.first(placed.count).zip(call.arguments).to_h { |parameter, given| [parameter.name.to_s, given&.last] }
              else
                match(parameters.reject { %w[key keyreq].include?(_1.kind) }, call.with(keywords: {})) || {}
              end #: Hash[String, String?]
      named = parameters.select { %w[key keyreq].include?(_1.kind) }.map { _1.name.to_s }
      (placed.keywords & named).each { found[_1] = call.keywords[_1] }
      found
    end

    # The type each typed parameter gets from the call, nil for one the
    # call leaves to its default; nil for the whole when the arguments do
    # not fit the parameters, as Ruby would raise.
    # @rbs parameters: Array[Facts::Parameter]
    # @rbs call: Call
    #: (Array[Facts::Parameter], Call) -> Hash[String, String?]?
    def self.match(parameters, call)
      positional = parameters.select { %w[req opt rest].include?(_1.kind) }
      leading = positional.take_while { _1.kind == "req" }
      trailing = positional.drop(leading.size).reverse.take_while { _1.kind == "req" }.reverse
      optional = positional.select { _1.kind == "opt" }
      rest = positional.any? { _1.kind == "rest" }
      given = call.arguments.map(&:last)
      required = leading.size + trailing.size
      return nil if given.size < required || (!rest && given.size > required + optional.size)

      found = {} #: Hash[String, String?]
      leading.each_with_index { |parameter, index| found[parameter.name.to_s] = given.fetch(index) }
      trailing.each_with_index { |parameter, index| found[parameter.name.to_s] = given.fetch(given.size - trailing.size + index) }
      filled = [given.size - required, optional.size].min
      optional.each_with_index { |parameter, index| found[parameter.name.to_s] = index < filled ? given.fetch(leading.size + index) : nil }

      keywords = parameters.select { %w[keyreq key].include?(_1.kind) }
      return nil if keywords.any? { _1.kind == "keyreq" && !call.keywords.key?(_1.name.to_s) }
      return nil unless parameters.any? { _1.kind == "keyrest" } || (call.keywords.keys - keywords.map { _1.name.to_s }).empty?

      keywords.each { found[_1.name.to_s] = call.keywords[_1.name.to_s] }
      found
    end

    # The types of the values that a call which fits the parameters passes
    # beyond the ones with a name, by the kind of the rest that takes them.
    # @rbs parameters: Array[Facts::Parameter]
    # @rbs call: Call
    #: (Array[Facts::Parameter], Call) -> Hash[String, Array[String]]
    def self.beyond(parameters, call)
      ahead = parameters.take_while { _1.kind != "rest" }.count { %w[req opt].include?(_1.kind) }
      behind = parameters.drop_while { _1.kind != "rest" }.count { _1.kind == "req" }
      named = parameters.select { %w[keyreq key].include?(_1.kind) }.map { _1.name.to_s }
      given = call.arguments.map(&:last)
      { "rest" => given[ahead...(given.size - behind)] || [], "keyrest" => call.keywords.except(*named).values.compact }
    end

    # The names, where a send of a computed name in a module whose methods may
    # run on an object that no text shows to hold it (`shelf.include(Priced)`
    # in a def) counts for every object.
    # @rbs names: Array[Name]
    # @rbs unseen: ^(String) -> bool -- whether a module, by its name, is such a one
    #: (Array[Name], ^(String) -> bool) -> Array[Name]
    def self.held_by_anyone(names, unseen)
      names.map do |name|
        next name unless name.name.nil? && (owner = name.owner) && %w[dynamic public builder].include?(name.how)

        unseen.(owner.delete_prefix("::")) ? name.with(owner: "::Object") : name
      end
    end

    # The names with the ones that the texts settle in their place: what each
    # caller writes for a send, and what the code of a string calls once the
    # callers' names stand in it. A send on another receiver is no name of
    # its text, and a file that the check does not read may write what it
    # sends, so each send gives its names.
    # @rbs names: Array[Name]
    # @rbs settled: SettledSends::Found
    #: (Array[Name], SettledSends::Found) -> Array[Name]
    def self.settled(names, settled)
      computed, plain = names.partition { _1.name.nil? }
      run, sends = computed.partition { _1.how == "run" }
      left = sends.reject { %w[dynamic public loose builder].include?(_1.how) && settled.names.key?([_1.path, _1.line]) }
      ran = run.flat_map { |name| (settled.code[[name.path, name.line]]&.flat_map { code_names(_1) } || [nil]).map { name.with(name: _1) } }
      named = settled.names.flat_map { |(path, line), sent| sent.map { Name.new(path: path, line: line, owner: nil, name: _1, how: "symbol", passes: nil, around: []) } }
      partly = settled.ends.flat_map { |(path, line), parts| parts.map { |head, tail, count| Name.new(path: path, line: line, owner: nil, name: "#{head}\0#{tail}", how: "partly", passes: count, around: []) } }
      plain + left + ran + named + partly
    end

    # The names in a text that something may call: each symbol and each
    # plain string written as an argument of a call or as a value, and each
    # call of the send family on self whose name is no literal, with the
    # class or module it is written in. A symbol that is a hash's key or a
    # keyword, or that a visibility call names, calls nothing.
    #
    # With data, a literal that its call takes as plain data is a "data" name
    # instead, and around says what it is without that call ("symbol" or
    # "string") and then what would take the claim on the call away.
    # @rbs path: String
    # @rbs text: String
    # @rbs data: bool
    #: (String, String, ?data: bool) -> Array[Name]
    def self.names_in(path, text, data: false)
      found = [] #: Array[Name]
      tree = Trees.of(text).value
      walk(tree, [], path, found, false, nil, Frame.new(kind: "loose", name: nil, sure: false, data: data ? DataNames.in(tree) : NO_DATA, on: nil, unnamed: false, steady: false, rest: nil, objects: nil))
      found.concat(DataNames.taking(tree).map { Name.new(path: path, line: _1.location.start_line, owner: nil, name: nil, how: "loose", passes: nil, around: []) }) if data
      # The macro that takes the name may stand in any class, since a hash or
      # a call can hand it on.
      found + Elsewhere.handlers(tree).map { Name.new(path: path, line: _1.location.start_line, owner: nil, name: nil, how: "loose", passes: nil, around: []) } +
        ComputedNames.runs(tree).map { |node, passes| Name.new(path: path, line: node.location.start_line, owner: nil, name: nil, how: "loose", passes: passes, around: []) } +
        affixes(path, text)
    end

    # The names that a library joins from what a text holds, which count in a
    # file that the check does not read too: the words of Elsewhere::JOINERS,
    # and the predicate of each matcher of RSpec, as `heavy?` of `be_heavy(1)`
    # and `has_lid?` of `have_lid(1)`. The word is enough, since an alias or a
    # string may name the matcher as well; it passes nothing only where the
    # text goes on with no argument.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[Name]
    def self.affixes(path, text)
      return [] unless text.match?(/attribute_method_|#{Elsewhere::NESTED}|#{Elsewhere::SECRET}|\b(?:be|have)_/o)

      text.scrub.each_line.with_index(1).flat_map do |line, at|
        words = Elsewhere::JOINERS.select { line.include?(_1) }.map { [_1, "affix", nil] } #: Array[[String, String, Integer?]]
        line.scan(/[:"']?\b(?:be|have)_\w+/) do |word|
          ended = Regexp.last_match&.post_match.to_s.match?(/\A\s*(?:[).,;}]|\z)/)
          name = word.to_s.delete("^a-zA-Z0-9_")
          passes = 0 if ended && name == word
          Specs.predicates(name)&.each { words << [_1, "matcher", passes] }
        end
        words.map { |name, how, passes| Name.new(path: path, line: at, owner: nil, name:, how:, passes:, around: []) }
      end
    end

    # A literal chain ending at an ordinary selector already contributes
    # its name through walk. A computed first selector uses the existing
    # dynamic call checks. A leading splat or forwarding argument can
    # supply both the first selector and another one, even on public_send.
    #: (Prism::CallNode) -> bool
    def self.relay?(node)
      args = node.arguments
      return false unless args

      args.arguments.each_with_index do |arg, index|
        return true if arg.is_a?(Prism::SplatNode) || arg.is_a?(Prism::ForwardingArgumentsNode)
        return index.positive? unless arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)

        name = arg.unescaped
        next if IMMEDIATE.include?(name)

        return BY_NAME.include?(name)
      end
      false
    end

    # The keys and the calls of a controller, a route, or a test that take
    # the name of an action or of a test, and the calls that compare.
    ACTION_KEYS = %w[only except action].freeze #: Array[String]
    ACTION_TAKERS = %w[render test describe context it].freeze #: Array[String]
    COMPARING = %w[== != ===].freeze #: Array[String]

    COMPUTED = ComputedNames.new(Set.new, Set.new) #: ComputedNames

    # The calls that make a method of a name they are given out of another.
    GIVERS = %i[alias_method define_method define_singleton_method delegate def_delegator def_delegators def_instance_delegator def_instance_delegators
                instance_delegate def_single_delegator def_single_delegators single_delegate].freeze #: Array[Symbol]

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs path: String
    # @rbs found: Array[Name]
    # @rbs quiet: bool
    # @rbs blocked: Array[String]? -- the iterators whose blocks stand around, ANY_CALL among them for any other call
    # @rbs frame: Frame
    #: (Prism::Node, Array[String], String, Array[Name], bool, Array[String]?, Frame) -> void
    def self.walk(node, nesting, path, found, quiet, blocked, frame)
      owner = nesting.empty? ? nil : "::#{nesting.join("::")}"
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = nesting + [node.constant_path.slice.delete_prefix("::")]
        above = node.is_a?(Prism::ClassNode) ? node.superclass : nil
        plain = above.nil? || above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode) || record?(above)
        kind = node.is_a?(Prism::ModuleNode) ? (concern?(node) ? "concern" : "module") : (plain ? "class" : "loose")
        # `class ::Order` in a module, or `class Shop::Order` in one, may be
        # another class than the nesting says.
        sure = nesting.empty? || (frame.sure && node.constant_path.is_a?(Prism::ConstantReadNode))
        on = "::#{inner.join("::")}" if kind == "class" && sure
        node.compact_child_nodes.each { walk(_1, inner, path, found, false, nil, frame.with(kind: kind, name: nil, sure:, on:, unnamed: false, steady: sure && kind != "loose", rest: nil, objects: nil)) }
        return
      when Prism::SingletonClassNode
        own = node.expression.is_a?(Prism::SelfNode) && frame.kind == "class" && frame.name.nil? && frame.sure && !blocked
        node.compact_child_nodes.each { walk(_1, nesting, path, found, false, blocked, frame.with(kind: own ? "own" : "loose", name: nil, on: nil, unnamed: false, steady: false, rest: nil, objects: nil)) }
        return
      when Prism::ConstantWriteNode
        # `Line = Data.define(:sku) do` runs its block on the class it
        # makes, as the body of a class statement does (Outline).
        value = node.value
        if !blocked && frame.name.nil? && value.is_a?(Prism::CallNode) && record?(value) && (body = value.block).is_a?(Prism::BlockNode) &&
           (value.arguments&.arguments || []).all?(Prism::SymbolNode)
          value.arguments&.then { walk(_1, nesting, path, found, false, nil, frame) }
          walk(body, nesting + [node.name.to_s], path, found, false, nil, frame.with(kind: "class", name: nil, on: nil, unnamed: false, steady: false, rest: nil, objects: nil))
          return
        end
      when Prism::AssocNode
        # `render inline: "<%= label(1) %>"` runs a template that no file
        # holds. The key counts in any hash, which a call may take later.
        if %w[SymbolNode StringNode].include?(node.key.class.name.to_s.split("::").last) && node.key.slice.delete("\"':") == "inline"
          code_words(node.value).each { found << Name.new(path: path, line: node.location.start_line, owner: owner, name: _1, how: "run", passes: nil, around: []) }
        end
        # `price: 1` keys a hash or a keyword; the value may still name one.
        given = node.key.is_a?(Prism::SymbolNode) && ACTION_KEYS.include?(node.key.unescaped) ? unlike_new(node.value) : [node.value]
        given.each { walk(_1, nesting, path, found, false, blocked, frame) if _1 }
        walk(node.key, nesting, path, found, false, blocked, frame) unless node.key.is_a?(Prism::SymbolNode)
        return
      when Prism::SymbolNode
        found << literal_name(path, node, owner, "symbol", frame) unless quiet
      when Prism::StringNode
        found << literal_name(path, node, owner, "string", frame) unless quiet
        command_words(node).each { found << Name.new(path: path, line: node.location.start_line, owner: owner, name: _1, how: "string", passes: nil, around: []) }
      when Prism::XStringNode
        command_words(node).each { found << Name.new(path: path, line: node.location.start_line, owner: owner, name: _1, how: "string", passes: nil, around: []) }
      when Prism::CallNode
        # public_send(:send, name, value) can reach a private method
        # with one argument. The checker reports a literal first selector
        # and the syntax alone does not bound a different receiver.
        if IMMEDIATE.include?(node.name.to_s) && relay?(node)
          found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: "relay", passes: nil, around: [])
        end
        dynamic = BY_NAME.include?(node.name.to_s) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) &&
                  !%w[SymbolNode StringNode].include?(node.arguments&.arguments&.first&.class&.name&.split("::")&.last)
        # The block is the body of a new method, and the name is that one's:
        # no method is run by it.
        dynamic &&= !(node.name == :define_method && node.block.is_a?(Prism::BlockNode))
        how = PUBLIC_BY_NAME.include?(node.name.to_s) ? "public" : "dynamic"
        if dynamic && (given = node.arguments)
          # The selector itself may be a splat or forwarding expression
          # containing both the name and values, as in send(*xs).
          plain = IMMEDIATE.include?(node.name.to_s) && !given.arguments.empty? && given.arguments.none? do |argument|
            argument.is_a?(Prism::SplatNode) || argument.is_a?(Prism::KeywordHashNode) || argument.is_a?(Prism::ForwardingArgumentsNode)
          end
          found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: how, passes: plain ? given.arguments.size - 1 : nil, around: [])
          # Where self may be a class, the name may be `new`. A module may
          # extend one, whatever class that is, and a block may run on one.
          unless frame.objects || (frame.kind == "class" && frame.name && !blocked&.include?(ANY_CALL)) || Elsewhere.ends(given.arguments.first)
            anywhere = blocked&.include?(ANY_CALL) || %w[module concern].include?(frame.kind)
            found << Name.new(path: path, line: node.location.start_line, owner: anywhere ? nil : owner, name: nil, how: "builder", passes: plain ? given.arguments.size - 1 : nil, around: [])
          end
          if (made = frame.objects)
            # The classes that include a module answer its ClassMethods.
            found << Name.new(path: path, line: node.location.start_line, owner: made.delete_suffix("::ClassMethods"), name: nil, how: how, passes: plain ? given.arguments.size - 1 : nil, around: []) if made.end_with?("::ClassMethods")
          elsif blocked&.include?(ANY_CALL) && how == "dynamic"
            found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: "loose", passes: plain ? given.arguments.size - 1 : nil, around: [])
          end
        end
        own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        # A second name runs the method that a later argument names, with
        # what the text does not say.
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: "dynamic", passes: nil, around: []) if own && names_later?(node)
        note = ->(name, how) { found << Name.new(path: path, line: node.location.start_line, owner: owner, name: name, how: how, passes: nil, around: []) }
        # What the enumerator's own `each` is given goes to the def around it, or
        # to the one that define_method makes of the block around it.
        inside = frame.name unless blocked&.include?(ANY_CALL)
        note.(inside, inside ? "symbol" : "loose") if ComputedNames::ENUMERATORS.include?(node.name) && ComputedNames.own_name?(node.arguments&.arguments&.first)
        found << in_blocks(path, node.location.start_line, owner, node.name.to_s, blocked, (0 if node.arguments.nil?)) if blocked && own
        if node.receiver.nil? && ACTION_TAKERS.include?(node.name.to_s) && (node.arguments&.arguments || []).any? { unlike_new(_1) != [_1] }
          note.(node.name.to_s, "taker")
        end
        spelled_names(node).each { note.(_1, "given") }
        # The checker reports no call here, so the `new` of an action
        # (unlike_new) may be the name that this one calls.
        note.("new", "symbol") if COMPUTED.makes_unnamed?(node)
        # `memoize def total(rate) = 1` hands the call the def's name.
        Outline.taken_defs(node).each { note.(_1.name.to_s, "symbol") }
        # A super in an initialize is no such call: the class above gets
        # its values from it, and `through_super` reads it.
        note.("initialize", "again") if node.name == :initialize
        # Straight in the body of a class or a module, the call publishes for
        # the objects of that one and of the ones below it.
        here = own && !blocked && frame.sure && frame.name.nil? && %w[class module].include?(frame.kind)
        publishes(node).each { note.(_1, here ? "published here" : "published") }
        # A copy of a class is another class with the same methods.
        copied = COPIES.include?(node.name.to_s) && (own ? frame.name.nil? || frame.kind != "class" : node.receiver.is_a?(Prism::ConstantReadNode) || node.receiver.is_a?(Prism::ConstantPathNode))
        note.(nil, "copied") if copied && !node.receiver&.slice&.match?(/(?:\A|::)[A-Z][A-Z\d_]{4,}\z/)
        note.("new", "builds") if (node.receiver.nil? ? !ACTION_TAKERS.include?(node.name.to_s) : HANDS_ON.include?(node.name.to_s)) && node.arguments&.arguments&.any? { _1.is_a?(Prism::StringNode) && _1.unescaped == "new" && !frame.data.key?(_1) }
        run_words(node).each { note.(_1, "run") }
        page_words(node).each { note.(_1, "run") }
        rails_words(node).each { note.(_1, "made") }
        kept = ITERATORS.include?(node.name.to_s) || (own && (TESTS.include?(node.name.to_s) ? frame.name.nil? : YIELDERS.include?(node.name.to_s)))
        taken = (blocked || []) | [kept ? node.name.to_s : ANY_CALL]
        hushed = VISIBILITY.include?(node.name.to_s) && node.receiver.nil?
        (given_names(node) & KEEPERS).each { note.(_1, "defines") }
        # Active Support runs the block of a concern's `class_methods do` on
        # the module ClassMethods, whose methods the classes answer.
        if node.name == :class_methods && frame.kind == "concern" && frame.name.nil? && !blocked && node.receiver.nil? && node.arguments.nil? && (body = node.block).is_a?(Prism::BlockNode)
          walk(body, nesting + ["ClassMethods"], path, found, false, nil, frame.with(kind: "module", name: nil, on: nil, unnamed: false, steady: false, rest: nil, objects: nil))
          return
        end
        action = COMPARING.include?(node.name.to_s) || (node.receiver.nil? && ACTION_TAKERS.include?(node.name.to_s))
        parts = action ? [*unlike_new(node.receiver), *(node.arguments&.arguments || []).flat_map { |part| unlike_new(part) }, node.block].compact : node.compact_child_nodes
        parts.each do |part|
          block = part.is_a?(Prism::BlockNode)
          walk(part, nesting, path, found, hushed && part.equal?(node.arguments), block ? taken : blocked, block ? running(node, block_frame(node, frame), frame, owner) : frame)
        end
        return
      when Prism::AliasMethodNode
        copy = node.new_name
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: copy.is_a?(Prism::SymbolNode) ? copy.unescaped : nil, how: "given", passes: nil, around: [])
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: "run", passes: nil, around: []) if evaluates?(node.old_name)
      when Prism::ArgumentsNode
        node.arguments.each { walk(_1, nesting, path, found, quiet, blocked, frame) }
        return
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode,
           Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        # `self.name ||= 5` calls two methods, and no CallNode says so.
        if blocked && node.receiver.is_a?(Prism::SelfNode)
          written(node).each { found << in_blocks(path, node.location.start_line, owner, _1, blocked) }
        end
      end
      # A def in the checked code may run the block it takes on any object.
      if node.is_a?(Prism::DefNode) && KEEPERS.include?(node.name.to_s) && !keeps_self?(node)
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: node.name.to_s, how: "defines", passes: nil, around: [])
      end
      # A `let` of the app's own may give the block another name.
      if (node.is_a?(Prism::DefNode) && LETS.include?(node.name.to_s)) || (given_names(node) & LETS).any?
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: "lets", passes: nil, around: [])
      end
      # So may a method that gets an iterator's name by an alias.
      (given_names(node) & KEEPERS).each { found << Name.new(path: path, line: node.location.start_line, owner: owner, name: _1, how: "defines", passes: nil, around: []) }
      if (node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)) && frame.kind != "class"
        how = frame.kind == "own" && frame.name == "new" && !blocked ? "new" : "super"
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: frame.name, how: how, passes: nil, around: [frame.on].compact)
      end
      # A `private` of the app's own may leave a method public.
      if node.is_a?(Prism::DefNode) && VISIBILITY.include?(node.name.to_s)
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: nil, how: "published", passes: nil, around: [])
        # It gets the names that it is given, and may call them.
        found << Name.new(path: path, line: node.location.start_line, owner: owner, name: node.name.to_s, how: "hides", passes: nil, around: [])
      end
      if node.is_a?(Prism::DefNode)
        kind = node.receiver.is_a?(Prism::SelfNode) && frame.kind == "class" && frame.sure && !blocked ? "own" : "loose"
        inside = frame.name || frame.unnamed
        kind = frame.kind unless node.receiver || inside
        kind = "loose" if inside
        steady = !blocked && (kind == "own" || (kind == "module" && frame.sure && nesting.size > 1 && nesting.last == "ClassMethods"))
        frame = frame.with(kind:, name: node.name.to_s, on: (frame.on unless node.receiver || inside), unnamed: false, steady:, rest: rest_of(node), objects: nil)
      end
      # super hands its block to a method the text does not name.
      if node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
        blocked = [ANY_CALL]
        frame = frame.with(steady: false, objects: nil)
      end
      node.compact_child_nodes.each { walk(_1, nesting, path, found, false, blocked, frame) }
    end

    # @rbs path: String
    # @rbs node: Prism::SymbolNode | Prism::StringNode
    # @rbs owner: String?
    # @rbs how: String
    # @rbs frame: Frame
    #: (String, Prism::SymbolNode | Prism::StringNode, String?, String, Frame) -> Name
    def self.literal_name(path, node, owner, how, frame)
      asked = frame.data.fetch(node, nil)
      bare = asked&.first == DataNames::BARE
      Name.new(path: path, line: node.location.start_line, owner: owner, name: node.unescaped, how: asked ? "data" : how, passes: bare ? 0 : nil, around: asked ? [how, *asked] - [DataNames::BARE] : [])
    end

    # What stands among the iterators around a call for a call that may run its
    # block on another object, as a lambda's caller may too.
    ANY_CALL = "" #: String

    # @rbs path: String
    # @rbs line: Integer
    # @rbs owner: String?
    # @rbs name: String
    # @rbs blocked: Array[String]
    # @rbs passes: Integer? -- 0 for a call written with no argument
    #: (String, Integer, String?, String, Array[String], ?Integer?) -> Name
    def self.in_blocks(path, line, owner, name, blocked, passes = nil)
      Name.new(path:, line:, owner:, name:, how: blocked.include?(ANY_CALL) ? "block" : "iterated", passes: passes, around: blocked - [ANY_CALL])
    end

    # The name a statement gives a method that it does not write as a def.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.given_names(node)
      name = case node
             when Prism::AliasMethodNode then node.new_name
             when Prism::CallNode then node.arguments&.arguments&.first if %i[alias_method define_method define_singleton_method].include?(node.name)
             end
      name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? [name.unescaped] : []
    end

    # Whether a def runs the block it is given, if at all, on the self that
    # the block was written with: `yield` does, and so does `block.call`. A
    # def that takes no block by a name can hand it on only by a super, whose
    # method is an iterator of the same name.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.keeps_self?(node)
      parameters = node.parameters or return true
      return false if parameters.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      block = parameters.block or return true
      name = block.name
      pending = [node.body].compact #: Array[Prism::Node]
      while (part = pending.pop)
        case part
        when Prism::CallNode
          handed = part.block
          if handed.is_a?(Prism::BlockArgumentNode)
            value = handed.expression
            taken = value.nil? || (value.is_a?(Prism::LocalVariableReadNode) && value.name == name)
            return false if taken && !ITERATORS.include?(part.name.to_s)

            pending << value if value && !taken
          elsif handed then pending << handed
          end
          receiver = part.receiver
          read = receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == name
          return false if read && !%i[call yield () === [] nil?].include?(part.name)

          pending << receiver if receiver && !read
          pending << part.arguments if part.arguments
        when Prism::LocalVariableReadNode
          return false if part.name == name
        when Prism::IfNode, Prism::UnlessNode
          asked = part.predicate
          pending.concat(part.compact_child_nodes.reject { _1.equal?(asked) && asked.is_a?(Prism::LocalVariableReadNode) })
        when Prism::SuperNode, Prism::ForwardingSuperNode
          pending.concat(part.compact_child_nodes.reject { _1.is_a?(Prism::BlockArgumentNode) })
        else pending.concat(part.compact_child_nodes)
        end
      end
      true
    end

    # A command line that holds Ruby: `rails runner '...'`, `ruby -e '...'`.
    # The text of a page may speak of rails and ruby too.
    COMMAND = /\b(?:runner|rails\s+r)\b[^\n]*['"\\]|\bruby\b[^\n]*\s-\w*e\b/ #: Regexp

    # The words of a command line that may run Ruby of the app.
    # @rbs node: Prism::StringNode | Prism::XStringNode
    #: (Prism::StringNode | Prism::XStringNode) -> Array[String]
    def self.command_words(node)
      text = node.unescaped.scrub
      return [] unless node.is_a?(Prism::XStringNode) || text.match?(COMMAND)

      text.scan(Elsewhere::WORD).map(&:to_s)
    end

    # The literals of a text read without them.
    NO_DATA = Hash.new.freeze #: Hash[Prism::Node, Array[String]]

    # Whether the call runs, now or later, a method whose name it takes from
    # a value, in another place than a send does.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.names_later?(node)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      plain = ->(part) { part.is_a?(Prism::SymbolNode) || part.is_a?(Prism::StringNode) } #: ^(Prism::Node?) -> bool
      node.name == :alias_method && given.any? && !plain.(given[1])
    end

    # The node, or the parts of it, that may give the name of `new` to
    # something that calls it, for a node in a place that takes the name of
    # an action or compares a value. `only: %i[new create]` stands in almost
    # every controller, and there it names the action. Where the app's own
    # method takes the value and calls a method by it, that call's name is
    # computed, and each such call counts by itself.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.unlike_new(node)
      case node
      when nil then []
      when Prism::ArrayNode then node.elements.flat_map { unlike_new(_1) }
      when Prism::SymbolNode, Prism::StringNode then node.unescaped == "new" ? [] : [node]
      else [node]
      end
    end

    # The names that the call may give a method it makes: each one it
    # spells, whichever of them is the new name.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def self.spelled_names(node)
      return [] unless GIVERS.include?(node.name)

      names = [] #: Array[String]
      left = (node.arguments&.arguments || []).dup #: Array[Prism::Node]
      while (part = left.pop)
        names << part.unescaped if part.is_a?(Prism::SymbolNode) || part.is_a?(Prism::StringNode)
        left.concat(part.compact_child_nodes)
      end
      names
    end

    # The names of the methods that a write through a reader calls.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.written(node)
      case node
      when Prism::CallTargetNode then [node.name.to_s]
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then [node.read_name.to_s, node.write_name.to_s]
      else %w[[] []=]
      end
    end

    # The frame of a call's block. A super in the block of define_method is
    # that method's, and any other block in a def leaves super the def's.
    # Outside a def, a block may be the body of a class made at run time.
    # @rbs call: Prism::CallNode
    # @rbs frame: Frame
    #: (Prism::CallNode, Frame) -> Frame
    def self.block_frame(call, frame)
      if BODIES.include?(call.name)
        name = call.arguments&.arguments&.first
        literal = name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? name.unescaped : nil
        own = call.name == :define_method && !frame.name && !frame.unnamed && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode))
        return frame.with(kind: "loose", name: literal, on: (frame.on if own), unnamed: literal.nil?)
      end
      return frame if frame.name || frame.unnamed

      if LETS.include?(call.name.to_s) && call.receiver.nil?
        given = call.arguments&.arguments || []
        name = given.first
        literal = name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? name.unescaped : ("subject" if given.empty?)
        return frame.with(kind: "loose", name: literal, on: LET, unnamed: literal.nil?)
      end

      keeps = ITERATORS.include?(call.name.to_s) || (ON_SELF.include?(call.name) && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)))
      frame.with(kind: record?(call) ? "class" : "loose", name: nil, on: (frame.on if keeps))
    end

    # The frame of a call's block with what self is there: the same as around
    # it where a list runs the block, and an object of the class around where
    # define_method makes a method of it.
    # @rbs call: Prism::CallNode
    # @rbs inner: Frame -- as block_frame gives it
    # @rbs frame: Frame -- the one of the call
    # @rbs owner: String?
    #: (Prism::CallNode, Frame, Frame, String?) -> Frame
    def self.running(call, inner, frame, owner)
      return inner.with(steady: false, objects: owner) if frame.steady && call.name == :define_method && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode))

      listed = ITERATORS.include?(call.name.to_s) && list?(call.receiver, frame.rest)
      inner.with(steady: frame.steady && listed, objects: (frame.objects if listed))
    end

    # Whether a value is an array for sure: one written out, or the rest of
    # the arguments, as it is or with some calls that give another array.
    # @rbs node: Prism::Node?
    # @rbs rest: Symbol?
    #: (Prism::Node?, Symbol?) -> bool
    def self.list?(node, rest)
      case node
      when Prism::ArrayNode then true
      when Prism::LocalVariableReadNode then node.name == rest
      when Prism::CallNode then %i[flatten compact uniq freeze].include?(node.name) && node.block.nil? && list?(node.receiver, rest)
      else false
      end
    end

    # The name of the parameter that takes the rest of the arguments, where
    # nothing in the def writes it again.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Symbol?
    def self.rest_of(node)
      rest = node.parameters&.rest
      rest.name if rest.is_a?(Prism::RestParameterNode) && rest.name && GivenNames.bindings(node, rest.name) == 1
    end

    # Whether the module's body extends Active Support's Concern.
    # @rbs node: Prism::ModuleNode
    #: (Prism::ModuleNode) -> bool
    def self.concern?(node)
      body = node.body
      body.is_a?(Prism::StatementsNode) && body.body.any? do |line|
        line.is_a?(Prism::CallNode) && line.name == :extend && line.receiver.nil? && (line.arguments&.arguments || []).any? { _1.slice.delete_prefix("::") == "ActiveSupport::Concern" }
      end
    end

    # Whether the node makes a class of Ruby's own Data or Struct. A super
    # in its body or below it goes to that class, never to one of the app's.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.record?(node)
      node.is_a?(Prism::CallNode) && [["Data", :define], ["Struct", :new]].include?([node.receiver&.slice.to_s.delete_prefix("::"), node.name])
    end

    # The names that the string a call runs as code may call, or nil alone
    # where the text does not settle them. The checker reads no string, so
    # where the code takes the name of a method from a value, on self or on
    # any other object, no call that the checker answered with shows it.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String?]
    def self.run_words(node)
      given = node.arguments&.arguments || []
      if IMMEDIATE.include?(node.name.to_s) && evaluates?(given.first)
        given = given.drop(1)
      elsif !ClosedWorld::STRING_EVALS.include?(node.name)
        # A call by another name, a Method object, or a fold takes the string.
        handed = [*given, node.block&.then { _1.is_a?(Prism::BlockArgumentNode) ? _1.expression : nil }].any? { evaluates?(_1) }
        return handed && !ASKING.include?(node.name.to_s) && !COMPARING.include?(node.name.to_s) && !VISIBILITY.include?(node.name.to_s) ? [nil] : []
      end
      code = given.first or return []
      code_words(code)
    end

    # Whether the node names one of the calls that run a string as code.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.evaluates?(node)
      (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && ClosedWorld::STRING_EVALS.include?(Literal.symbol(node.unescaped))
    end

    # The names that Rails makes of what a class macro takes and calls with
    # a value of its own: `before_ship STAMP` calls STAMP.before_ship(record)
    # (ActiveModel::Callbacks), `set_callback :ship, :before, STAMP` does too, and `attribute_method_suffix "_was"` has a
    # record run attribute_was("code").
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String?]
    def self.rails_words(node)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      if node.name == :set_callback
        name, kind, *filters = given
        return [] if filters.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::KeywordHashNode) }

        return [name.is_a?(Prism::SymbolNode) && kind.is_a?(Prism::SymbolNode) ? "#{kind.unescaped}_#{name.unescaped}" : nil]
      end
      # A symbol names a method itself, and is read as a name already.
      return given.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::KeywordHashNode) } ? [] : [node.name.to_s] if node.name.match?(/\A(?:before|after|around)_/)
      return [] unless ATTRIBUTE_MACROS.include?(node.name)

      parts = given.flat_map { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) ? _1.elements.reject { |pair| pair.is_a?(Prism::AssocNode) && pair.key.slice == "parameters:" }.map { |pair| pair.is_a?(Prism::AssocNode) ? pair.value : pair } : [_1] }
      return [nil] unless parts.all?(Prism::StringNode)

      words = parts.filter_map { _1.unescaped if _1.is_a?(Prism::StringNode) }
      [*words.map { "attribute#{_1}" }, *words.map { "#{_1}attribute" }, *words.product(words).map { |before, after| "#{before}attribute#{after}" }].uniq
    end

    ATTRIBUTE_MACROS = %i[attribute_method_prefix attribute_method_suffix attribute_method_affix].freeze #: Array[Symbol]

    # The words of a value that is run as code, with nil where the text does
    # not give the whole string. true, false, and nil are no code.
    # @rbs code: Prism::Node
    #: (Prism::Node) -> Array[String?]
    def self.code_words(code)
      case code
      # The fixed words of an interpolated string stand beside the nil that
      # says that the text does not give the whole.
      when Prism::InterpolatedStringNode then [nil, *spelled_words(code.parts).reject { _1.include?("\0") }]
      when Prism::StringNode
        text = code.unescaped
        code_names(text.include?("<%") && !Trees.of(text).success? ? Elsewhere.ruby_of(text) : text)
      when Prism::TrueNode, Prism::FalseNode, Prism::NilNode then []
      else [nil]
      end
    end

    # The names that code in a string may call: each of its words, the names
    # of its calls, since the word of `self.price = 1` is not the name of the
    # method, and what its literals give once they are read.
    # @rbs code: String
    #: (String) -> Array[String?]
    def self.code_names(code)
      parsed = Prism.parse(code)
      names = names_in("", code)
      # An iterator that the string defines may run a block of the checked
      # code on another object.
      settled = parsed.success? && names.none? { _1.name.nil? || _1.how == "defines" } && ComputedNames.new(Set.new, Set.new).places(parsed.value).first.nil?
      return [nil] unless settled

      calls = [] #: Array[String]
      left = [parsed.value] #: Array[Prism::Node]
      while (node = left.pop)
        left.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode
          return [nil] if BY_NAME.include?(node.name.to_s) && !named_plainly?(node)

          calls << node.name.to_s
        when Prism::DefNode then calls << node.name.to_s
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode,
             Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
          calls.concat(written(node))
        end
      end
      code.scan(/#{Literal::WORD}[?!]?/o).map(&:to_s) | calls | names.filter_map(&:name)
    end

    # Whether each name of a method that the call is given is a literal. One
    # that is given none, as `request.method`, takes no name.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.named_plainly?(node)
      given = node.arguments&.arguments || []
      given = given.take(1) unless node.name == :alias_method
      given.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
    end

    # The calls that give a file's text, each file of the app being read on
    # its own.
    FILE_READS = %i[read binread].freeze #: Array[Symbol]

    # The words of the string that `ERB.new` takes, or nil alone where the
    # text does not give it and it is no file's.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String?]
    def self.page_words(node)
      return [] unless node.name == :new && node.receiver&.slice&.delete_prefix("::") == "ERB"

      code = node.arguments&.arguments&.first or return []
      code.is_a?(Prism::CallNode) && FILE_READS.include?(code.name) ? [] : code_words(code)
    end

    # The names a `public` or `protected` call with arguments may publish:
    # each literal, and nil for an argument the text does not settle. A def
    # and a call around one (`public attr_reader :price`) give the names
    # they define, which are no private method's.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String?]
    def self.publishes(node)
      # `send(:public, *names)` publishes as `public(*names)` does.
      called, given = Redefined.sent(node)
      return [] unless PUBLISHING.include?(called.to_s)

      given = given.flat_map { |part| part.is_a?(Prism::ArrayNode) ? part.elements : [part] }
      given.filter_map do |part|
        case part
        when Prism::SymbolNode, Prism::StringNode then [part.unescaped]
        when Prism::DefNode then nil
        when Prism::CallNode
          defines = !part.receiver && (part.arguments&.arguments || []).any? { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          defines ? nil : [nil]
        else [nil]
        end
      end.flatten(1)
    end
  end
end
