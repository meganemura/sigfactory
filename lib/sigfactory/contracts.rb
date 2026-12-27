# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require_relative "library_places"
require_relative "rails/record_mails"
require_relative "tree_digest"

module Sigfactory
  # The contracts sigfactory ships: types of a library's own methods that
  # were checked where sigfactory is built, each with the methods of the
  # library it stands on and the bodies those methods had when it was
  # checked. In an app, a contract stands while every one of those methods
  # is the one Ruby runs and has one of those bodies; otherwise the
  # methods it types stay untyped, and the first premise that does not hold says
  # why.
  #
  # A contract is not keyed on a gem version: two releases with the same
  # bodies are the same to it, and a release with another body is not
  # covered until someone checked that body.
  #
  # Pure: contracts and the booted app's answers in, what stands out. It
  # knows nothing of Rails, files of a gem, or how a body was checked.
  module Contracts
    # The layout of the shipped file. A change an older sigfactory cannot
    # read raises it.
    FORMAT = 20 #: Integer

    DIRECTORY = File.expand_path("contracts", File.dirname(__FILE__)) #: String

    # The premise that every type of a value a library holds shares, as
    # Rails.application and a controller's request. A write that the checked
    # code spells takes the type away (Member#reads, #reaches, #writers).
    # The ways to hide one have no end, so this names what stays unread. It
    # covers no class, constant, or variable of the app's own. The builder
    # of the shipped files puts the sentence on each contract that rests on
    # it, so one search lists them all and withdrawing the one sentence
    # shows what they are worth.
    LIBRARY_VALUES = "library values: no code replaces a value that a library holds in a way that hides the name of what it writes, " \
      "such as a method name, a variable name, or a string of code that is put together at run time or handed on to the file that writes it, or a class reached without its constant" #: String

    # The text is not a list of contracts this sigfactory can read.
    class Invalid < StandardError; end

    # A method of a library that a contract stands on: key names its def
    # in the file, as Bodies does, and bodies are the digests of the bodies
    # that were checked. A premise where_loaded holds also where the app
    # cannot load its owner, or has no such gem: it is one of several
    # modules, as the schema statements of each database adapter, or the
    # hashes of several gems, of which the app runs the ones it loads, and
    # Reflect settles those before a type stands on them.
    # A premise where_written holds also where the gem's file has no def
    # of the method, or the gem no such file: the contract reads it on one
    # path only, as one version of the gem reaches the method and another
    # does without it.
    Premise = Data.define(
      :gem, #: String
      :path, #: String
      :key, #: String
      :bodies, #: Array[String]
      :where_loaded, #: bool
      :where_written #: bool
    )

    class Premise
      # @rbs gem: String
      # @rbs path: String
      # @rbs key: String
      # @rbs bodies: Array[String]
      # @rbs where_loaded: bool
      # @rbs where_written: bool
      #: (gem: String, path: String, key: String, bodies: Array[String], ?where_loaded: bool, ?where_written: bool) -> void
      def initialize(gem:, path:, key:, bodies:, where_loaded: false, where_written: false) = super
    end

    # An instance method the contract types. gem and path name the file
    # the owner's definition was written in when the contract was checked;
    # a method that is no def, as an attribute's reader is none, has no
    # body to compare, and its file is what an app can be held to. type is
    # the RBS method type, with every class and module named from the root
    # (`::Name`), so it reads the same wherever it is written. shape is
    # the method's parameters as an untyped skeleton writes them, from
    # what Ruby reported when the contract was checked: the type is for a
    # method of that shape and no other. defined_by is nil for a def; for
    # a method that a call in a class body defines, as `delegate` does, it
    # is the digest of the statement on the line Ruby names as the
    # method's source location, and statement is that statement's text,
    # kept for a reader: nothing is decided by the text. reads is the
    # instance variable of a method that is Ruby's own attribute reader,
    # such as one `attr_internal` makes: the type is the type of what was
    # written to it, so it holds while the variable is the one the reader
    # reads and the writers are the ones the contract checked. writers
    # are the public methods of the library that write that variable with
    # a value their caller passes, such as `set_request!`: a call of one
    # in the app can put any value there. reaches is the
    # variable that a method reads through such a reader, as a `delegate`
    # to it does, with the reader's writers, or the variable a def keeps
    # its value in, as `@errors ||= Errors.new(self)` does: a write of the
    # app's takes it away the same way.
    #
    # generator is the key of a def, as Bodies writes it, whose body
    # defines the method when it runs, as Devise's `define_helpers` does
    # with `class_eval` for each mapping: Ruby names a line inside that
    # body as the method's source location. Such a member is a template
    # until the app's values fill it. expands names the values the booted
    # app gives (Reflect::EXPANSIONS), and owner, name, type, and reaches
    # hold its keys, such as `%{scope}` and `%{model}`, until `expand`
    # puts one value's in; a member of the shipped file never has one
    # without the other.
    # A plain def can have a template type too, as `Rails.application`
    # returns the app's own class: its name holds no `%{...}`, and no
    # generator makes it.
    #
    # owner is the module or class Ruby names as the method's owner, or
    # `Owner::<<self` for a method of the object of a module or class,
    # which is an instance method of its singleton class, as Bodies keys a
# def in `class << self`.
#
# answered_by names the module or class that defines the method where
# the owner is a class the library makes for each value, as Active
# Record makes `Model::ActiveRecord_Relation` for each model and gives
# it find_each through ActiveRecord::Batches. Such an owner is a
# template filled by its expansion, made by no generator, or a class of
# Ruby's own that HEIRS lists: the owner
# answers the name with the def of answered_by, and gem, path, and the
# premises are that def's.
#
# by names the methods of the library the type stands on, as
# `Owner#name`, the way the contract's `by:` names them. When one of
# them is a method another shipped member types, and that member is
# left untyped in an app, this one is left untyped too (`withdrawn`):
# a type that reads through another method holds only while that
# method holds its own.
#
# calls names the methods of by that a body the type stands on calls on
# self by name, as `Owner#name`, as redirect_to calls the private
# _extract_redirect_to_status. The booted app is asked about each
# (`Contracts.typed`), and anything that answers one ahead of its owner
# leaves the member untyped: the signatures declare the method on the
# owner, so they do not show what the override gives, and a private
# override is not in them at all.
#
# registry names an entry of Registry where the arguments of the
# method are built from each model, as update takes the model's
# writers: Signatures writes that entry's overloads for the model where
# the contract stands, and type holds the result the bodies give, which
# the entry must give too. Such a member is answered by an ancestor of a
# class made for each model.
#
# closed says that the bodies the type stands on are the ones a call
# reaches only where nothing the boot did not run may answer the name, or
# a name of calls, ahead of them: a module the app mixes in later, in a
# def or a block that runs when called, may define any name, and the
# booted app, which shows what answers ahead at boot, cannot see it. So
# the type is withheld where ClosedWorld.may_answer_ahead? says the
# checked code may do that, and the premise is checked on every run in
# place of being assumed.
#
# core names the methods, as `Owner#name`, that the bodies of by call on a
# value of Ruby's own class, as TimeWithZone#hour calls Time#hour. Ruby
# defines them, or Active Support does in front of Ruby, so no gem's file
# holds the premise. The booted app says who answers each, and it must be
# Ruby or a def of by; the app's texts are read for each as closed has
# them read for calls, whether the member is closed or not.
# core_as names the defs of by that answer one of them under another
# name, as Active Support's plus_with_duration answers Time#+.
#
# variables names the instance variables, as "@time", that the bodies
# read the value from and that no reader of the library's makes: a write
# of the app's on such an object takes the type away, as for reaches.
#
# alias_of is the name of the method that this one is an alias of, as
# `alias_method :iso8601, :xmlschema` makes it: Ruby then runs that
# method's body, a def of by, or one of Ruby's own as Comparable's `<`.
#
# makes names the classes whose `new` gives the value the type names, as
# respond_to yields what Collector.new gives. An object or a module of the
# app's may answer `new` in place of Ruby's own, on the class itself, in
# front of it, or on Class, or the app may put another class under the name.
# The booted app is asked who answers it, and the app's texts on each run.
#
# compiled names the methods, on self, that the method's compiled code may
# call. It is for a method a library makes from text it evaluates in a
# batch, as Action View makes `div` and each other element of its tag
# builder: Ruby names a line of the file that is in no def, so neither a
# def nor a generator can be shown to hold it. The booted app reads the
# compiled code itself, and the type stands where the method returns what
# one of these calls gives, on every way out, and calls nothing else
# (Definitions.compiled?). Such a member is a template, made by no
# generator: expands gives the names.
# kept_names are the methods whose value the bodies give and that no
# file of the library shows to be theirs alone, as
# `_run_destroy_callbacks`, which Active Support makes for each class
# with a callback, or `is_a?`, which the job class asks of an argument.
# A text of the app that defines one, on any class, takes the type away.
#
# partial says that type answers only the calls that name one value of
# its expansion, as FactoryBot's `create(:user)` names one factory. Such
# members of one method join: Signatures writes their overloads, in the
# order of their text, and last the untyped overload of the method's
# shape, which every other call takes. Any order of the overloads gives
# each call a true type, since each takes the calls of its own value.
Member = Data.define(
      :owner, #: String
      :name, #: String
      :gem, #: String
      :path, #: String
      :shape, #: String
      :type, #: String
      :defined_by, #: String?
      :statement, #: String?
      :reads, #: String?
      :reaches, #: String?
      :writers, #: Array[String]
  :generator, #: String?
  :expands, #: String?
  :answered_by, #: String?
  :by, #: Array[String]
  :registry, #: String?
  :partial, #: bool
  :calls, #: Array[String]
  :closed, #: bool
  :makes, #: Array[String]
  :core, #: Array[String]
  :core_as, #: Hash[String, String]
  :variables, #: Array[String]
  :alias_of, #: String?
  :compiled, #: Array[String]
  :kept_names #: Array[String]
)

