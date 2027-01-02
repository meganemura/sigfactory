# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../facts"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # The classes that answer names no signature can hold, since a
  # method_missing of the app's own code, of `delegate_missing_to`, or of a
  # delegator takes them: `Row.new(order).total` runs where Row has
  # `delegate_missing_to :order`. A refusal of a name on such a class is no
  # finding, on the side, the class or its objects, that has the
  # method_missing. Which names it raises for is not read, so a misspelled
  # one is not reported there either.
  #
  # A model hands the names on to the model of an association, and the
  # signatures declare those, so a refusal on a model stays, unless the
  # target is not one model or the app writes the method_missing itself.
  #
  # It is pure: a diagnostic, the text of its file, the facts, and the
  # outlines of the code the autoloaders do not load in. It knows Prism and
  # nothing of Steep or files.
  class AnsweringClasses
    REFUSED = /\AType `(.+)` does not have method `([^`]+)`\z/m #: Regexp
    # What the checker says of `rows.map(&:total)` where Row has no `total`.
    PASSED = /\ACannot pass a value of type `::Proc` as a block-pass-argument of type `\(?\^\((.+?)\) -> .+`\z/m #: Regexp
    MISSING = "method_missing" #: String
    DELEGATES = "delegate_missing_to" #: String

    # Ruby's own classes that hand every name to another object, Active
    # Support's Hashes that read every name as a key, and Active Storage's
    # proxy, which hands every name to its attachment.
    DELEGATORS = %w[ActiveStorage::Attached::One Delegator SimpleDelegator ActiveSupport::OrderedOptions ActiveSupport::InheritableOptions].freeze #: Array[String]

    # Action View's tag builder makes an element of any name, and Jbuilder a
    # key.
    BUILDERS = %w[ActionView::Helpers::TagHelper::TagBuilder Jbuilder JbuilderTemplate].freeze #: Array[String]

    # ruby-vips runs the operation of the name, on the class and on its
    # images: `Vips::Image.black(8, 8)`.
    OPERATED = %w[Vips::Image].freeze #: Array[String]

    # A migration class hands a name on to a migration of it, which runs the
    # statement: `class AddColour < ActiveRecord::Migration[8.0]` may hold
    # `change_table :orders do |t| ... end` with no def around it.
    MIGRATION = /\A(?:::)?ActiveRecord::Migration(?:\[[\d.]+\]|::Current|::Compatibility::V\d+_\d+)?\z/ #: Regexp
    # The facts' names of the adapter's methods that a migration sends on.
    STATEMENTS = "migration_statements" #: String

    # Active Support's texts that answer a question about any other text, as
    # `Rails.env.staging?`.
    INQUIRERS = %w[ActiveSupport::StringInquirer ActiveSupport::EnvironmentInquirer].freeze #: Array[String]

    # Rails' configurations keep a value under any name. One that was not
    # written raises when it is read.
    SETTINGS = %w[Rails::Railtie::Configuration Rails::Engine::Configuration Rails::Application::Configuration].freeze #: Array[String]

    # Active Model's method_missing answers the names of the Hash that
    # `attributes` gives, so a class with no method `attributes` answers none
    # but its own. With ActiveModel::Attributes those are declared.
    HASHED = %w[ActiveModel::AttributeMethods ActiveModel::Dirty].freeze #: Array[String]
    DECLARED = "ActiveModel::Attributes" #: String

    # An integration test hands the public methods of its session on, as in
    # `host! "shop.example"`.
    INTEGRATION = "ActionDispatch::IntegrationTest" #: String
    SESSION = %w[
      accept accept= body controller cookies headers host host! host= https! https? path process redirect? remote_addr remote_addr= request request_count
      request_count= response status status_message url_options
    ].freeze #: Array[String]

    # The classes and modules of libraries that say something here.
    LIBRARY = [*DELEGATORS, *HASHED, DECLARED, INTEGRATION].freeze #: Array[String]

    # What a class or a module says of itself: its superclass and mixins by
    # every name each may stand for, and whether it takes any name, on its
    # objects and on itself.
    Side = Data.define(
      :supers, #: Array[String]
      :includes, #: Array[String]
      :extends, #: Array[String]
      :instance, #: bool
      :singleton, #: bool
      :hashed, #: bool
      :methods, #: Array[String]
      :own #: Array[String]
    )

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @outlines: ^() -> Array[Outline::Namespace]
    # @rbs @declared: ^() -> Set[String]
    # @rbs @names: Set[String]?
    # @rbs @inner: Set[String]?
    # @rbs @read: Hash[String, Side]?
    # @rbs @written: Hash[String, Array[Outline::Namespace]]
    # @rbs @above: Hash[String, Array[String?]]

    # outlines gives the classes of the checked files that the facts do not
    # hold. It is asked only for a class that the facts do not know. text
    # gives the text of a file by its path from the root, and declared the
    # classes, modules, and constants of libraries that the signatures or the
    # facts name.
    # @rbs facts: Facts
    # @rbs text: ^(String) -> String?
    # @rbs declared: ^() -> Set[String]
    # @rbs &outlines: () -> Array[Outline::Namespace]
    #: (Facts, ^(String) -> String?, declared: ^() -> Set[String]) { () -> Array[Outline::Namespace] } -> void
    def initialize(facts, text, declared:, &outlines)
      @written = {}
      @above = {}
      @declared = declared
      @facts = facts
      @text = text
      @outlines = outlines
    end

    # Whether the diagnostic refuses a name on a value whose class may
    # answer it, whichever class of a union the value has: another class of
    # the union may have the method.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answers?(diagnostic)
      return passed?(diagnostic) if diagnostic.id == "Ruby::BlockTypeMismatch"

      type, name = REFUSED.match(diagnostic.message)&.captures if diagnostic.id == "Ruby::NoMethod"
      return false unless type && name
      return true if type == "::Builder::XmlMarkup" && xml_tag?(diagnostic, name)

      members = Diagnosis.members(Diagnosis.saved(type))
      members.any? { any?(_1, name) } && members.all? { any?(_1, name) || sides(_1).any? { |owner, singleton| has?(owner, name, singleton) } }
    end

    private

    # Builder::XmlMarkup inherits from BasicObject. A call like xml.to_s or
    # xml.raise writes a tag too, usually by mistake. Keep the ordinary names
    # of Object and Kernel fixed so a gem loaded by the checker cannot add one.
    OBJECT_NAMES = %w[
      Array Complex Float Hash Integer Pathname Rational String cdata comment declare instruct tag target text abort at_exit autoload autoload_relative binding caller caller_locations catch class clone
      define_singleton_method display dup enum_for eval exec exit extend fail fork format freeze gets global_variables hash initialize initialize_clone
      initialize_copy initialize_dup inspect instance_eval instance_exec instance_variable_get instance_variable_set instance_variables
      instance_variables_to_inspect itself lambda load local_variables loop method method_missing methods object_id open p pp print printf private_methods
      proc protected_methods public_method public_methods public_send putc puts raise rand readline readlines remove_instance_variable require require_relative
      select send set_trace_func singleton_class singleton_method singleton_method_added singleton_method_removed singleton_method_undefined singleton_methods
      sleep spawn sprintf srand syscall system tap test then throw to_enum to_s trace_var trap untrace_var warn yield_self
    ].freeze #: Array[String]

    # Only a direct call with attributes or a block. A text argument and a
    # block together raise. A local counts as attributes only immediately
    # after its assignment from a hash in the same list of statements.
    #: (Diagnostic, String) -> bool
    def xml_tag?(diagnostic, name)
      return false unless name.match?(/\A[A-Za-z]\w*\z/) && !OBJECT_NAMES.include?(name)

      text = @text.call(diagnostic.path) or return false
      nodes = Trees.nodes(Trees.parse(text).value)
      call = nodes.find do |node|
        next false unless node.is_a?(Prism::CallNode) && node.name.to_s == name && node.receiver

        place = node.message_loc
        place && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
      end
      return false unless call.is_a?(Prism::CallNode)
      # Builder yields itself. Destructuring it calls to_ary, which writes
      # another tag and returns a String. Ruby then raises a TypeError.
      block = call.block
      return false if block && (!block.is_a?(Prism::BlockNode) || block.parameters)

      args = call.arguments&.arguments || []
      return !call.block.nil? if args.empty?
      return false unless args.size == 1

      value = args.first
      return true if value.is_a?(Prism::HashNode) || value.is_a?(Prism::KeywordHashNode)
      return false unless value.is_a?(Prism::LocalVariableReadNode) && !call.block

      nodes.any? do |node|
        node.is_a?(Prism::StatementsNode) && node.body.each_cons(2).any? do |before, after|
          after.equal?(call) && before.is_a?(Prism::LocalVariableWriteNode) && before.name == value.name && before.value.is_a?(Prism::HashNode)
        end
      end
    end

    # `rows.map(&:total)`, where each class takes the name and none has a
    # method of it: one that does was refused for what it takes.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def passed?(diagnostic)
      type = PASSED.match(diagnostic.message)&.[](1) or return false
      return false unless Diagnosis.balanced?(type) && !type.include?(", ")

      name = symbol(Trees.parse(@text.call(diagnostic.path) || "").value, [diagnostic.line, diagnostic.column]) or return false
      Diagnosis.members(Diagnosis.saved(type)).all? { |member| any?(member, name) && sides(member).none? { |owner, singleton| has?(owner, name, singleton) } }
    end

    # The name in the `&:name` at the place.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, [Integer, Integer]) -> String?
    def symbol(node, at)
      if node.is_a?(Prism::BlockArgumentNode)
        symbol = node.expression
        places = [node, symbol].compact.map { [_1.location.start_line, _1.location.start_character_column] }
        return symbol.unescaped if symbol.is_a?(Prism::SymbolNode) && places.include?(at)
      end
      node.compact_child_nodes.lazy.filter_map { symbol(_1, at) }.first
    end

    # Whether a member of a type takes the name.
    # @rbs member: String
    # @rbs name: String
    #: (String, String) -> bool
    def any?(member, name)
      sides(member).any? do |owner, singleton|
        takes?(owner, singleton) || OPERATED.include?(owner) || (singleton && states?(owner, name)) || (!singleton && ((name.end_with?("=") && SETTINGS.include?(owner)) || (name.end_with?("?") && INQUIRERS.include?(owner)) || (SESSION.include?(name) && integration?(owner))))
      end
    end

    # Whether the class is a migration, and the name a statement of the
    # adapter that a migration runs.
    # @rbs name: String
    # @rbs statement: String
    #: (String, String) -> bool
    def states?(name, statement)
      migration?(name) && (@facts.expansions&.fetch(STATEMENTS, nil) || []).any? { _1.value?(statement) }
    end

    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def migration?(name, seen = [])
      found = @facts.namespace(name)
      above = found ? [found.superclass] : (read && @written[name] || []).map { |outline| outline.superclass&.path || nil } #: Array[String?]
      above.compact.any? { |one| one.match?(MIGRATION) || (!seen.include?(name) && migration?(one.delete_prefix("::"), seen + [name])) }
    end

    # Whether the class is an integration test, or descends from one.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def integration?(name, seen = [])
      name == INTEGRATION || (!seen.include?(name) && !!side(name)&.supers&.any? { integration?(_1, seen + [name]) })
    end

    # The classes a member of a type names, each with whether the value is
    # the class itself.
    # @rbs member: String
    #: (String) -> Array[[String, bool]]
    def sides(member)
      member.delete_prefix("(").delete_suffix(")").split(" & ").filter_map do |part|
        name = part[/\Asingleton\(::([\w:]+)\)?\z/, 1]
        if name then [name, true]
        elsif part.match?(/\A::[\w:]+\z/) then [part.delete_prefix("::"), false]
        end
      end
    end

    # Whether the class or one of its ancestors that the app writes has a
    # method of the name, or the model a column or an association.
    # @rbs name: String
    # @rbs method: String
    # @rbs singleton: bool
    # @rbs seen: Array[[String, bool]]
    #: (String, String, bool, ?Array[[String, bool]]) -> bool
    def has?(name, method, singleton, seen = [])
      return false if seen.include?([name, singleton])

      model = @facts.model(name) unless singleton
      return true if model && (model.aliases.key?(method) || [*model.attributes, *model.virtual_attributes, *model.associations].any? { _1.name == method })

      side = side(name) or return false
      here = [name, singleton] #: [String, bool]
      seen += [here]
      return true if (singleton ? side.own : side.methods).include?(method)

      side.supers.any? { has?(_1, method, singleton, seen) } || (singleton ? side.extends : side.includes).any? { has?(_1, method, false, seen) }
    end

    # Whether the class or one of its ancestors takes any name.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs seen: Array[[String, bool]]
    #: (String, bool, ?Array[[String, bool]]) -> bool
    def takes?(name, singleton, seen = [])
      return false if seen.include?([name, singleton])
      return true if !singleton && (DELEGATORS.include?(name) || BUILDERS.include?(name))

      side = side(name) or return false
      return true if seen.empty? && !singleton && @facts.model(name).nil? && hashed?(name) && has?(name, "attributes", false)

      here = [name, singleton] #: [String, bool]
      seen += [here]
      return true if singleton ? side.singleton : side.instance
      return true if side.supers.any? { takes?(_1, singleton, seen) }

      (singleton ? side.extends : side.includes).any? { takes?(_1, false, seen) }
    end

    # @rbs name: String
    #: (String) -> Side?
    def side(name)
      found = @facts.namespace(name)
      return read[name] unless found

      model = @facts.model(name)
      own = found.defined_methods + (model ? [] : found.generated_methods)
      unknown = model ? model.untyped.any? { _1.subject.start_with?("#{DELEGATES} ") } : false
      Side.new(supers: [found.superclass].compact, includes: found.includes + found.prepends, extends: found.extends, instance: unknown || own.any? { _1.name == MISSING && !_1.singleton },
               singleton: own.any? { _1.name == MISSING && _1.singleton }, hashed: hashed(found.includes), **names(own))
    end

    # @rbs includes: Array[String]
    #: (Array[String]) -> bool
    def hashed(includes) = HASHED.any? { includes.include?(_1) } && !includes.include?(DECLARED)

    # Whether Active Model's method_missing is the class's, by its own
    # mixins or by those of a class above it.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def hashed?(name, seen = [])
      side = side(name)
      return false if side.nil? || seen.include?(name)

      side.hashed || side.supers.any? { hashed?(_1, seen + [name]) }
    end

    # The names of the methods, those of the objects and those of the class.
    # @rbs methods: Array[Facts::Method]
    #: (Array[Facts::Method]) -> { methods: Array[String], own: Array[String] }
    def names(methods)
      own, objects = methods.partition(&:singleton)
      { methods: objects.map(&:name), own: own.map(&:name) }
    end

    # The classes that the facts do not hold, by name.
    #: () -> Hash[String, Side]
    def read
      @read ||= @outlines.call.then do |outlines|
        @written = outlines.group_by(&:name)
        outlines.to_h do |outline|
          own = outline.defined_methods.select { _1.name == MISSING }
          includes = mixed(outline, outline.includes).compact
          [outline.name, Side.new(supers: [above(outline)].compact, includes: includes, extends: mixed(outline, outline.extends).compact,
                                  instance: own.any? { !_1.singleton } || outline.ran.any? { _1.start_with?("#{DELEGATES} ", "#{DELEGATES}(") }, singleton: own.any?(&:singleton),
                                  hashed: hashed(includes), **names(outline.defined_methods))]
        end
      end
    end

    # What the superclass means, written outside the class.
    # @rbs outline: Outline::Namespace
    #: (Outline::Namespace) -> String?
    def above(outline)
      written = outline.superclass or return
      meant(written, written.nesting.first(1).flat_map { ancestors(_1) })
    end

    # What the mixins mean, written in the class, where a constant of the
    # class above it or of another mixin goes before one at the top level. A
    # module that is included first can hold a constant of its own name, which
    # an extend of that name then means.
    # @rbs outline: Outline::Namespace
    # @rbs mixins: Array[Outline::Reference]
    #: (Outline::Namespace, Array[Outline::Reference]) -> Array[String?]
    def mixed(outline, mixins)
      superclass = above(outline)
      inherited = superclass ? [superclass, *ancestors(superclass)] : [] #: Array[String?]
      inherited = [nil] if superclass.nil? && outline.superclass
      mixins.map do |one|
        others = outline.includes.reject { _1.equal?(one) }.flat_map do |each|
          mixin = meant(each, inherited)
          mixin ? [mixin, *ancestors(mixin)] : [nil] #: Array[String?]
        end
        meant(one, others + inherited)
      end
    end

    # The classes and modules above one that the text or the facts hold,
    # nearest first, nil in the place of one that is not known. A question
    # that comes back to a class while its own ancestors are being read has
    # no answer here, which is nil as well.
    # @rbs name: String
    #: (String) -> Array[String?]
    def ancestors(name)
      return @above.fetch(name) if @above.key?(name)

      @above[name] = [nil]
      found = @facts.namespace(name)
      direct = found ? [*found.prepends, *found.includes, found.superclass].compact : written_above(name)
      @above[name] = direct.flat_map { |each| each ? [each, *ancestors(each)] : [nil] }
    end

    # @rbs name: String
    #: (String) -> Array[String?]
    def written_above(name)
      (@written[name] || []).flat_map do |outline|
        includes = mixed(outline, outline.includes)
        outline.superclass ? [*includes, above(outline)] : includes
      end
    end

    # What a reference means. Ruby looks for its first name in the nesting it
    # is written in, then in the ancestors of the innermost class, then at
    # the top level, and for each further name in what the one before it
    # means. It takes the first that is there when the line runs, and the
    # text does not say which were, so a name that two of these places hold
    # has no answer here, and neither has one that no known place holds.
    # @rbs reference: Outline::Reference
    # @rbs ancestors: Array[String?]
    #: (Outline::Reference, Array[String?]) -> String?
    def meant(reference, ancestors)
      first, *rest = reference.path.delete_prefix("::").split("::")
      found = reference.path.start_with?("::") ? only([""], first.to_s) : only(["", *reference.nesting, *ancestors], first.to_s)
      rest.each { |name| found = only([found, *ancestors(found)], name) if found }
      found
    end

    # The one class or module of the name on the owners ("" is the top
    # level), nil where there is none or more than one, where the name is a
    # constant that holds a value, and where an owner that is not known, or a
    # class of a library above one, may have the name as well.
    # @rbs owners: Array[String?]
    # @rbs name: String
    #: (Array[String?], String) -> String?
    def only(owners, name)
      found = owners.compact.uniq
      return if found.size < owners.uniq.size
      return if found.any? { |owner| [*(@written[owner] || []), @facts.namespace(owner)].compact.any? { _1.constants.include?(name) } }
      return if inner?(name) && found.any? { |owner| !owner.empty? && !@written.key?(owner) && @facts.namespace(owner).nil? && !declared.include?("#{owner}::#{name}") }

      held = found.map { |owner| owner.empty? ? name : "#{owner}::#{name}" }.select { known?(_1) || declared.include?(_1) }
      held.first if held.one?
    end

    # The names the signatures and the facts give what is outside the app.
    #: () -> Set[String]
    def declared = @names ||= @declared.call

    # Whether something outside the app holds a class or a module of the
    # name, which a class of a library may pass on to one below it.
    # @rbs name: String
    #: (String) -> bool
    def inner?(name)
      (@inner ||= declared.filter_map { _1.rpartition("::").last if _1.include?("::") }.to_set).include?(name)
    end

    # @rbs name: String
    #: (String) -> bool
    def known?(name) = @written.key?(name) || LIBRARY.any? { _1 == name || _1.start_with?("#{name}::") } || !@facts.namespace(name).nil? || !@facts.model(name).nil?
  end
end
