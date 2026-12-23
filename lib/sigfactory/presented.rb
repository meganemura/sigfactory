# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "query_names"

module Sigfactory
  # What a refused `present x, with: Entity` in a Grape API means. The
  # signatures give `present` an overload for each entity, and overloads
  # cannot say "pass where the entity is not known", so a refusal counts
  # only where the text of the call names one entity and hides no argument
  # in a splat. A refusal that counts is said in the entity's words.
  #
  # It is pure: diagnostics, a text, and the facts in, diagnostics out. It
  # knows Prism and nothing of Steep or files.
  module Presented
    # The refusals that can come from the overloads of present.
    IDS = %w[Ruby::ArgumentTypeMismatch Ruby::UnresolvedOverloading Ruby::UnexpectedKeywordArgument Ruby::UnexpectedPositionalArgument Ruby::InsufficientPositionalArguments].freeze #: Array[String]

    # The types of an endpoint: Grape's own, and those of its helpers.
    ENDPOINT = /\A::(?:Grape::Endpoint|Sigfactory::(?:AnyEndpoint|Endpoints::\w+))\z/ #: Regexp

    # What the refusal of a value inside an argument of present names, such
    # as that of the block in `present orders.map { ... }, with: E`.
    EXPECTED = "::Sigfactory::Entities::_" #: String

    # The diagnostics of one file, without the refusals of present that do
    # not count. made gives the names a query of the app may give a record
    # that its table does not have; it is asked only for a refusal that
    # stands on such a name, since it reads the app's texts.
    # @rbs found: Array[[Diagnostic, (Call | Read)?]]
    # @rbs text: String
    # @rbs entities: Hash[String, Array[Facts::EntityRead]]
    # @rbs facts: Facts
    # @rbs made: ^() -> Set[String]
    #: (Array[[Diagnostic, (Call | Read)?]], String, Hash[String, Array[Facts::EntityRead]], Facts, ^() -> Set[String]) -> Array[[Diagnostic, (Call | Read)?]]
    def self.of(found, text, entities, facts, made)
      return found if entities.empty? || !text.include?("present")

      calls = calls(text)
      found.filter_map do |diagnostic, call|
        place = [diagnostic.line, diagnostic.column]
        if diagnostic.message.include?(EXPECTED) && !(call.is_a?(Call) && call.method == "present")
          around = calls.select { |at, present| (at <=> place) != 1 && (place <=> present.last) != 1 }.max_by(&:first)
          names = around&.last&.names
          type = diagnostic.message[/ have type `([^`]+)`/, 1]
        elsif IDS.include?(diagnostic.id) && call.is_a?(Call) && call.method == "present" && ENDPOINT.match?(receiver(diagnostic, call))
          names = calls[place]&.names
          type = call.arguments.reject(&:keyword).last&.type
        else
          next [diagnostic, call]
        end

        # The nearest constant of the name is the one Ruby takes, an entity
        # or not.
        entity = names&.find { entities.key?(_1) || facts.namespace(_1) }
        next unless entity && entities.key?(entity)

        said = said(diagnostic, type || "untyped", entity, entities, facts, made)
        said && [said, nil]
      end
    end

    # What a refused call was made on. scarp gives a written `self` as
    # itself, and says its type in the refusal alone.
    # @rbs diagnostic: Diagnostic
    # @rbs call: Call
    #: (Diagnostic, Call) -> String
    def self.receiver(diagnostic, call)
      call.receiver == "self" ? diagnostic.message[/ of type `([^`]+)`/, 1].to_s : call.receiver
    end

    # A call of present: the names its `with:` constant may have, nearest
    # first, or nil where the text does not settle the entity or the
    # arguments, and where the call ends.
    Present = Data.define(
      :names, #: Array[String]?
      :last #: [Integer, Integer]
    )

    # The calls of present in a text by where each starts.
    # @rbs text: String
    #: (String) -> Hash[[Integer, Integer], Present]
    def self.calls(text)
      parsed = Prism.parse(text)
      found = {} #: Hash[[Integer, Integer], Present]
      nesting = [] #: Array[String]
      within = [] #: Array[[Prism::Node, Array[String]]]
      within << [parsed.value, nesting]
      within.each do |node, around|
        around = [[*around.first, node.constant_path.slice].join("::"), *around] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        if node.is_a?(Prism::CallNode) && node.name == :present && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          with = with(node)
          names = with && [*around.map { "#{_1}::#{with}" }, with].map { _1.delete_prefix("::") }
          # The checker counts a column in characters, and Prism in bytes.
          at = node.location
          found[[at.start_line, at.start_character_column]] = Present.new(names: names, last: [at.end_line, at.end_character_column])
        end
        node.compact_child_nodes.each { within << [_1, around] }
      end
      found
    end

    # The constant a call names its entity with, unless a splat may hold
    # another argument.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def self.with(call)
      arguments = call.arguments&.arguments || []
      keywords = arguments.last
      return if arguments.any?(Prism::SplatNode) || !keywords.is_a?(Prism::KeywordHashNode) || keywords.elements.any?(Prism::AssocSplatNode)

      pair = keywords.elements.find { |each| each.is_a?(Prism::AssocNode) && (key = each.key).is_a?(Prism::SymbolNode) && key.unescaped == "with" }
      value = pair.value if pair.is_a?(Prism::AssocNode)
      value.slice if value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode)
    end

    # The refusal in the entity's words: the names a model does not answer,
    # where the facts show them, else the names the entity reads. It is nil
    # where the object, or one inside it, may answer a name that its class
    # does not show.
    # @rbs diagnostic: Diagnostic
    # @rbs type: String
    # @rbs entity: String
    # @rbs entities: Hash[String, Array[Facts::EntityRead]]
    # @rbs facts: Facts
    # @rbs made: ^() -> Set[String]
    #: (Diagnostic, String, String, Hash[String, Array[Facts::EntityRead]], Facts, ^() -> Set[String]) -> Diagnostic?
    def self.said(diagnostic, type, entity, entities, facts, made)
      reads = entities.fetch(entity)
      objects = objects(type) - %w[nil untyped]
      answering = facts.endpoints&.answering || []
      return if objects.any? { answering.include?(_1.delete_prefix("::")) }

      models = objects.filter_map { Diagnosis.receiver_of(_1, facts)&.first }.uniq
      # Nothing here says what a method of another object gives an entity
      # under `using:`.
      return if models.empty? && reads.any? { |read| (using = read.using) && entities.key?(using) }
      return if objects.empty? && reads.any? { !_1.record && made?(_1.name, made) }

      steps = models.flat_map { steps(entity, _1, entities, facts) }
      return if steps.any? { answering.include?(_1.model.name) }

      hidden = steps.any?(&:open)
      steps.each do |step|
        lacked = step.reads.reject { answers?(step.model, _1, facts) }.map(&:name)
        missing = lacked.reject { made?(_1, made) }
        hidden ||= lacked.any?
        which = step.by ? "`#{entity}` presents `#{step.by}` with `#{step.entity}`, which" : "`#{entity}`"
        return diagnostic.with(message: "#{which} exposes #{listed(missing)}, but `#{step.model.name}` has no such method", model: step.model.name, kind: "entity", name: missing.first) if missing.any?

        other = documented_otherwise(step.model, step.reads, facts) or next
        name, documented, gives = other
        return diagnostic.with(message: "#{which} documents `#{name}` as `#{documented}`, but `#{step.model.name}##{name}` gives `#{Diagnosis.plain(gives)}`", model: step.model.name, kind: "entity", name: name)
      end
      return if hidden

      said = objects.empty? ? "this object" : "`#{Diagnosis.plain(type)}`"
      diagnostic.with(message: "`#{entity}` cannot present #{said}: it reads #{listed(reads.map { described(_1) })}, and one of them is missing or gives another type", model: models.first&.name, kind: "entity")
    end

    # The types of the objects a value holds, through unions and lists.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.objects(type)
      Diagnosis.members(type).flat_map { |member| (inner = member[/\A::Array\[(.+)\]\z/, 1]) ? objects(inner) : [member] }.uniq
    end

    # Whether a query may give a record the name.
    # @rbs name: String
    # @rbs made: ^() -> Set[String]
    #: (String, ^() -> Set[String]) -> bool
    def self.made?(name, made) = made.call.any? { _1 == name || (_1.include?(QueryNames::ANY) && File.fnmatch?(_1, name)) }

    # One entity that a call presents a model with: the call's own, or, by
    # the name of an association, the one its `using:` names. It is open where a method of the
    # model gives a value to another entity, since the facts hold no type of
    # it.
    Step = Data.define(
      :entity, #: String
      :model, #: Facts::Model
      :reads, #: Array[Facts::EntityRead]
      :by, #: String?
      :open #: bool
    )

    # The entities a call reaches, with the model each is given, as far as
    # associations tell.
    # @rbs entity: String
    # @rbs model: Facts::Model
    # @rbs entities: Hash[String, Array[Facts::EntityRead]]
    # @rbs facts: Facts
    #: (String, Facts::Model, Hash[String, Array[Facts::EntityRead]], Facts) -> Array[Step]
    def self.steps(entity, model, entities, facts)
      step = lambda do |name, given, by|
        reads = entities.fetch(name)
        named = given.associations.filter_map { _1.name if _1.model }
        Step.new(entity: name, model: given, reads: reads, by: by, open: reads.any? { |read| (using = read.using) && entities.key?(using) && !named.include?(read.name) })
      end #: ^(String, Facts::Model, String?) -> Step
      steps = [step.call(entity, model, nil)] #: Array[Step]
      steps.each do |from|
        from.reads.each do |read|
          using = read.using
          target = from.model.associations.find { _1.name == read.name }&.model if using && entities.key?(using)
          held = facts.model(target) if target
          next unless using && held && steps.none? { _1.entity == using && _1.model.name == held.name }

          steps << step.call(using, held, [from.by, read.name].compact.join("."))
        end
      end
      steps
    end

    # Whether a record of the model may answer the name, as far as the facts
    # tell. A name it does not find may come from a library, so the callers
    # ask it only of a call that the checker refused.
    # @rbs model: Facts::Model
    # @rbs read: Facts::EntityRead
    # @rbs facts: Facts
    #: (Facts::Model, Facts::EntityRead, Facts) -> bool
    def self.answers?(model, read, facts)
      return true if read.record

      named = (model.attributes + model.virtual_attributes + model.associations + model.generated_methods).map(&:name) + model.aliases.keys + model.accessors
      return true if named.include?(read.name)

      spaces = facts.namespaces.to_h { [_1.name, _1] }
      seen = Set[] #: Set[String]
      names = [model.name]
      while (name = names.shift)
        next unless seen.add?(name) && (space = spaces[name])
        return true if (space.defined_methods + space.generated_methods).any? { !_1.singleton && _1.name == read.name }

        names.concat([space.superclass, *space.includes, *space.prepends].compact)
      end
      false
    end

    # The first column whose documented type is another than the one it
    # reads: its name, the documented type, and the read one. A method of
    # the app's own over the column may give yet another.
    # @rbs model: Facts::Model
    # @rbs reads: Array[Facts::EntityRead]
    # @rbs facts: Facts
    #: (Facts::Model, Array[Facts::EntityRead], Facts) -> [String, String, String]?
    def self.documented_otherwise(model, reads, facts)
      own = (facts.namespace(model.name)&.defined_methods || []).reject(&:singleton).map(&:name)
      reads.each do |read|
        type = read.type
        gives = (model.attributes + model.virtual_attributes).find { _1.name == read.name }&.reads
        next if type.nil? || gives.nil? || gives == "untyped" || own.include?(read.name)

        allowed = Signatures.documented(type) or next
        return [read.name, type, gives] if (Diagnosis.members(gives).map { _1.delete_prefix("::") } - allowed - ["nil"]).any?
      end
      nil
    end

    # @rbs read: Facts::EntityRead
    #: (Facts::EntityRead) -> String
    def self.described(read) = read.type ? "#{read.name} (#{read.type})" : read.name

    # @rbs names: Array[String]
    #: (Array[String]) -> String
    def self.listed(names) = names.map { "`#{_1}`" }.join(", ")
  end
end