class Member
  # @rbs owner: String
  # @rbs name: String
  # @rbs gem: String
  # @rbs path: String
  # @rbs shape: String
  # @rbs type: String
  # @rbs defined_by: String?
  # @rbs statement: String?
  # @rbs reads: String?
  # @rbs reaches: String?
  # @rbs writers: Array[String]
  # @rbs generator: String?
  # @rbs expands: String?
  # @rbs answered_by: String?
  # @rbs by: Array[String]
  # @rbs registry: String?
  # @rbs partial: bool
  # @rbs calls: Array[String]
  # @rbs closed: bool
  # @rbs makes: Array[String]
  # @rbs core: Array[String]
  # @rbs core_as: Hash[String, String]
  # @rbs variables: Array[String]
  # @rbs alias_of: String?
  # @rbs compiled: Array[String]
  # @rbs kept_names: Array[String]
  #: (owner: String, name: String, gem: String, path: String, shape: String, type: String, defined_by: String?, statement: String?, reads: String?, reaches: String?, writers: Array[String], generator: String?, expands: String?, ?answered_by: String?, ?by: Array[String], ?registry: String?, ?partial: bool, ?calls: Array[String], ?closed: bool, ?makes: Array[String], ?core: Array[String], ?core_as: Hash[String, String], ?variables: Array[String], ?alias_of: String?, ?compiled: Array[String], ?kept_names: Array[String]) -> void
  def initialize(owner:, name:, gem:, path:, shape:, type:, defined_by:, statement:, reads:, reaches:, writers:, generator:, expands:, answered_by: nil, by: [], registry: nil, partial: false, calls: [], closed: false, makes: [], core: [], core_as: {}, variables: [], alias_of: nil, compiled: [], kept_names: []) = super

  # The member as the shipped file writes it: the fields that few have
  # only where they say something.
  #: () -> Hash[Symbol, untyped]
  def to_row = to_h.reject { |key, value| %i[makes core core_as variables alias_of compiled kept_names].include?(key) && (value.nil? || value.respond_to?(:empty?) && value.empty?) }

  # How a `by:` list names the method.
  #: () -> String
  def method_name = "#{owner}##{name}"
end

