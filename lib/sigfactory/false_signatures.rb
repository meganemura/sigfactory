# frozen_string_literal: true
# rbs_inline: enabled

require_relative "facts"

module Sigfactory
  # Where the app's own signature files say something the booted app
  # denies. What those files declare wins over what sigfactory writes, so
  # Steep checks every caller against it, and Steep compares a signature
  # with a def in the checked source only, by its arity. Pure: what the
  # signatures claim and what the app answers in, the findings out. It
  # knows neither RBS's parser nor Rails. Exact or silent: where the app
  # cannot say, it reports nothing.
  module FalseSignatures
    # Where a claim is written: a signature file by its path from the app
    # root, and the line and the column, from 0, where the claim starts.
    Place = Data.define(
      :path, #: String
      :line, #: Integer
      :column #: Integer
    )

    # The calls one overload allows: the positional arguments it requires
    # before and after its optional ones, how many optional ones, whether
    # it takes any number more, and its keywords. text is the parameters as
    # the signature writes them, and at is where the overload starts.
    Shape = Data.define(
      :required, #: Integer
      :optional, #: Integer
      :rest, #: bool
      :trailing, #: Integer
      :required_keywords, #: Array[String]
      :optional_keywords, #: Array[String]
      :keyword_rest, #: bool
      :text, #: String
      :at #: Place
    )

    # What the app's own signature files claim, by kind: each class and
    # module declaration; each superclass and module mixed in, by the
    # absolute name RBS gives it; and each constant and method declared.
    # unsaid are the methods of a library's class that the checked code calls
    # and no signature declares (UnsaidMethods): the app is asked about them
    # too, and nothing is claimed of them.
    Claims = Data.define(
      :namespaces, #: Array[Claims::Namespace]
      :relations, #: Array[Claims::Relation]
      :constants, #: Array[Claims::Constant]
      :methods, #: Array[Claims::Method]
      :unsaid #: Array[Claims::Method]
    )

    class Claims
      # A declaration of a class or module: kind is "class" or "module".
      Namespace = Data.define(
        :name, #: String
        :kind, #: String
        :at #: Place
      )

      # A superclass or a module the owner mixes in: how is "superclass",
      # "include", "extend", or "prepend". name is nil when the written
      # name means nothing that can be held against the app: it resolves
      # to no class or module declared by its own name.
      Relation = Data.define(
        :owner, #: String
        :how, #: String
        :name, #: String?
        :at #: Place
      )

      # What sigfactory asks the booted app about one class or module: the
      # instance methods, singleton methods, and constants claimed of it,
      # and whether its ancestors are wanted, for a module it mixes in.
      Asked = Data.define(
        :instance, #: Array[String]
        :singleton, #: Array[String]
        :constants, #: Array[String]
        :ancestors #: bool
      )

      # A top-level constant's owner is Object.
      Constant = Data.define(
        :owner, #: String
        :name, #: String
        :at #: Place
      )

      # A method, an attribute's reader or writer, or an alias. visibility
      # is "public" or "private", or nil where the signature does not say,
      # as for an alias, which is as visible as what it names. shapes are
      # the overloads with their parameters written: `(?)` allows any call
      # and claims nothing about the parameters.
      Method = Data.define(
        :owner, #: String
        :name, #: String
        :singleton, #: bool
        :visibility, #: String?
        :shapes, #: Array[Shape]
        :at #: Place
      )

      # What sigfactory asks the booted app about, by class or module: every
      # class or module the claims name, the methods and constants claimed
      # of each, sorted, and its ancestors when it mixes a module in. Each
      # is asked for the methods of a module the claims mix into it too,
      # since the app may hold no such module (Comparison#stands?).
      #: () -> Hash[String, Asked]
      def request
        named = [
          *namespaces.map { [_1.name, nil, nil] }, *relations.map { [_1.owner, _1.how == "superclass" ? nil : :ancestors, nil] },
          *mixins.map { [_1.name.to_s, nil, nil] }, *mixed_in.map { |method, _| [method.owner, method.singleton ? :singleton : :instance, method.name] },
          *constants.map { [_1.owner, :constants, _1.name] }, *(methods + unsaid).map { [_1.owner, _1.singleton ? :singleton : :instance, _1.name] },
          *unsaid.map { [_1.owner, :ancestors, nil] }
        ] #: Array[[String, Symbol?, String?]]
        named.group_by(&:first).sort.to_h do |owner, found|
          names = ->(kind) { found.filter_map { |_, of, name| name if of == kind }.uniq.sort } #: ^(Symbol) -> Array[String]
          [owner, Asked.new(instance: names.call(:instance), singleton: names.call(:singleton), constants: names.call(:constants),
                            ancestors: found.any? { _2 == :ancestors })]
        end
      end

      # The answers to the request alone: what a read of the app with this
      # request would give, when the answers answer all of it.
      # @rbs answers: Array[Facts::Answer]
      #: (Array[Facts::Answer]) -> Array[Facts::Answer]
      def kept(answers)
        asked = request
        answers.filter_map do |answer|
          names = asked[answer.name] or next
          answer.with(instance_methods: answer.instance_methods.slice(*names.instance),
                      singleton_methods: answer.singleton_methods.slice(*names.singleton),
                      constants: answer.constants.slice(*names.constants),
                      ancestors: names.ancestors ? answer.ancestors : nil,
                      singleton_ancestors: names.ancestors ? answer.singleton_ancestors : nil)
        end
      end

      # The first claim, by its place, that names something the answers
      # do not answer, as the name it names and its place; nil when they
      # answer every one.
      # @rbs answers: Array[Facts::Answer]
      #: (Array[Facts::Answer]) -> [String, Place]?
      def unanswered(answers)
        by_name = answers.to_h { [_1.name, _1] }
        named = [
          *namespaces.map { [_1.name, _1.at, by_name.key?(_1.name)] },
          *relations.map { |relation| [relation.owner, relation.at, by_name[relation.owner]&.then { relation.how == "superclass" || !_1.ancestors.nil? }] },
          *mixins.map { [_1.name.to_s, _1.at, by_name.key?(_1.name.to_s)] },
          *constants.map { ["#{_1.owner}::#{_1.name}", _1.at, by_name[_1.owner]&.constants&.key?(_1.name)] },
          *(methods + unsaid + mixed_in.map(&:first)).map do |method|
            replies = by_name[method.owner]&.then { method.singleton ? _1.singleton_methods : _1.instance_methods }
            ["#{method.owner}#{method.singleton ? "." : "#"}#{method.name}", method.at, replies&.key?(method.name)]
          end
        ] #: Array[[String, Place, bool?]]
        name, at, = named.reject(&:last).min_by { |_, place| [place.path, place.line, place.column] }
        name && at ? [name, at] : nil
      end

      # The modules mixed in, by each relation that names one.
      #: () -> Array[Relation]
      def mixins = relations.reject { _1.how == "superclass" || _1.name.nil? }

      # Each instance method claimed of a module that a claim mixes in, as a
      # method of the class or module it is mixed into, with the name of the
      # module that claims it. A module in between hands on what it holds.
      #: () -> Array[[Method, String]]
      def mixed_in
        claimed = methods.reject(&:singleton).group_by(&:owner)
        into = mixins.group_by { _1.name.to_s }
        claimed.flat_map do |name, held|
          holders(name, into).flat_map do |owner, singleton|
            held.map { |method| [method.with(owner: owner, singleton: singleton), name] } #: Array[[Method, String]]
          end
        end
      end

      private

      # Each class or module the one named is mixed into, itself or through
      # another module, and whether its own object answers the methods.
      # @rbs name: String
      # @rbs into: Hash[String, Array[Relation]]
      # @rbs seen: Array[String]
      #: (String, Hash[String, Array[Relation]], ?Array[String]) -> Array[[String, bool]]
      def holders(name, into, seen = [name])
        found = [] #: Array[[String, bool]]
        into.fetch(name, []).each do |relation|
          extended = relation.how == "extend"
          found << [relation.owner, extended]
          found.concat(holders(relation.owner, into, [*seen, relation.owner])) unless extended || seen.include?(relation.owner)
        end
        found.uniq
      end
    end

    # The diagnostic id of every finding, so a shelf counts them apart from
    # what Steep says.
    ID = "Sigfactory::FalseSignature" #: String

    # One claim the app denies: where the signature writes it, and what
    # the signature says against what the app says.
    Finding = Data.define(
      :at, #: Place
      :message #: String
    )

    # Each claim the answers deny, in the order the signature files write
    # them. outlined names the classes and modules an Outline defines: the
    # app is booted without that code, so it cannot answer about them or
    # about anything nested in them.
    # @rbs claims: Claims
    # @rbs answers: Array[Facts::Answer]
    # @rbs outlined: Array[String]
    #: (Claims, Array[Facts::Answer], Array[String]) -> Array[Finding]
    def self.of(claims, answers, outlined) = Comparison.new(claims, answers, outlined).findings

    # One comparison of the claims with the answers.
    class Comparison
      # @rbs @claims: Claims
      # @rbs @answers: Hash[String, Facts::Answer]
      # @rbs @outlined: Array[String]
      # @rbs @gone: Array[String]
      # @rbs @standing: Hash[String, bool]
      # @rbs @given: Hash[String, Array[Claims::Method]]
      # @rbs @mixins: Array[Claims::Relation]
      # @rbs @named_apart: Set[String]

      # @rbs claims: Claims
      # @rbs answers: Array[Facts::Answer]
      # @rbs outlined: Array[String]
      def initialize(claims, answers, outlined) #: void
        @claims = claims
        @answers = answers.to_h { [_1.name, _1] } #: Hash[String, Facts::Answer]
        @outlined = outlined
        # One finding says that a class or module is missing; what the
        # signatures say of its members would only repeat it, and what they
        # say of one that cannot be loaded the app cannot answer.
        @gone = claims.namespaces.map(&:name).uniq.select { %w[missing unloadable].include?(@answers[_1]&.kind) } #: Array[String]
        @standing = {} #: Hash[String, bool]
        @given = claims.mixed_in.group_by(&:last).transform_values { |found| found.map(&:first) } #: Hash[String, Array[Claims::Method]]
        @mixins = claims.mixins
        # The ones that are more than what they mix in: a class, or one
        # that declares a constant, something nested, or a method of its
        # own object, which only its own name reaches.
        @named_apart = [*claims.namespaces.reject { _1.kind == "module" }.map(&:name), *claims.constants.map(&:owner), *claims.methods.select(&:singleton).map(&:owner),
                        *claims.namespaces.flat_map { |space| Comparison.around(space.name) }].to_set #: Set[String]
      end

      # The names a name is nested in.
      # @rbs name: String
      #: (String) -> Array[String]
      def self.around(name)
        parts = name.split("::")
        (1...parts.size).map { parts.take(_1).join("::") }
      end

      #: () -> Array[Finding]
      def findings
        found = [*namespaces, *relations, *constants, *methods, *standing_methods]
        found.each_with_index.sort_by { |finding, index| [finding.at.path, finding.at.line, finding.at.column, index] }.map(&:first)
      end

      private

      # A class or module the app does not define is said once, where it
      # is first declared, and not again for a class or module nested in
      # one already said to be missing.
      #: () -> Array[Finding]
      def namespaces
        @claims.namespaces.group_by(&:name).filter_map do |name, declared|
          answer = @answers[name]
          next if answer.nil? || outlined?(name)

          first = declared.min_by { at(_1.at) } or next
          case answer.kind
          when "missing"
            next if @gone.any? { _1 != name && within?(name, _1) } || stands?(name)

            Finding.new(at: first.at, message: "The signature declares #{first.kind} #{name}, but the app defines no class or module #{name}#{lacking(name)}")
          when "class", "module"
            wrong = declared.select { _1.kind != answer.kind }.min_by { at(_1.at) } or next
            Finding.new(at: wrong.at, message: "The signature declares #{name} as a #{wrong.kind}, but the app's #{name} is a #{answer.kind}")
          end
        end
      end

      # A superclass is compared with the nearest named one, since a
      # signature cannot name an anonymous class such as the one
      # Data.define makes. A mixin is looked for among the ancestors of the
      # side it is mixed into, wherever it sits there, so a module prepended
      # where the signature says included is not reported. No class of the
      # app's can mix in a module that the app does not define: where the
      # app's own signatures declare it, that is said of the module, and
      # where a library's do, as one does to give every model its class
      # methods, it is that library's way to write them.
      #: () -> Array[Finding]
      def relations
        @claims.relations.filter_map do |relation|
          name = relation.name
          owner = relation.owner
          answer = @answers[owner]
          next if name.nil? || answer.nil? || hidden?(owner) || outlined?(name)

          if relation.how == "superclass"
            actual = answer.superclass
            next unless answer.kind == "class" && actual && actual != name

            Finding.new(at: relation.at, message: "The signature declares class #{owner} < #{name}, but the app's #{owner} inherits from #{actual}")
          else
            ancestors = relation.how == "extend" ? answer.singleton_ancestors : answer.ancestors
            next if ancestors.nil? || ancestors.include?(name) || @answers[name]&.kind == "missing"

            Finding.new(at: relation.at, message: "The signature says #{owner} #{relation.how}s #{name}, but the app's #{owner} does not #{relation.how} #{name}")
          end
        end
      end

      # What keeps a module that the app does not define from standing for
      # methods of the class it is mixed into: the first of them that a
      # class of the app's does not have, and how many more.
      # @rbs name: String
      #: (String) -> String
      def lacking(name)
        lost = @given.fetch(name, []).select { !@gone.include?(_1.owner) && answered(_1).nil? }
        first = lost.first or return ""
        more = " and #{lost.size - 1} more" if lost.size > 1
        ", and #{first.owner} has no #{first.singleton ? "singleton" : "instance"} method #{first.name}#{more}"
      end

      # Whether a module that the app does not define is a name of the
      # signatures alone, as a tool writes one to hold the methods it gives
      # a class: every class and module it is mixed into is the app's, and
      # answers every method it declares. No code can name such a module,
      # and what it says of the class is true. One mixed into another, or
      # that mixes another in, stands or falls with it.
      # @rbs name: String
      #: (String) -> bool
      def stands?(name)
        return @standing.fetch(name) if @standing.key?(name)

        group = together(name)
        inside = @claims.relations.select { group.include?(_1.owner) }
        into = @mixins.select { group.include?(_1.name.to_s) && !group.include?(_1.owner) }
        modules = inside.filter_map(&:name) - group
        given = group.flat_map { @given.fetch(_1, []) }.reject { group.include?(_1.owner) }
        stands = group.all? { |each| @answers[each]&.kind == "missing" && !@named_apart.include?(each) } &&
                 inside.none? { _1.name.nil? || _1.how == "extend" } && !into.empty? && into.all? { holds?(_1, modules) } &&
                 # One that holds nothing says nothing the app could confirm.
                 !(given.empty? && modules.empty?) && given.none? { answered(_1).nil? }
        group.each { @standing[_1] = stands }
        stands
      end

      # The module and the ones the app does not define that it is mixed
      # into or mixes in, and theirs.
      # @rbs name: String
      #: (String) -> Array[String]
      def together(name)
        group = [name]
        group.each do |each|
          near = @mixins.filter_map { |relation| relation.name if relation.owner == each } + @mixins.filter_map { |relation| relation.owner if relation.name == each }
          group.concat((near & @gone) - group)
        end
        group
      end

      # Whether the class or module that a signature mixes a module into is
      # the app's, and mixes in every module of the app's that one does.
      # @rbs relation: Claims::Relation
      # @rbs modules: Array[String]
      #: (Claims::Relation, Array[String]) -> bool
      def holds?(relation, modules)
        answer = @answers[relation.owner]
        return false if answer.nil? || hidden?(relation.owner) || !%w[class module].include?(answer.kind)

        ancestors = relation.how == "extend" ? answer.singleton_ancestors : answer.ancestors
        (modules - (ancestors || [])).empty?
      end

      # The method of the app's that the claim speaks of, nil where the app
      # shows none.
      # @rbs method: Claims::Method
      #: (Claims::Method) -> Facts::Method?
      def answered(method)
        answer = @answers[method.owner] or return nil
        reply = (method.singleton ? answer.singleton_methods : answer.instance_methods)[method.name]
        reply.is_a?(Facts::Method) ? reply : nil
      end

      # What the modules of the signatures alone say of the methods of the
      # classes they are mixed into, where the class's own declaration does
      # not say it.
      #: () -> Array[Finding]
      def standing_methods
        written = @claims.methods.to_set { [_1.owner, _1.name, _1.singleton] }
        @given.select { |name, _| stands?(name) }.each_value.to_a.flatten.flat_map do |method|
          next [] if hidden?(method.owner) || written.include?([method.owner, method.name, method.singleton])

          reply = answered(method) or next []
          [visibility(method, reply), *parameters(method, reply)].compact
        end
      end

      # A constant of a class or module that no signature declares, and
      # that the app does not define, is missing with its owner.
      #: () -> Array[Finding]
      def constants
        @claims.constants.filter_map do |constant|
          answer = @answers[constant.owner]
          next if answer.nil? || hidden?(constant.owner)

          spelled = constant.owner == "Object" ? constant.name : "#{constant.owner}::#{constant.name}"
          missing = answer.kind == "missing" || (%w[class module].include?(answer.kind) && answer.constants[constant.name] == false)
          next unless missing

          Finding.new(at: constant.at, message: "The signature declares the constant #{spelled}, but the app does not define #{spelled}")
        end
      end

      #: () -> Array[Finding]
      def methods
        @claims.methods.flat_map do |method|
          answer = @answers[method.owner]
          next [] if answer.nil? || hidden?(method.owner) || !%w[class module].include?(answer.kind)

          replies = method.singleton ? answer.singleton_methods : answer.instance_methods
          next [] unless replies.key?(method.name)

          reply = replies[method.name]
          next [missing(method, answer)].compact if reply.nil?
          # "below": a class or module below defines it.
          next [] unless reply.is_a?(Facts::Method)

          [visibility(method, reply), *parameters(method, reply)].compact
        end
      end

      # A method the app does not have is not reported where the app could
      # still answer the call: through method_missing on that side, or by a
      # class or module below that defines it, which Reflect answers as
      # "below". A module's instance method is not reported either when
      # nothing in the app includes the module, descends from it, or is
      # extended with it: its methods can come from whatever includes it,
      # and nothing does here to say.
      # @rbs method: Claims::Method
      # @rbs answer: Facts::Answer
      #: (Claims::Method, Facts::Answer) -> Finding?
      def missing(method, answer)
        return nil if method.singleton ? answer.singleton_method_missing : answer.method_missing
        return nil if !method.singleton && answer.kind == "module" && !answer.descendants

        side = method.singleton ? "singleton" : "instance"
        Finding.new(at: method.at, message: "The signature declares #{spelled(method)}, but the app's #{method.owner} has no #{side} method #{method.name}")
      end

      # RBS has no protected, so a signature that says private of a
      # protected method says the closest it can.
      # @rbs method: Claims::Method
      # @rbs reply: Facts::Method
      #: (Claims::Method, Facts::Method) -> Finding?
      def visibility(method, reply)
        claimed = method.visibility or return nil
        return nil unless claimed == "public" ? reply.visibility != "public" : reply.visibility == "public"

        Finding.new(at: method.at, message: "The signature declares #{spelled(method)} #{claimed}, but the app's #{spelled(method)} is #{reply.visibility}")
      end

      # One finding for each overload that allows a call the method does
      # not take, at the overload.
      # @rbs method: Claims::Method
      # @rbs reply: Facts::Method
      #: (Claims::Method, Facts::Method) -> Array[Finding]
      def parameters(method, reply)
        method.shapes.filter_map do |shape|
          refusals = FalseSignatures.refusals(shape, reply.parameters)
          next if refusals.empty?

          Finding.new(at: shape.at, message: "The signature lets #{spelled(method)} take #{shape.text}, but the app's #{spelled(method)} #{listed(refusals)}")
        end
      end

      # Whether the claims about the class or module say nothing the app
      # can be held to: it, or one it is nested in, is defined by code the
      # app is booted without, or is already said to be missing.
      # @rbs owner: String
      #: (String) -> bool
      def hidden?(owner) = outlined?(owner) || @gone.any? { within?(owner, _1) }

      # @rbs name: String
      #: (String) -> bool
      def outlined?(name) = @outlined.any? { within?(name, _1) }

      # Whether the name is the outer name or nested in it.
      # @rbs name: String
      # @rbs outer: String
      #: (String, String) -> bool
      def within?(name, outer) = name == outer || name.start_with?("#{outer}::")

      # @rbs place: Place
      #: (Place) -> [String, Integer, Integer]
      def at(place) = [place.path, place.line, place.column]

      # @rbs method: Claims::Method
      #: (Claims::Method) -> String
      def spelled(method) = "#{method.owner}#{method.singleton ? "." : "#"}#{method.name}"

      # @rbs items: Array[String]
      #: (Array[String]) -> String
      def listed(items)
        return items.join(" and ") if items.size < 3

        "#{items[0...-1].to_a.join(", ")}, and #{items.last}"
      end
    end

    # What a method with these parameters, as Method#parameters gives
    # them, does not take of the calls the overload allows, each said as
    # what the method does, such as "takes at most 1 positional argument".
    # Empty when it takes every one. It reads the two shapes only, so a
    # method that takes whatever it is given, such as a C method of arity
    # -1 or one that forwards with `...`, takes every call. Blocks are not
    # compared.
    # @rbs shape: Shape
    # @rbs parameters: Array[Facts::Parameter]
    #: (Shape, Array[Facts::Parameter]) -> Array[String]
    def self.refusals(shape, parameters)
      kinds = parameters.map(&:kind)
      required = kinds.count("req")
      most = required + kinds.count("opt")
      keyreq = parameters.filter_map { _1.name if _1.kind == "keyreq" }
      key = parameters.filter_map { _1.name if _1.kind == "key" }
      keyrest = kinds.include?("keyrest")
      keywords = keyrest || !keyreq.empty? || !key.empty?
      written = shape.required_keywords + shape.optional_keywords
      passes = !written.empty? || shape.keyword_rest
      # Ruby hands the keywords of a call to a method that takes none as one
      # more positional argument, a Hash, unless the method says **nil.
      hashed = passes && !keywords && !kinds.include?("nokey")
      least = shape.required + shape.trailing + (hashed && !shape.required_keywords.empty? ? 1 : 0)
      allowed = shape.required + shape.trailing + shape.optional + (hashed ? 1 : 0)

      refusals = [] #: Array[String]
      refusals << "needs #{positionals(required)}" if least < required
      if !kinds.include?("rest") && (shape.rest || allowed > most)
        refusals << (most.zero? ? "takes no positional arguments" : "takes at most #{positionals(most)}")
      end
      refusals << "takes no keywords" if passes && kinds.include?("nokey")
      return refusals unless keywords

      unless keyrest
        (written - keyreq - key).each { refusals << "takes no keyword #{_1}" }
        refusals << "takes no other keywords" if shape.keyword_rest
      end
      (keyreq - shape.required_keywords).each { refusals << "requires the keyword #{_1}" }
      refusals
    end

    # @rbs count: Integer
    #: (Integer) -> String
    def self.positionals(count)
      "#{count} positional argument#{count == 1 ? "" : "s"}"
    end
  end
end