# A before callback of a library that stops the request unless a
    # reader of the library holds a value, as Devise's
    # `authenticate_user!` does for `current_user`. In a def that every
    # way in reaches only after the callback (Guards), the reader has
    # type, a method type with no nil. The three methods are the
    # library's own, made by generator for each value of expands where
    # the guard is a template, as a member is; callback_shape is the
    # callback's parameters as a skeleton writes them, and the reader and
    # the test take none. clears are the methods that can change the
    # reader's value, and kept the variable it keeps its value in. calls
    # are the library's methods that the callback's body calls on self, as
    # Devise's calls devise_controller? and warden: a class of the app
    # that answers one of them changes what the callback does.
    Guard = Data.define(
      :owner, #: String
      :gem, #: String
      :path, #: String
      :callback, #: String
      :callback_shape, #: String
      :reader, #: String
      :test, #: String
      :type, #: String
      :clears, #: Array[String]
      :calls, #: Array[String]
      :kept, #: String?
      :generator, #: String?
      :expands #: String?
    )

    # A name that a library's method_missing answers on the instances of a
    # class, as Active Record's TestFixtures answers `users` once
    # `fixtures :all` has named that set: no def holds it, so the gem
    # declares it in the skeleton of owner, with type, where the app's
    # checked code runs enabled_by in the body of owner and requires
    # required, and the premises stand. by names the library's methods the
    # answer stands on, answered_by the method_missing among them. name
    # and type hold the keys of the values of expands, as a member's do.
    # untyped, where the contract declares the name with no type, says
    # why, as `sigfactory untyped` prints it. overridden_by names the
    # methods that, called anywhere in the app's checked code, can change
    # what the library answers, as set_fixture_class changes a set's
    # class: such a call leaves the name untyped. With no enabled_by,
    # every instance of owner answers, as FactoryBot's definition proxy
    # answers each name it does not define.
    # where_typed names a typed method, as `Owner#name`, without whose type
    # the answer has none either: what replaces a method that both reach
    # takes that method's type away.
    # For a forwarded name, reads names the live attribute reader it needs.
    # forwards_to needs a public method with the given parameters, even when inherited.
    # on_include installs a delegate on the including group, never on the module itself.
    Answered = Data.define(
      :owner, #: String
      :name, #: String
      :type, #: String
      :answered_by, #: String
      :enabled_by, #: String?
      :reads, #: String?
      :forwards_to, #: String?
      :on_include, #: String?
      :required, #: String?
      :expands, #: String?
      :by, #: Array[String]
      :untyped, #: String?
      :overridden_by, #: Array[String]
      :where_typed #: String?
    )

    class Answered
      # @rbs owner: String
      # @rbs name: String
      # @rbs type: String
      # @rbs answered_by: String
      # @rbs enabled_by: String?
      # @rbs reads: String?
      # @rbs forwards_to: String?
      # @rbs on_include: String?
      # @rbs required: String?
      # @rbs expands: String?
      # @rbs by: Array[String]
      # @rbs untyped: String?
      # @rbs overridden_by: Array[String]
      # @rbs where_typed: String?
      #: (owner: String, name: String, type: String, answered_by: String, enabled_by: String?, reads: String?, forwards_to: String?, on_include: String?, required: String?, expands: String?, by: Array[String], untyped: String?, overridden_by: Array[String], ?where_typed: String?) -> void
      def initialize(owner:, name:, type:, answered_by:, enabled_by:, reads:, forwards_to:, on_include:, required:, expands:, by:, untyped:, overridden_by:, where_typed: nil) = super

      # The row dump writes, with where_typed only where there is one.
      #: () -> Hash[Symbol, untyped]
      def to_row = where_typed ? to_h : to_h.except(:where_typed)
    end

    # assumed holds what the type takes for granted and cannot show, each
    # as one sentence that `sigfactory assumed` prints for an app where a
    # member is written.
    #
    # forwards names the methods of the library, as `Owner#name`, that
    # define for each name they are given a def that passes its arguments
    # to the same name of another object and returns what that returns, as
    # `helper_method` does: the contract stands where the app holds their
    # reviewed bodies, and only there does the gem type such a def by the
    # method it calls.
    #
    # renders names the methods of the library, as `Owner#name`, that
    # render the partial named by their `partial:` option in the view they
    # are called from, as Turbo's stream actions do: the contract stands
    # where the app holds their reviewed bodies, and only there does a
    # partial they render run in the views of the template that calls
    # them.
    #
    # writes names the methods of the library, as `Owner#name`, that write
    # one attribute of a record and change no other reader of it, but a
    # belongs_to whose key is that attribute, as Active Record's column
    # writers do: the contract stands where the app holds their reviewed
    # bodies, and only there does a column writer of the app's models
    # count as a change of those readers alone.
    #
    # raises names the methods of the library, as `Owner#name`, that raise
    # for a value of another class than the one they ask for, as Active
    # Record's association writers do: the contract stands where the app
    # holds the reviewed bodies of every method between a call and the one
    # that raises, and only there does the gem say the class of a parameter
    # that is handed to such a writer.
    #
    # places says what methods of the library ask of a value that they are
    # handed (LibraryPlaces): a parameter that the app only hands to one of
    # them needs that, where the app holds the bodies it was read from.
    #
    # helper_tests names the test classes of the library, such as
    # ActionView::TestCase, whose direct subclasses include the helper
    # module they test when Ruby makes their first instance: the contract
    # stands where the app holds the reviewed bodies of the methods that
    # pick and include it, and only there does the gem read such a test
    # with the helper's methods. routed_tests names the test classes whose
    # instances answer the app's route helpers through method_missing, as
    # ActionDispatch::IntegrationTest does: only where such a contract
    # stands does the gem give a test of a subclass the route helpers.
    # tested_views names the modules of a library for spec groups whose
    # `helper` gives the view that Action View makes for a test, as RSpec's
    # HelperExampleGroup does: only where such a contract stands does the gem
    # type `helper` with that view (Facts#tested_view).
    #
    # keeps_self names the methods of the library, as `Owner#name`, that
    # keep the block they are given, and the blocks given to the calls on
    # the object they yield to it, and run them with `call`, as Action
    # Controller's `respond_to` does: the contract stands where the app
    # holds their reviewed bodies, and only there does a write of an
    # instance variable in such a block count as a write on the caller's
    # self.
    Contract = Data.define(
      :name, #: String
      :premises, #: Array[Premise]
      :typed, #: Array[Member]
      :guards, #: Array[Guard]
      :assumed, #: Array[String]
      :string_ids, #: bool
      :forwards, #: Array[String]
      :spec_shared, #: Array[String]
      :spec_groups, #: Hash[String, String]
      :spec_folders, #: Hash[String, String]
      :renders, #: Array[String]
      :writes, #: Array[String]
      :answered, #: Array[Answered]
      :helper_tests, #: Array[String]
      :routed_tests, #: Array[String]
      :tested_views, #: Array[String]
      :keeps_self, #: Array[String]
      :raises, #: Array[String]
      :places, #: Array[LibraryPlaces::Place]
      :withdrawn #: String?
    )

    class Contract
      # @rbs name: String
      # @rbs premises: Array[Premise]
      # @rbs typed: Array[Member]
      # @rbs guards: Array[Guard]
      # @rbs assumed: Array[String]
      # @rbs string_ids: bool
      # @rbs forwards: Array[String]
      # @rbs spec_shared: Array[String]
      # @rbs spec_groups: Hash[String, String]
      # @rbs spec_folders: Hash[String, String]
      # @rbs renders: Array[String]
      # @rbs writes: Array[String]
      # @rbs answered: Array[Answered]
      # @rbs helper_tests: Array[String]
      # @rbs routed_tests: Array[String]
      # @rbs tested_views: Array[String]
      # @rbs keeps_self: Array[String]
      # @rbs raises: Array[String]
      # @rbs places: Array[LibraryPlaces::Place]
      # @rbs withdrawn: String?
      #: (name: String, premises: Array[Premise], typed: Array[Member], guards: Array[Guard], assumed: Array[String], ?string_ids: bool, ?forwards: Array[String], ?spec_shared: Array[String], ?spec_groups: Hash[String, String], ?spec_folders: Hash[String, String], ?renders: Array[String], ?writes: Array[String], ?answered: Array[Answered], ?helper_tests: Array[String], ?routed_tests: Array[String], ?tested_views: Array[String], ?keeps_self: Array[String], ?raises: Array[String], ?places: Array[LibraryPlaces::Place], ?withdrawn: String?) -> void
      def initialize(name:, premises:, typed:, guards:, assumed:, string_ids: false, forwards: [], spec_shared: [], spec_groups: {}, spec_folders: {}, renders: [], writes: [], answered: [], helper_tests: [], routed_tests: [], tested_views: [], keeps_self: [], raises: [], places: [], withdrawn: nil) = super
    end

    # The methods of one file of a gem that the booted app is asked about.
    Asked = Data.define(
      :gem, #: String
      :path, #: String
      :keys #: Array[String]
    )

    # A premise that does not hold in an app. state is the answer's, or
    # "unanswered" when the facts hold no answer for the method, or
    # "changed" when the method is the one Ruby runs with a body that
    # nobody checked. version is the version of the gem in the app, which
    # a person reads; nothing is decided by it.
    Broken = Data.define(
      :premise, #: Premise
      :state, #: String
      :detail, #: String?
      :version #: String?
    )

    class Broken
      # What the app holds of the method, as the end of a sentence.
      #: () -> String
      def here
        case state
        when "changed" then "the app's #{[premise.gem, version].compact.join(" ")} has a body of that method that sigfactory has not checked"
        when "unanswered" then "the app has not answered for that method"
        when "unread" then "sigfactory cannot read that method in the app's #{premise.gem} (#{detail})"
        when "withdrawn" then "config/sigfactory.rb says that #{detail.inspect} does not hold"
        else detail || state
        end
      end

      # The method, as a person names it.
      #: () -> String
      def method_name = premise.key.sub(/@\d+\z/, "")
    end

    # A contract in an app, with the premises that do not hold there.
    Standing = Data.define(
      :contract, #: Contract
      :broken #: Array[Broken]
    )

    class Standing
      #: () -> bool
      def stands? = broken.empty?
    end

    # @rbs!
    #   self.@shipped: Array[Contract]?

    #: (?String) -> String
    def self.source(dir = DIRECTORY)
      return "#{dir}.json" unless File.directory?(dir)
      raise Invalid, "both #{dir}/ and #{dir}.json exist; reconcile the contract files" if File.exist?("#{dir}.json")

      dir
    end

    # Read once. Check duplicate method signatures across the entire set.
    #: () -> Array[Contract]
    def self.shipped
      @shipped ||= decode(rows(source))
    end

    # Shard paths do not determine precedence. Preserve the full name order
    # used by dump, including where one folder name prefixes another.
    #: (String) -> Array[untyped]
    def self.rows(path)
      return parse(File.read(path, encoding: "UTF-8")) if File.file?(path)

      files = Dir.glob("**/*.json", base: path)
      raise Invalid, "#{path}: no contract files" if files.empty?

      combined = files.flat_map do |file|
        entries = parse(File.read(File.join(path, file), encoding: "UTF-8"))
        raise Invalid, "#{file}: empty contract" if entries.empty?

        entries.each do |entry|
          name = string(hash(entry, file)["name"], file)
          raise Invalid, "#{file}: misplaced contract #{name}" unless file == "#{name.partition(': ').first}.json"
        end
      end
      combined.sort_by { _1.fetch("name") }
    end

    # What the booted app is asked: each method the contracts stand on,
    # once, by the file it is in.
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Array[Asked]
    def self.asked(contracts)
      contracts.flat_map(&:premises).group_by { [_1.gem, _1.path] }.sort.map do |_, premises|
        first = premises.fetch(0)
        Asked.new(gem: first.gem, path: first.path, keys: premises.map(&:key).uniq.sort)
      end
    end

    # The classes and modules the contracts' types name, each once. The app
    # describes the ones no signature declares, or the types that name them
    # would stay untyped. A name an expansion fills is the app's own.
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Array[String]
    def self.named_classes(contracts)
      contracts.flat_map(&:typed).flat_map { |member|
        member.type.gsub(/%\{\w+\}(?:::\w+)*/, "").scan(/(?<![\w}])::([A-Z]\w*(?:::[A-Z]\w*)*)/).flatten
      }.uniq.sort
    end

    # The methods the contracts type, each once, by owner and name, with
    # the values a template's name is filled with: what the booted app is
    # asked about beside the methods they stand on. The app fills a
    # template's name with its own values before it answers.
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Array[[String, String, String?]]
    def self.typed(contracts)
      rows = contracts.flat_map(&:typed).map { [_1.owner, _1.name, _1.expands] } #: Array[[String, String, String?]]
      # What a member's bodies call on self is asked about too, so an
      # override the signatures do not show takes the type away.
      contracts.flat_map(&:typed).each do |member|
        member.calls.each { rows << [_1.partition("#").first, _1.partition("#").last, member.expands] }
        member.makes.each { rows << [factory(_1), "new", nil] }
      end
      contracts.flat_map(&:guards).each do |guard|
        [guard.callback, guard.reader, guard.test].each { rows << [guard.owner, _1, guard.expands] }
        # Asked only where the guard is filled: an app with no value of
        # its expansion has no guard to keep.
        guard.calls.each { rows << [guard.owner, _1, guard.expands] }
      end
      contracts.flat_map(&:answered).each do |answer|
        reader = answer.reads || answer.forwards_to or next
        rows << [reader.partition("#").first, answer.name, nil]
      end
      rows.uniq.sort_by { [_1, _2, _3.to_s] }
    end

    # The methods, as `Owner#name`, that the app is asked who answers: the
    # ones of Ruby's own classes that the members' bodies call, and the
    # members that are aliases.
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Array[[String, String]]
    def self.core(contracts)
      contracts.flat_map(&:typed).flat_map { |member| member.core + (member.alias_of ? [member.method_name] : []) }.uniq.sort.map do |method|
        owner, _, name = method.partition("#")
        [owner, name]
      end
    end

    # The module or class whose def each template owner answers with, by
    # the owner and name the contracts type: the booted app is asked about
    # that def where it fills such an owner (Member#answered_by).
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Hash[[String, String], String]
    def self.answering(contracts)
      contracts.flat_map(&:typed).filter_map { (ancestor = _1.answered_by) && [[_1.owner, _1.name], ancestor] }.to_h
               .merge(contracts.flat_map(&:typed).flat_map(&:makes).uniq.to_h { [[factory(_1), "new"], "Class"] })
    end

    # The calls that the compiled code of each such method may make, by the
    # owner and name the contracts type (Member#compiled): the booted app
    # reads that code where it answers for the method.
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Hash[[String, String], Array[String]]
    def self.compiled(contracts)
      contracts.flat_map(&:typed).reject { _1.compiled.empty? }.to_h { [[_1.owner, _1.name], _1.compiled] }
    end

    # The object of a class, as an owner is written.
    #: (String) -> String
    def self.factory(name) = "#{name}::<<self"


    # Each contract with its template members filled by the app's values:
    # one member for each value the app gave, none where it gave none. A
    # member that is no template stays as it is.
    # @rbs contracts: Array[Contract]
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Array[Contract], Hash[String, Array[Hash[String, String]]]?) -> Array[Contract]
    def self.expand(contracts, expansions)
      contracts.map do |contract|
        next contract if contract.typed.none?(&:expands) && contract.guards.none?(&:expands) && contract.answered.none?(&:expands)

        contract.with(typed: contract.typed.flat_map { filled(_1, expansions) }, guards: contract.guards.flat_map { filled_guard(_1, expansions) },
                      answered: contract.answered.flat_map { filled_answer(_1, expansions) })
      end
    end

    # The guard once for each value of its expansion, filled with that
    # value; a guard that is no template, as it is.
    # @rbs guard: Guard
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Guard, Hash[String, Array[Hash[String, String]]]?) -> Array[Guard]
    def self.filled_guard(guard, expansions)
      source = guard.expands
      return [guard] unless source

      (expansions&.fetch(source, nil) || []).map do |value|
        fill = value.to_h { [_1.to_sym, _2] }
        kept = guard.kept
        guard.with(callback: format(guard.callback, **fill), reader: format(guard.reader, **fill), test: format(guard.test, **fill),
                   type: format(guard.type, **fill), kept: kept && format(kept, **fill), expands: nil)
      end
    end

    # The answered name once for each value of its expansion, filled with
    # that value; one that is no template, as it is.
    # @rbs answered: Answered
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Answered, Hash[String, Array[Hash[String, String]]]?) -> Array[Answered]
    def self.filled_answer(answered, expansions)
      source = answered.expands
      return [answered] unless source

      named = [answered.name, answered.type].join.scan(/%\{(\w+)\}/).flatten.uniq
      (expansions&.fetch(source, nil) || []).filter_map do |value|
        next unless named.all? { value.key?(_1) }

        fill = value.to_h { [_1.to_sym, _2] }
        answered.with(name: format(answered.name, **fill), type: format(answered.type, **fill), expands: nil)
      end
    end

    # The values a run fills from the checked files, never from the booted
    # app: the calls a spec makes change on every edit, and reading them
    # in the app would boot it again for each.
    # Each with the keys of its values, as Reflect::EXPANSION_FILLS gives
    # them for the values the app fills.
    CHECKED_EXPANSIONS = { "predicate_matchers" => %w[accessor], "custom_matchers" => %w[accessor], "negated_matchers" => %w[accessor],
                            "environment_questions" => %w[accessor], "text_questions" => %w[accessor], "custom_tags" => %w[accessor],
                            "builder_keys" => %w[accessor] }.freeze #: Hash[String, Array[String]]

    # The names of the values the booted app fills the contracts'
    # templates with, and of the ones that a rule on a contract's body reads
    # beside it (RecordMails).
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> Array[String]
    def self.expanded(contracts)
      ((contracts.flat_map(&:typed) + contracts.flat_map(&:guards) + contracts.flat_map(&:answered)).filter_map(&:expands) +
        (contracts.any? { _1.forwards.include?(RecordMails::RECEIVER) } ? [RecordMails::EXPANSION] : [])).uniq.sort - CHECKED_EXPANSIONS.keys
    end

    # The member once for each value of its expansion, filled with that
    # value; a member that names no expansion, as it is. A member that is
    # no template and names one is a gate: once where the app holds a
    # value, and not at all where it holds none. A value that lacks a key
    # the template names fills nothing: no name can be made of it.
    # @rbs member: Member
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Member, Hash[String, Array[Hash[String, String]]]?) -> Array[Member]
    def self.filled(member, expansions)
      source = member.expands
      return [member] unless source

      values = expansions&.fetch(source, nil) || [] #: Array[Hash[String, String]]
      named = [member.owner, member.name, member.type, member.reaches.to_s, *member.by, *member.kept_names].join.scan(/%\{(\w+)\}/).flatten.uniq
      values.filter_map do |value|
        next unless named.all? { value.key?(_1) }

        fill = value.to_h { [_1.to_sym, _2] }
        reaches = member.reaches
        member.with(owner: format(member.owner, **fill), name: format(member.name, **fill), type: format(member.type, **fill),
                    reaches: reaches && format(reaches, **fill), by: member.by.map { format(_1, **fill) },
                    kept_names: member.kept_names.map { format(_1, **fill) }, expands: nil)
      end
    end

    # Whether the answers leave out a method the contracts stand on or
    # type, or the values a template is filled with, so the app has to be
    # asked again. bodies, typed, and expansions are nil for facts that
    # were asked about none.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs typed: Array[Facts::TypedMethod]?
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Array[Contract], Array[Facts::Body]?, Array[Facts::TypedMethod]?, ?Hash[String, Array[Hash[String, String]]]?) -> bool
    def self.unanswered?(contracts, bodies, typed, expansions = nil)
      return true if expanded(contracts).any? { !expansions&.key?(_1) }

      answered = (bodies || []).to_set { [_1.gem, _1.path, _1.key] }
      runs, rest = (typed || []).partition { Facts::RUNS.include?(_1.defined_as) }
      held = rest.to_set { [_1.owner, _1.name] }
      return true unless (core(contracts) - runs.map { [_1.owner, _1.name] }).empty?

      contracts.flat_map(&:premises).any? { !answered.include?([_1.gem, _1.path, _1.key]) } ||
        typed(expand(contracts, expansions)).any? { !held.include?([_1, _2]) }
    end

    # The contracts once the app says that premises do not hold: a
    # contract that assumes one of those sentences is kept, marked with
    # the sentence, and never stands, so each type it gives stays untyped,
    # as where a premise breaks; left out, the methods it governs would
    # take the registry's type, which stands on the same bodies. And the
    # sentences no contract assumes, which may be a typo or a sentence of
    # another version of sigfactory.
    # @rbs contracts: Array[Contract]
    # @rbs sentences: Array[String]
    #: (Array[Contract], Array[String]) -> [Array[Contract], Array[String]]
    def self.withdraw(contracts, sentences)
      return [contracts, []] if sentences.empty?

      kept = contracts.map { |contract| (said = contract.assumed.find { sentences.include?(_1) }) ? contract.with(withdrawn: said) : contract }
      [kept, sentences.uniq - contracts.flat_map(&:assumed)]
    end

    # Each contract with the premises that do not hold in the app that
    # gave these answers.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    #: (Array[Contract], Array[Facts::Body]?) -> Array[Standing]
    def self.standing(contracts, bodies)
      answers = (bodies || []).to_h { [[_1.gem, _1.path, _1.key], _1] }
      contracts.map do |contract|
        # A contract the app withdrew breaks on its first premise, so each
        # reason names the sentence.
        said = contract.withdrawn
        broken = if said then [Broken.new(premise: contract.premises.fetch(0), state: "withdrawn", detail: said, version: nil)]
                 else contract.premises.filter_map { broken(_1, answers.fetch([_1.gem, _1.path, _1.key], nil)) }
                 end
        Standing.new(contract: contract, broken: broken)
      end
    end

    # Why the app does not hold the defs that method (`Owner#name`) makes
    # as the contracts that forward it say, nil when one of them stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs method: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.unforwarded(contracts, bodies, method)
      stood = standing(contracts.select { _1.forwards.include?(method) }, bodies)
      return "no contract sigfactory ships says what #{method} defines" if stood.empty?
      return nil if stood.any?(&:stands?)

      broken = stood.first&.broken&.first or return nil
      "sigfactory reads what #{method} defines only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # Why the app's column writers may change more than their column and
    # the belongs_to that read it, as the contracts that write through
    # that method (`Owner#name`) say, nil when one of them stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs method: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.unwritten(contracts, bodies, method)
      stood = standing(contracts.select { _1.writes.include?(method) }, bodies)
      return "no contract sigfactory ships says what #{method} changes" if stood.empty?
      return nil if stood.any?(&:stands?)

      broken = stood.first&.broken&.first or return nil
      "sigfactory reads what #{method} changes only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # Why the gem does not know that that method (`Owner#name`) raises for
    # a value of another class, as the contracts on it say, nil when one of
    # them stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs method: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.unraised(contracts, bodies, method)
      stood = standing(contracts.select { _1.raises.include?(method) }, bodies)
      return "no contract sigfactory ships says what #{method} raises for" if stood.empty?
      return nil if stood.any?(&:stands?)

      broken = stood.first&.broken&.first or return nil
      "sigfactory reads what #{method} raises for only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # What the libraries of the app ask of the values they are handed, from
    # the contracts that stand there.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    #: (Array[Contract], Array[Facts::Body]?) -> Array[LibraryPlaces::Place]
    def self.places(contracts, bodies)
      standing(contracts.reject { _1.places.empty? }, bodies).select(&:stands?).flat_map { _1.contract.places }
    end

    # Why the app does not render a partial in the view of the template
    # that calls that method (`Owner#name`) with `partial:`, as the
    # contracts that render through it say, nil when one of them stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs method: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.unrendered(contracts, bodies, method)
      stood = standing(contracts.select { _1.renders.include?(method) }, bodies)
      return "no contract sigfactory ships says what #{method} renders" if stood.empty?
      return nil if stood.any?(&:stands?)

      # Report a missing callee on the path whose caller matched, even
      # when the other path failed on just the caller itself.
      nearest = stood.max_by { |row| row.contract.premises.take_while { |p| row.broken.none? { _1.premise == p } }.size }
      broken = nearest&.broken&.first or return nil

      "sigfactory reads the partial #{method} renders only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # Why the app's direct subclasses of that test class (such as
    # ActionView::TestCase) are not read with the helper module they test,
    # as the contracts that say so stand on, nil when one of them stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs klass: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.untested(contracts, bodies, klass)
      stood = standing(contracts.select { _1.helper_tests.include?(klass) }, bodies)
      return "no contract sigfactory ships says which helper module a test below #{klass} includes" if stood.empty?
      return nil if stood.any?(&:stands?)

      broken = stood.first&.broken&.first or return nil
      "sigfactory reads the helper a test below #{klass} includes only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # Why the tests of the app's subclasses of that test class (such as
    # ActionDispatch::IntegrationTest) are not given the route helpers, as
    # the contracts that say so stand on, nil when one of them stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs klass: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.unrouted(contracts, bodies, klass)
      stood = standing(contracts.select { _1.routed_tests.include?(klass) }, bodies)
      return "no contract sigfactory ships says that a test below #{klass} answers the route helpers" if stood.empty?
      return nil if stood.any?(&:stands?)

      broken = stood.first&.broken&.first or return nil
      "sigfactory gives the route helpers to a test below #{klass} only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # Why a write of an instance variable in a block given to that method
    # (`Owner#name`), or to a call on what it yields, does not count as a
    # write on the caller's self, nil when a contract that says so stands.
    # @rbs contracts: Array[Contract]
    # @rbs bodies: Array[Facts::Body]?
    # @rbs method: String
    #: (Array[Contract], Array[Facts::Body]?, String) -> String?
    def self.unkept(contracts, bodies, method)
      stood = standing(contracts.select { _1.keeps_self.include?(method) }, bodies)
      return "no contract sigfactory ships says with which self #{method} runs its blocks" if stood.empty?
      return nil if stood.any?(&:stands?)

      broken = stood.first&.broken&.first or return nil
      "sigfactory reads the blocks of #{method} on the caller's self only while #{broken.method_name} of #{broken.premise.gem} is the method it checked, and here #{broken.here}"
    end

    # Why a premise does not hold by the app's answer for its method, nil
    # when it holds.
    # @rbs premise: Premise
    # @rbs answer: Facts::Body?
    #: (Premise, Facts::Body?) -> Broken?
    def self.broken(premise, answer)
      return nil if premise.where_loaded && %w[unloaded missing].include?(answer&.state)
      return nil if premise.where_written && answer&.state == "unwritten"
      return Broken.new(premise: premise, state: "unanswered", detail: nil, version: nil) unless answer
      return Broken.new(premise: premise, state: answer.state, detail: answer.detail, version: answer.version) unless answer.state == "active"

      digest = answer.digest
      Broken.new(premise: premise, state: "changed", detail: digest, version: answer.version) unless digest && premise.bodies.include?(digest)
    end

    # A class or module named from the root in a type. The last part of
    # an interface or an alias (`::Shop::_Sold`, `::Shop::price`) is not
    # one, and its namespace is.
    NAMED = /(?<![\w:])::([A-Z]\w*(?:::[A-Z]\w*)*)/ #: Regexp

# The members of typed that lose their type because a method their
# `by` names is one another of the shipped members types and that one
# has none in the app, each with the member it read through. Where its
# `core` names the class whose object it calls the method on, as String#in?
# for Object#in?, the booted app said that the reviewed body runs there
# (Signatures' replaced_core), so what another class answers takes nothing
# from it. A member
# of a class made for each value names the module's def it stands on,
# as update stands on ActiveRecord::Suppressor#save, and so falls with
# the member of the same class that def answers (`answered_by`), as
# Customer#save: that class may answer the name with another def. typed
# holds the members that have a type so far, and members every shipped
# one; the caller drops the members given and asks again until none is
# left, so a chain of members falls in as many rounds as it is long.
# @rbs typed: Array[Member]
# @rbs members: Array[Member]
#: (Array[Member], Array[Member]) -> Array[[Member, Member]]
def self.withdrawn(typed, members) = fallen(leaning(typed, members), typed.to_set(&:method_name))

# Of members that read through others (leaning), each whose own name is
# still kept and which reads through one whose name is not, with that one.
# @rbs leaning: Array[[Member, Array[Member]]]
# @rbs kept: Set[String]
#: (Array[[Member, Array[Member]]], Set[String]) -> Array[[Member, Member]]
def self.fallen(leaning, kept)
  leaning.filter_map do |member, others|
    next unless kept.include?(member.method_name)

    lost = others.find { !kept.include?(_1.method_name) } or next
    [member, lost]
  end
end

# The members of typed that read through another shipped member, each with
# the ones it reads through. It says nothing of which have a type so far,
# so a caller that drops members in rounds asks for it once: finding it
# took most of the time of a round.
# @rbs typed: Array[Member]
# @rbs members: Array[Member]
#: (Array[Member], Array[Member]) -> Array[[Member, Array[Member]]]
def self.leaning(typed, members)
  shipped = members.to_h { [_1.method_name, _1] }
  answering = members.filter_map { (ancestor = _1.answered_by) && [[_1.owner, "#{ancestor}##{_1.name}"], _1] }.to_h
  typed.filter_map do |member|
    next if member.by.empty?

    named = member.method_name
    asked = asked_names(member) unless member.core.empty?
    others = member.by.filter_map do |method|
      other = shipped[method] || answering[[member.owner, method]]
      other if other && other.method_name != named && !(asked && asked.include?(method[CALL_NAME].to_s))
    end
    [member, others] unless others.empty?
  end
end

    CALL_NAME = /(?:::<<self)?#[^#]+\z/ #: Regexp

    # Count all calls, even those with no shipped member. Two owners for
    # the same name leave the receiver in doubt. Count once per member.
    #: (Member) -> Set[String]
    def self.asked_names(member)
      counts = member.by.filter_map { _1[CALL_NAME] }.tally
      member.core.filter_map { _1[CALL_NAME] }.select { counts[_1] == 1 }.to_set
    end

    # Whether the booted app was asked for the method on the one class that
    # the member calls it on.
    # @rbs member: Member
    # @rbs method: String
    #: (Member, String) -> bool
    def self.asked_there?(member, method)
      return false if member.core.empty?

      asked_names(member).include?(method[CALL_NAME].to_s)
    end

    # The classes and modules the types of the members name, which the
    # signatures an app reads have to know before a type can be written.
    # @rbs members: Array[Member]
    #: (Array[Member]) -> Array[String]
    def self.names(members) = members.flat_map { _1.type.scan(NAMED).flatten }.uniq.sort

    # The classes of Ruby's own that a type may be written on for a method
    # they inherit, where it holds for the class and not for the module that
    # defines it: compact_blank gives an Array on an Array, and a
    # lazy list on a lazy one, which includes Enumerable too.
    HEIRS = %w[Array Date Time].freeze #: Array[String]

    # The type parameters of its owner that a type names, as K and V in
    # `() -> ::Hash[K, V]`: every class is named from the root, and an
    # overload lists its own ones in front, as `[T] () { () -> T } -> T`.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.variables(type)
      own = type.scan(/(?:\A|\|)\s*\[([^()]*)\]\s*[({]/).join(" ").scan(/(?<![\w:])[A-Z]\w*/)
      type.scan(/(?<![\w:%{"])[A-Z]\w*(?!\w|::)/).map(&:to_s).uniq - own.map(&:to_s)
    end

    # The contracts as the shipped file holds them, with the form the
    # digests were written in.
    # @rbs contracts: Array[Contract]
    #: (Array[Contract]) -> String
    def self.dump(contracts)
      rows = contracts.sort_by(&:name).map do |contract|
        { name: contract.name, premises: contract.premises.map(&:to_h), typed: contract.typed.map(&:to_row), guards: contract.guards.map(&:to_h),
          answered: contract.answered.map(&:to_row), assumed: contract.assumed, string_ids: contract.string_ids, forwards: contract.forwards, renders: contract.renders,
          writes: contract.writes, spec_shared: contract.spec_shared, spec_groups: contract.spec_groups, spec_folders: contract.spec_folders, helper_tests: contract.helper_tests, routed_tests: contract.routed_tests }.merge(contract.tested_views.empty? ? {} : { tested_views: contract.tested_views }).merge(contract.keeps_self.empty? ? {} : { keeps_self: contract.keeps_self }).merge(contract.raises.empty? ? {} : { raises: contract.raises }).merge(contract.places.empty? ? {} : { places: contract.places.map(&:to_h) })
      end
      "#{JSON.pretty_generate({ sigfactory_contracts: FORMAT, digests: TreeDigest.form_name, contracts: rows })}\n"
    end

    # Raises Invalid for a text that is not what dump writes, or whose
    # digests another form of the digest wrote: those would match no body.
    # @rbs text: String
    #: (String) -> Array[Contract]
    def self.read(text)
      decode(parse(text))
    end

    #: (String) -> Array[untyped]
    def self.parse(text)
      value = JSON.parse(text)
      top = hash(value, "contracts")
      format = top["sigfactory_contracts"]
      raise Invalid, "contracts.sigfactory_contracts: format #{format.inspect}, but this sigfactory reads format #{FORMAT}" unless format == FORMAT
      form = top["digests"]
      raise Invalid, "contracts.digests: #{form.inspect}, but this sigfactory writes #{TreeDigest.form_name}" unless form == TreeDigest.form_name

      list(top["contracts"], "contracts.contracts")
    rescue JSON::ParserError => e
      raise Invalid, "contracts: not JSON (#{e.message})"
    end

    #: (Array[untyped]) -> Array[Contract]
    def self.decode(rows)
      typed = {} #: Hash[[String, String, bool], String]
      rows.each_with_index.map do |row, index|
        at = "contracts.contracts[#{index}]"
        contract = hash(row, at)
        Contract.new(
          name: string(contract["name"], "#{at}.name"),
          premises: list(contract["premises"], "#{at}.premises").each_with_index.map do |found, place|
            premise = hash(found, "#{at}.premises[#{place}]")
            Premise.new(gem: string(premise["gem"], "#{at}.premises[#{place}].gem"), path: string(premise["path"], "#{at}.premises[#{place}].path"),
                        key: string(premise["key"], "#{at}.premises[#{place}].key"),
                        bodies: list(premise["bodies"], "#{at}.premises[#{place}].bodies").map { string(_1, "#{at}.premises[#{place}].bodies") },
                        where_loaded: boolean(premise["where_loaded"], "#{at}.premises[#{place}].where_loaded"),
                        where_written: boolean(premise["where_written"], "#{at}.premises[#{place}].where_written"))
          end,
          typed: list(contract["typed"], "#{at}.typed").each_with_index.map do |found, place|
            member = hash(found, "#{at}.typed[#{place}]")
            typed_at = "#{at}.typed[#{place}]"
            entry = Member.new(owner: string(member["owner"], "#{typed_at}.owner"), name: string(member["name"], "#{typed_at}.name"),
                               gem: string(member["gem"], "#{typed_at}.gem"), path: string(member["path"], "#{typed_at}.path"),
                               shape: string(member["shape"], "#{typed_at}.shape"), type: string(member["type"], "#{typed_at}.type"),
                               defined_by: optional(member, "defined_by", typed_at), statement: optional(member, "statement", typed_at),
                               reads: optional(member, "reads", typed_at), reaches: optional(member, "reaches", typed_at),
                               writers: list(member["writers"], "#{typed_at}.writers").map { string(_1, "#{typed_at}.writers") },
                               generator: optional(member, "generator", typed_at), expands: optional(member, "expands", typed_at),
                               answered_by: optional(member, "answered_by", typed_at),
                               by: list(member["by"], "#{typed_at}.by").map { string(_1, "#{typed_at}.by") },
                               registry: optional(member, "registry", typed_at), partial: member.key?("partial") ? boolean(member["partial"], "#{typed_at}.partial") : false,
                               calls: member.key?("calls") ? list(member["calls"], "#{typed_at}.calls").map { string(_1, "#{typed_at}.calls") } : [],
                               closed: member.key?("closed") ? boolean(member["closed"], "#{typed_at}.closed") : false,
                               makes: member.key?("makes") ? list(member["makes"], "#{typed_at}.makes").map { string(_1, "#{typed_at}.makes") } : [],
                               core: member.key?("core") ? list(member["core"], "#{typed_at}.core").map { string(_1, "#{typed_at}.core") } : [],
                               core_as: member.key?("core_as") ? hash(member["core_as"], "#{typed_at}.core_as").transform_values { string(_1, "#{typed_at}.core_as") } : {},
                               variables: member.key?("variables") ? list(member["variables"], "#{typed_at}.variables").map { string(_1, "#{typed_at}.variables") } : [],
                               alias_of: member["alias_of"]&.then { string(_1, "#{typed_at}.alias_of") },
                               compiled: member.key?("compiled") ? list(member["compiled"], "#{typed_at}.compiled").map { string(_1, "#{typed_at}.compiled") } : [],
                               kept_names: member.key?("kept_names") ? list(member["kept_names"], "#{typed_at}.kept_names").map { string(_1, "#{typed_at}.kept_names") } : [])
            # A template is filled by the app's values. A member that is no
            # template and names an expansion is gated by it: it stands once
            # where the app holds a value and not where it holds none.
            if entry.expands.nil? && [entry.owner, entry.name, entry.type, entry.reaches.to_s].any? { _1.include?("%{") }
              raise Invalid, "#{typed_at}: a member whose owner, name, type, or reaches holds %{...} names the values it is filled with (expands)"
            end
            # A generator makes a method for each value, so its owner or name
            # holds one; a plain def keeps both, and only its type is filled.
            # A class made for each value answers with an ancestor's def, so
            # only its owner holds one.
            if (ancestor = entry.answered_by)
              unless entry.generator.nil? && (entry.owner.include?("%{") || HEIRS.include?(entry.owner)) && [entry.name, entry.reaches.to_s, ancestor].none? { _1.include?("%{") }
                raise Invalid, "#{typed_at}: a member answered by #{ancestor} has a template owner or one of #{HEIRS.join(", ")}, and no generator, name, or reaches with %{...}"
              end
            elsif entry.registry
              raise Invalid, "#{typed_at}: a member that names a registry entry is answered by an ancestor of a class made for each model"
            elsif entry.compiled.any?
              # The names of such methods are the template, and the code of
              # each is what is read, so nothing else says how it was made.
              unless entry.name.include?("%{") && entry.generator.nil? && entry.defined_by.nil? && entry.reads.nil? && [entry.owner, entry.reaches.to_s].none? { _1.include?("%{") }
                raise Invalid, "#{typed_at}: a member read from its compiled code has a template name, and no generator, defined_by, reads, or owner with %{...}"
              end
            elsif entry.generator.nil? != [entry.owner, entry.name, entry.reaches.to_s].none? { _1.include?("%{") }
              raise Invalid, "#{typed_at}: a member's owner, name, or reaches holds %{...} exactly when a generator makes the method"
            end

            raise Invalid, "#{typed_at}: a partial member is a template, made by a generator for each value" if entry.partial && (entry.expands.nil? || entry.generator.nil?)

            # Two types for one method would make the one an app gets
            # depend on the order of the file. Partial members join, in an
            # order of their own (Member#partial).
            key = [entry.owner, entry.name, entry.partial] #: [String, String, bool]
            other = typed[key]
            raise Invalid, "#{typed_at}: #{entry.owner}##{entry.name} has a type at #{other} already" if other && !entry.partial
            unlike = [entry.owner, entry.name, !entry.partial] #: [String, String, bool]
            raise Invalid, "#{typed_at}: #{entry.owner}##{entry.name} has a type at #{typed[unlike]} already" if typed[unlike]

            typed[key] = typed_at
            entry
          end,
          guards: list(contract["guards"], "#{at}.guards").each_with_index.map { |found, place| guard(found, "#{at}.guards[#{place}]") },
          assumed: list(contract["assumed"], "#{at}.assumed").map { string(_1, "#{at}.assumed") },
          string_ids: boolean(contract["string_ids"], "#{at}.string_ids"),
          forwards: list(contract["forwards"], "#{at}.forwards").map { string(_1, "#{at}.forwards") },
          renders: list(contract["renders"], "#{at}.renders").map { string(_1, "#{at}.renders") },
          spec_shared: list(contract["spec_shared"], "#{at}.spec_shared").map { string(_1, "#{at}.spec_shared") },
          spec_groups: hash(contract["spec_groups"], "#{at}.spec_groups").transform_values { string(_1, "#{at}.spec_groups") },
          spec_folders: hash(contract["spec_folders"], "#{at}.spec_folders").transform_values { string(_1, "#{at}.spec_folders") },
          writes: list(contract["writes"], "#{at}.writes").map { string(_1, "#{at}.writes") },
          helper_tests: list(contract["helper_tests"], "#{at}.helper_tests").map { string(_1, "#{at}.helper_tests") },
          routed_tests: list(contract["routed_tests"], "#{at}.routed_tests").map { string(_1, "#{at}.routed_tests") },
          # Written only where a contract names one, so older rows read as none.
          tested_views: list(contract.fetch("tested_views", []), "#{at}.tested_views").map { string(_1, "#{at}.tested_views") },
          keeps_self: list(contract.fetch("keeps_self", []), "#{at}.keeps_self").map { string(_1, "#{at}.keeps_self") },
          raises: list(contract.fetch("raises", []), "#{at}.raises").map { string(_1, "#{at}.raises") },
          places: list(contract.fetch("places", []), "#{at}.places").each_with_index.map { |row, place| library_place(row, "#{at}.places[#{place}]") },
          answered: list(contract["answered"], "#{at}.answered").each_with_index.map { |found, place| answered(found, "#{at}.answered[#{place}]") },
          # Only the app withdraws a contract, never the file.
          withdrawn: nil
        )
      end
    end

    # An answered name as dump writes it.
    # @rbs found: untyped
    # @rbs at: String
    #: (untyped, String) -> Answered
    def self.answered(found, at)
      row = hash(found, at)
      entry = Answered.new(owner: string(row["owner"], "#{at}.owner"), name: string(row["name"], "#{at}.name"), type: string(row["type"], "#{at}.type"),
                           answered_by: string(row["answered_by"], "#{at}.answered_by"), enabled_by: optional(row, "enabled_by", at), reads: optional(row, "reads", at),
                           forwards_to: optional(row, "forwards_to", at), on_include: optional(row, "on_include", at), required: optional(row, "required", at), expands: optional(row, "expands", at),
                           by: list(row["by"], "#{at}.by").map { string(_1, "#{at}.by") }, untyped: optional(row, "untyped", at),
                           overridden_by: list(row["overridden_by"], "#{at}.overridden_by").map { string(_1, "#{at}.overridden_by") },
                           where_typed: row.key?("where_typed") ? optional(row, "where_typed", at) : nil)
      if (source = entry.on_include)
        unless source.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*#\w+[!?]?\z/) && source.end_with?("##{entry.name}") &&
               !entry.forwards_to && !entry.reads && !entry.enabled_by && !entry.required && !entry.expands && entry.type.end_with?(" -> untyped") && entry.untyped
          raise Invalid, "#{at}: an included delegate needs the same name and an untyped result"
        end
      end
      if (target = entry.forwards_to)
        unless target.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*#\w+[!?]?\z/) && target.end_with?("##{entry.name}") &&
               !entry.reads && !entry.enabled_by && !entry.required && !entry.expands && entry.type.end_with?(" -> untyped") && entry.untyped
          raise Invalid, "#{at}: a forwarded method needs the same name and an untyped result"
        end
      end
      if (reader = entry.reads)
        unless reader.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*#\w+\z/) && reader.end_with?("##{entry.name}") &&
               !entry.enabled_by && !entry.required && !entry.expands && entry.type == "() -> untyped" && entry.untyped
          raise Invalid, "#{at}: a forwarded reader needs the same name and an untyped result"
        end
      end
      unless entry.expands.nil? == [entry.name, entry.type].none? { _1.include?("%{") }
        raise Invalid, "#{at}: an answered name names the values it is filled with (expands) exactly when its name or type holds %{...}"
      end
      raise Invalid, "#{at}: by: holds answered_by" unless entry.by.include?(entry.answered_by)

      entry
    end

    # A guard as dump writes it.
    # @rbs found: untyped
    # @rbs at: String
    #: (untyped, String) -> Guard
    def self.guard(found, at)
      row = hash(found, at)
      guard = Guard.new(owner: string(row["owner"], "#{at}.owner"), gem: string(row["gem"], "#{at}.gem"), path: string(row["path"], "#{at}.path"),
                        callback: string(row["callback"], "#{at}.callback"), callback_shape: string(row["callback_shape"], "#{at}.callback_shape"),
                        reader: string(row["reader"], "#{at}.reader"), test: string(row["test"], "#{at}.test"), type: string(row["type"], "#{at}.type"),
                        clears: list(row["clears"], "#{at}.clears").map { string(_1, "#{at}.clears") },
                        calls: list(row["calls"], "#{at}.calls").map { string(_1, "#{at}.calls") }, kept: optional(row, "kept", at),
                        generator: optional(row, "generator", at), expands: optional(row, "expands", at))
      unless guard.expands.nil? == [guard.callback, guard.reader, guard.test, guard.type, guard.kept.to_s].none? { _1.include?("%{") }
        raise Invalid, "#{at}: a guard names the values it is filled with (expands) exactly when a name or its type holds %{...}"
      end
      raise Invalid, "#{at}: a template guard is defined by a generator" if guard.expands && guard.generator.nil?

      guard
    end

    # @rbs value: untyped
    # @rbs at: String
    #: (untyped, String) -> Hash[String, untyped]
    def self.hash(value, at) = value.is_a?(Hash) ? value : raise(Invalid, "#{at}: expected object, got #{value.inspect}")

    # @rbs value: untyped
    # @rbs at: String
    #: (untyped, String) -> Array[untyped]
    def self.list(value, at) = value.is_a?(Array) ? value : raise(Invalid, "#{at}: expected array, got #{value.inspect}")

    # A key every member has, whose value is a string or null.
    # @rbs row: Hash[String, untyped]
    # @rbs key: String
    # @rbs at: String
    #: (Hash[String, untyped], String, String) -> String?
    def self.optional(row, key, at)
      raise Invalid, "#{at}: expected key #{key}" unless row.key?(key)

      value = row[key]
      value.nil? ? nil : string(value, "#{at}.#{key}")
    end

    # @rbs value: untyped
    # @rbs at: String
    #: (untyped, String) -> String
    def self.string(value, at) = value.is_a?(String) ? value : raise(Invalid, "#{at}: expected string, got #{value.inspect}")

    # A row that says neither what the method asks nor that it takes any value
    # says nothing, and one that takes any value takes nil and false too.
    # @rbs found: untyped
    # @rbs at: String
    #: (untyped, String) -> LibraryPlaces::Place
    def self.library_place(found, at)
      row = hash(found, at)
      place = row["place"].is_a?(Integer) ? row["place"] : string(row["place"], "#{at}.place") #: Integer | String
      entry = LibraryPlaces::Place.new(method: string(row["method"], "#{at}.method"), place:, asks: list(row["asks"], "#{at}.asks").map { string(_1, "#{at}.asks") },
                                       passes: list(row["passes"], "#{at}.passes").map { string(_1, "#{at}.passes") }, any: boolean(row["any"], "#{at}.any"),
                                       calls: list(row.fetch("calls", []), "#{at}.calls").map { string(_1, "#{at}.calls") }, shapes: nil)
      raise Invalid, "#{at}: a place takes any value, nil and false among them, or asks for something" if entry.any ? !entry.passes.empty? : entry.asks.empty?

      entry
    end

    # @rbs value: untyped
    # @rbs at: String
    #: (untyped, String) -> bool
    def self.boolean(value, at) = [true, false].include?(value) ? value : raise(Invalid, "#{at}: expected true or false, got #{value.inspect}")
  end
end
