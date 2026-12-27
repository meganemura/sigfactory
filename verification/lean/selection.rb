# frozen_string_literal: true

# One bridge for tests and coverage. Only return counts after Lean has
# checked the same observations, rounds and parsed files that we count.
require "sigfactory"
require "tmpdir"
require "open3"
require "json"

module VerifiedGeneration
  extend self
  C = Sigfactory::Contracts
  F = Sigfactory::Facts

  # Bound the depth of each literal that Lean elaborates. Keep duplicates
  # and order, including the last fallback arm. Every guard still reads
  # the entire list. Each fragment has its own elaboration budget.
  def list_definition(name, type, terms)
    chunks = terms.each_slice(256).to_a
    return "def #{name} : List #{type} := [#{terms.join(",")}]\n" if chunks.size <= 1

    names = chunks.each_index.map { "#{name}Chunk#{_1}" }
    text = chunks.zip(names).map { |part, id| "def #{id} : List #{type} := [#{part.join(",")}]\n" }.join
    text + "def #{name} : List #{type} := [#{names.join(",")}].flatten\n"
  end

  # A lookup table, whose rows Lean elaborates in bounded parts too.
  def table_definition(name, type, hash)
    list_definition(name, type, hash.map { |key, value| "(#{key.to_json}, #{value.to_json})" })
  end

  # One flat literal of a big app's keys passes Lean's recursion limit, and
  # so does a flatten of its parts written in place: each part is a
  # definition of its own, and the checks name the list.
  def keys_definition(name, keys) = list_definition(name, "String", keys.map(&:to_json))

  class Observed < Sigfactory::Signatures::Writer
    attr_reader :members, :rounds, :result

    # The Writer keeps rows of its own under @answers.
    def answers = @observed_answers

    def initialize(facts, declarations, outlines, contracts, written: {}, calls: nil)
      @writes = written
      @observed_calls = calls
      @inputs = [facts, declarations, outlines]
      @given = contracts
      super
    end

    attr_reader :given

    # The files a run writes without the named contracts, for the
    # per-method report's attribution (VerifiedMethods.attribute).
    def files_without(removed)
      ids = removed.map(&:object_id)
      Sigfactory::Signatures.of(*@inputs, @given.reject { ids.include?(_1.object_id) }, written: @writes, calls: @observed_calls)
    end

    def observed_facts = @inputs.first
    def observed_namespace(owner) = namespace_of(owner)

    # Use the column and association inputs after late changes, before
    # registry overloads are assembled. Keep @inputs raw for fresh replays.
    def model_for(owner) = @facts.model(owner)

    def made_for_model?(owner, singleton) = model_made?(owner, singleton)

    def baseline = Sigfactory::Signatures.of(*@inputs, [], written: @writes, calls: @observed_calls)

    def contracted(standing, answers)
      @standing_rows = standing
      @contract_of = standing.flat_map { |stood| stood.contract.typed.map { [_1.object_id, stood.contract] } }.to_h
      @decisions = {}
      @members = standing.flat_map { _1.contract.typed }
      @observed_answers = answers || []
      @rounds = []
      types = super
      @decisions.freeze
      # The Writer adds the view of a helper spec to what it gets here. No
      # contract gives that type, so it is no part of what is compared.
      @result = types.dup
      types
    end

    def withheld(stood, member, method, answer, answers = nil)
      decision = super
      unless @decisions.frozen?
        # The Writer may ask about the member as it fits the app's method,
        # which is an object of its own. The decision is that of the row.
        row = stood.contract.typed.find { _1.equal?(member) || Sigfactory::Signatures.fitted(_1, method.parameters) == member }
        @decisions[[stood.object_id, (row || member).object_id]] = decision.nil?
      end
      decision
    end

    # The Ruby verdicts are comparison targets only. The checker receives
    # the matched bodies, methods and writes independently of those verdicts.
    def candidates
      known = C.names(members).select { known?(_1) || model_made?(_1, false) }
      standing_checks = []
      decisions = []
      input = @standing_rows.flat_map do |stood|
        contract = stood.contract
        # The standing verdict used the bodies of the place that can see
        # the method. A boot body of unloaded is not that answer: the test
        # helper loads the adapter, and a patch is seen only in the child.
        bodies = premise_bodies(contract)
        premises = contract.premises.filter_map do |p|
          body = bodies[[p.gem, p.path, p.key]]
          next if (p.where_loaded && %w[unloaded missing].include?(body&.state)) || (p.where_written && body&.state == "unwritten")
          "⟨#{option(body&.state)}, #{option(body&.digest)}, #{p.bodies.to_json}⟩"
        end
        premises << "⟨none, none, []⟩" if contract.withdrawn
        standing_checks << "#guard ([#{premises.join(",")}] : List Candidates.Premise).all Candidates.stands == #{stood.stands?}"
        contract.typed.map do |member|
          decisions << @decisions.fetch([stood.object_id, member.object_id], false)
          candidate(member, premises, contract.premises)
        end
      end
      <<~LEAN
        #{VerifiedGeneration.keys_definition("writtenVariables", @written.keys)}
        def contextData : Candidates.Context := ⟨writtenVariables, #{known.to_json}⟩
        #{VerifiedGeneration.list_definition("candidates", "Candidates.Row", input)}
        #{VerifiedGeneration.list_definition("expectedEligibility", "Bool", decisions.map(&:to_json))}
        #{standing_checks.join("\n")}
        #guard candidates.map (Candidates.eligible contextData) == expectedEligibility
        #guard Candidates.checks contextData candidates graph initial
        #guard !Candidates.checks contextData candidates graph ("extra" :: initial)
        #guard initial.isEmpty || !Candidates.checks contextData candidates graph (initial.drop 1)
        #guard initial.isEmpty || !Candidates.checks contextData candidates { graph with signature := fun _ => "" } initial
      LEAN
    end

    # The contract whose typed list holds the member, for the per-method report.
    def contract_of(member) = @contract_of.fetch(member.object_id)

    # Same partition Signatures uses for standing. The Lean premise has to
    # read the body that verdict read, or a contract that stands is refused
    # for a body the boot never loaded.
    def premise_bodies(contract)
      libraries = @facts.test_libraries || []
      custom = contract.answered.any? { _1.on_include || _1.answered_by.start_with?("RSpec::Matchers::DSL#") }
      rows = if custom
               libraries.flat_map(&:group_bodies)
             elsif @facts.check_tests && contract.typed.one? && contract.typed.all? { |member| libraries.flat_map(&:patch_methods).any? { _1.owner == member.owner && _1.name == member.name } }
               libraries.flat_map(&:patch_bodies)
             else
               @facts.bodies || []
             end
      rows.to_h { [[_1.gem, _1.path, _1.key], _1] }
    end

    def option(value) = value.nil? ? "none" : "some #{value.to_json}"

    def candidate(member, premises, originals)
      a = answers.find { _1.owner == member.owner && _1.name == member.name && !Sigfactory::Facts::RUNS.include?(_1.defined_as) }
      defined_by = member.defined_by
      # Outside the formal model: what an alias is another name of, and a
      # def that this version of the gem writes out where another makes it
      # in a loop. Lean reads each as a def of the member's own file.
      if a && a.state == "defined" && (member.alias_of || (a.defined_as == "def" && defined_by && member.by.include?(member.method_name)))
        a = a.with(gem: member.gem, path: member.path, defined_as: "def", defined_by: nil)
        defined_by = nil
      end
      answer = if a
                 "some ⟨#{a.state.to_json}, #{[a.gem, a.path, a.reads, a.defined_as, a.defined_by].map { option(_1) }.join(", ")}⟩"
               else
                 "none"
               end
      parameters = if member.answered_by
                     base = member.owner.delete_suffix("::<<self")
                     (a&.parameters || []) if model_made?(base, base != member.owner) || (base == member.owner ? expanded_owner?(base) || inherits_in_core?(base) : controller_helpers?(base))
                   else
                     contracted_method(member.owner, member.name)&.parameters
                   end
      shape = Sigfactory::Signatures.parameters(parameters) if parameters
      # Outside the formal model: a method with fewer optional keywords gets
      # the type without them, and Lean reads that member.
      member = Sigfactory::Signatures.fitted(member, parameters) if parameters
      # Availability includes lookup checks outside the formal model.
      shape = nil if member.answered_by && a&.ahead&.any? { _1.kind == "class" }
      shape = nil if displaced_call(member, answers, originals)
      shape = nil if replaced_core(member, answers, originals) || misnamed(member, answers)
      # A type parameter of the owner under another name is no class that
      # Lean is given.
      shape = nil if undeclared_parameter(member)
      # Something may extend the relation, or it is of a class the type
      # does not name, so the file leaves the name untyped. That refusal is
      # outside the formal model, the same way a displaced lookup is: the
      # observed shape is missing, and Lean then treats the row as
      # ineligible.
      shape = nil if extended_relation_member(member)
      # So is the refusal of a read whose scope may group or select.
      shape = nil if scope_refusal(member)
      # And of a method another body answers on one object.
      shape = nil if @written.key?(member.method_name)
      # Each name that the writer reads for another method ahead of it: a
      # row can name a method of Ruby's own (core) and not be closed.
      calls = member.closed || member.answered_by ? member.calls : []
      names = [*(member.name if member.closed), *(calls + member.core).map { _1.split("#", 2).last }, *("new" if member.closed && member.makes.any?)]
      shape = nil if names.any? { @written.key?(Sigfactory::Signatures.call_key(member, _1)) }
      # And of a method whose value a row gives on, or that loads its content.
      shape = nil if member.kept_names.any? { @written.key?("def #{_1}") || late(member.owner, false, _1) }
      shape = nil if member.calls.include?(Sigfactory::Signatures::CONTENT_READER) && @written.key?(Sigfactory::Signatures::CONTENT_LOADER)
      # And of a variable that the bodies read beside the one Lean is given.
      shape = nil if member.variables.any? { @written.key?(_1) }
      shape = nil if member.makes.any? { made_elsewhere(_1, answers) }
      fields = [member.method_name.to_json, member.type.to_json, "[#{premises.join(",")}]",
                member.gem.to_json, member.path.to_json, option(member.reads), option(member.reaches),
                member.writers.to_json, option(member.generator), option(defined_by),
                member.compiled.any?.to_json, member.shape.to_json, option(shape), C.names([member]).to_json, answer, member.partial.to_json]
      "⟨#{fields.join(", ")}⟩"
    end

    def obstruction(answer, type, types)
      # The writer only deletes from one table, so its size tells the
      # rounds apart, and compare refuses a type that changed. Comparing
      # the tables at each answer took minutes on a large app.
      @rounds << types.dup if @rounds.last&.size != types.size
      super
    end

    # What stands ahead of the answer where a checked call can reach it.
    def reached(answer) = reached_ahead(answer)

    # answer is the method whose type the entry stands ahead of, and
    # initial the types of the first round, which never change.
    def entry(ahead, answer, initial)
      name = ahead.name
      method = answer.name
      return ".other" unless name

      # The object of a class below that has a type of its own for the call.
      if ahead.kind == "singleton" && known?(name) && !own_singleton_method?(name, method) && !answers_class?(name, answer.owner)
        key = ["#{name}::<<self", method]
        if initial.key?(key)
          within = narrower?(name, initial.fetch(key), initial.fetch([answer.owner, method], ""))
          return ".narrowerClass #{key.join("#").to_json} #{within}"
        end
      end
      case ahead.kind
      when "singleton" then ".namedClass #{known?(name)} #{own_singleton_method?(name, method)}"
      when "class" then ".namedClass #{known?(name)} #{instance_method?(name, method)}"
      when "module" then ".namedModule #{[name, method].join("#").to_json}"
      else ".other"
      end
    end
  end

  # Read every generated file, preserving duplicate definitions and the
  # order of overloads. No matching against the expected type happens here.
  # where, when given, receives the file and line of each key's first definition.
  def definitions(files, keys, where = nil, layout: nil)
    found = {}
    visit = lambda do |decl, parent, file|
      next unless decl.respond_to?(:members)

      owner = (decl.name.absolute? ? "" : parent) + decl.name.to_s.delete_prefix("::")
      if layout
        case decl
        when RBS::AST::Declarations::Class
          decl.members.grep(RBS::AST::Members::Include).each do |inc|
            next unless inc.name.absolute? && inc.args.empty?
            (layout[:includes][owner] ||= []) << inc.name.to_s.delete_prefix("::")
          end
        when RBS::AST::Declarations::Interface
          layout[:interfaces] << owner if decl.type_params.empty?
        end
      end
      decl.members.each do |member|
        unless member.is_a?(RBS::AST::Members::MethodDefinition)
          visit.call(member, "#{owner}::", file)
          next
        end
        kinds = member.kind == :singleton_instance ? [:instance, :singleton] : [member.kind]
        kinds.each do |kind|
          key = "#{owner}#{'::<<self' if kind == :singleton}##{member.name}"
          next if keys && !keys.include?(key)

          types = member.overloads.map { _1.method_type.to_s }
          types << "..." if member.overloading?
          (found[key] ||= []) << types
          where[key] ||= "#{file}:#{member.location&.start_line}" if where
        end
      end
    end
    files.each do |file, text|
      RBS::Parser.parse_signature(text).last.each { visit.call(_1, "", file) }
    end
    found
  end

  def table(hash)
    "[" + hash.map { |k, v| "(#{k.to_json}, #{v.to_json})" }.join(",\n") + "]"
  end

  SIMPLE_RULES = { "increment" => "increment", "decrement" => "decrement",
                   "toggle" => "toggle", "toggle!" => "toggleBang",
                   "increment!" => "incrementBang", "decrement!" => "decrementBang" }.freeze
  ASSIGNMENTS = { "assign_attributes" => "assign", "update" => "update", "update!" => "updateBang" }.freeze

  # Supply individual writer types, never the assembled keyword or record arms.
  def write_types(attributes)
    types = attributes.to_h do |attribute|
      type = attribute.writes || "untyped"
      type = "(#{type})?" if attribute.null && type != "untyped"
      [attribute.name, RBS::Parser.parse_type(type, require_eof: true).to_s]
    end
    types if types.size == attributes.size
  end

  def assignment_inputs(writer, model)
    types = write_types(model.attributes + model.virtual_attributes) or return

    associations = model.associations.to_h do |association|
      target = "::#{association.model}"
      type = if !association.model
               "untyped"
             elsif association.collection
               "#{target}::ActiveRecord_Associations_CollectionProxy | #{target}::ActiveRecord_Relation | " \
                 "#{target}::ActiveRecord_AssociationRelation | ::Array[#{target}]"
             else
               "#{target}?"
             end
      [association.name, type]
    end
    return unless associations.size == model.associations.size
    return unless associations.keys.all? { _1.match?(/\A[A-Za-z_]\w*\z/) }

    public_names = model.generated_methods.select { _1.visibility == "public" }.map(&:name)
    public_names.concat(model.accessors.map { "#{_1}=" })
    public_names.concat(writer.observed_namespace(model.name).defined_methods.filter_map do |method|
      method.name if !method.singleton && method.visibility == "public"
    end)
    setters = public_names.filter_map { _1[/\A([A-Za-z_]\w*)=\z/, 1] }
    # The writers take a request's parameters as Signatures#permitted_parameters
    # gives them, where a signature declares the class.
    permitted = writer.known?(Sigfactory::Signatures::PARAMETERS)
    # A writer that the booted class answers with a method of another's than
    # Rails, or that the app's own files define, takes what that method takes.
    reopened = model.replaced.keys + writer.observed_namespace(model.name).defined_methods.reject(&:singleton).map(&:name)
    reopened = reopened.filter_map { _1[/\A(\w+)=\z/, 1] }.uniq
    "⟨#{table(types)}, #{table(associations)}, #{setters.to_json}, #{permitted}, #{reopened.to_json}⟩"
  end

  def registry_kind(writer, model, name)
    return SIMPLE_RULES[name] if SIMPLE_RULES.key?(name)
    if %w[update_column update_columns].include?(name)
      major, minor = writer.observed_facts.rails.split(".").map(&:to_i)
      touch = major > 8 || (major == 8 && minor >= 1)
      return "updateColumn #{touch}" if name == "update_column"

      # Only stored columns supply write types. Lean resolves aliases
      # and the Rails touch override before constructing all arms.
      # This write casts no Date for a column whose reader gives a time with
      # a zone.
      stored = model.attributes.map { _1.reads == "::ActiveSupport::TimeWithZone" ? _1.with(writes: (_1.writes.split(" | ") - ["::Date"]).join(" | ")) : _1 }
      types = write_types(stored) or return
      return "updateColumns #{table(types)} #{touch}"
    end
    write = ASSIGNMENTS[name] or return
    # Where another method than Rails' own hands the attributes on, the
    # writer gives one open arm, which this rule does not describe.
    return if %w[assign_attributes _assign_attributes _assign_attribute].any? { model.takers.key?(_1) }

    inputs = assignment_inputs(writer, model) or return
    "assignment .#{write} #{inputs}"
  end

  # Supply raw facts in their original order. The Lean model performs
  # alias selection, builds the union and chooses the complete overload list.
  def registry_entries(writer, keys)
    members = writer.members.group_by(&:method_name)
    keys.filter_map do |key|
      owner, name = key.split("#", 2)
      next unless members.fetch(key).all? { _1.registry == name }
      model = writer.model_for(owner) or next
      kind = registry_kind(writer, model, name) or next
      columns = model.attributes.map(&:name)
      virtuals = model.virtual_attributes.map(&:name)
      aliases = model.aliases.to_h
      next unless (columns + virtuals + aliases.keys).all? { _1.match?(/\A[a-z_][A-Za-z0-9_]*\z/) }
      next unless owner.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)

      facts = "⟨#{owner.to_json}, #{columns.to_json}, #{virtuals.to_json}, #{table(aliases)}⟩"
      [key, "⟨#{facts}, .#{kind}⟩"]
    end.to_h
  end

  def emission(writer, initial, states, mutations)
    keys = states.first
    declared = initial.keys.filter_map do |owner, name|
      base = owner.delete_suffix("::<<self")
      [owner, name].join("#") if writer.declared.member?(base, base == owner ? :instance : :singleton, name)
    end
    parsed = initial.values.uniq.to_h do |type|
      text = "class Sample\n  def sample: #{type}\nend"
      [type, definitions({ sample: text }, ["Sample#sample"]).fetch("Sample#sample").fetch(0)]
    end
    files = writer.files
    where = {}
    layout = { includes: {}, interfaces: [] }
    all = definitions(files, nil, where, layout: layout)
    written = all.slice(*keys)
    registry = writer.members.select(&:registry).map(&:method_name)
    scope = states.last - declared
    # Preserve physical definitions for the denominator. Only the existing
    # contract checks see a logical view of routed instance methods.
    # Route even when a duplicate direct definition appears: checkOn must
    # reject the ambiguity instead of silently falling back to direct output.
    interfaces = keys.select { all.key?(_1.sub("#", "::_Record#")) && (scope.include?(_1) || !written.key?(_1)) }
    routes = (scope & interfaces).to_h do |key|
      owner = key.split("#", 2).first
      raise "Not a model instance method: #{key}" unless writer.model_for(owner)
      [key, key.sub("#", "::_Record#")]
    end
    routes.each { |key, physical| written[key] = all.fetch(physical) }
    direct = keys - registry - (interfaces - routes.keys)
    covered = scope & direct
    missing = covered - written.keys
    raise "Missing direct method #{missing.size}: #{missing.sort.take(8).join(", ")}" unless missing.empty?

    result_keys = (scope & registry).sort
    shapes = registry_entries(writer, result_keys)
    covered |= shapes.keys
    report = {
      expanded_rows: writer.members.size, initial: keys.size, withdrawn: (keys - states.last).size,
      survivors: states.last.size, declared: (states.last & declared).size,
      contract_methods: ratio(covered, scope), generated_methods: ratio(covered, all.keys),
      verified: covered.sort, registry: (scope & registry).sort - shapes.keys,
      record_interface: ((scope & interfaces) - registry - covered).sort,
      record_routes: routes
    }
    report[:registry_results] = result_keys
    report[:registry_shapes] = shapes.keys
    inputs = initial.filter_map { |key, type| type if result_keys.include?(key.join("#")) }
    signatures = parsed.slice(*inputs).values + written.slice(*result_keys).values
    results = signatures.flatten.uniq.reject { _1 == "..." }.to_h do |signature|
      [signature, RBS::Parser.parse_method_type(signature, require_eof: true).type.return_type.to_s]
    end
    lost = keys - states.last
    fallback = definitions(writer.baseline, lost)
    # On a class Active Record makes for a model, the writer spells out a
    # name that a contract answers and loses, so that no library signature
    # answers it instead. A run with no contract at all does not know the
    # name, so its text is no baseline there.
    (lost & writer.members.select(&:answered_by).map(&:method_name)).each do |key|
      owner = key.split("#", 2).first
      base = owner.delete_suffix("::<<self")
      fallback[key] = [["(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped"]] if writer.made_for_model?(base, base != owner)
    end
    negative = mutations.map.with_index do |change, index|
      changed = files.transform_values(&change)
      raise "Mutation did not apply" if files == changed
      altered = definitions(changed, keys)
      output = "{ evidence with written := readDefs (firsts #{table(altered)}) }"
      guard = "#guard !Emission.checks graph #{output} initial survivors"
      # Removing the survivor from both sides must still fail against
      # the original candidates and dependencies.
      if index.zero?
        guard += "\n#guard !Emission.checks graph #{output} initial (survivors.erase \"Fourth#path\")"
      end
      guard
    end
    route_rows = routes.keys.map do |key|
      owner, name = key.split("#", 2)
      "⟨#{owner.to_json}, #{name.to_json}⟩"
    end
    owners = routes.keys.map { _1.split("#", 2).first }.uniq
    source = <<~LEAN
      #{keys_definition("initial", keys)}
      #{keys_definition("survivors", states.last)}
      def readDefs (table : Std.HashMap String (List Emission.Overloads)) (k : String) := table[k]?.getD []
      #{table_definition("parsed", "(String × Emission.Overloads)", parsed)}
      #{list_definition("writtenMethods", "(String × List Emission.Overloads)", written.map { |k, v| "(#{k.to_json}, #{v.to_json})" })}
      #{keys_definition("declaredKeys", declared)}
      #{table_definition("fallbackMethods", "(String × List Emission.Overloads)", fallback)}
      -- A table a definition of its own holds is built once.
      def parsedTable := firsts parsed
      def writtenTable := firsts writtenMethods
      def fallbackTable := firsts fallbackMethods
      def evidence : Emission.Evidence where
        parse t := parsedTable[t]?.getD []
        declared := declaredKeys
        written := readDefs writtenTable
        fallback := readDefs fallbackTable
      #{table_definition("rawMethods", "(String × List Emission.Overloads)", all.slice(*routes.keys, *routes.values))}
      def rawTable := firsts rawMethods
      def recordLayout : RecordEmission.Layout where
        includes k := (#{table(layout[:includes].slice(*owners))} : List (String × Keys)).lookup k |>.getD []
        interfaces := #{layout[:interfaces].select { _1.end_with?("::_Record") }.to_json}
        raw := readDefs rawTable
      #{list_definition("recordRoutes", "RecordEmission.Route", route_rows)}
      #{keys_definition("logicalKeys", routes.keys)}
      #{keys_definition("physicalKeys", routes.values)}
      #guard recordRoutes.map RecordEmission.logical == logicalKeys
      #guard recordRoutes.map RecordEmission.physical == physicalKeys
      #guard RecordEmission.checkOn recordLayout evidence recordRoutes
      #{list_definition("direct", "String", direct.map(&:to_json))}
      #guard Emission.checkOn graph evidence initial survivors direct
      #{keys_definition("registryScope", result_keys)}
      #guard EmissionScope.complete survivors evidence.declared direct registryScope
      #{table_definition("resultTypes", "(String × String)", results)}
      def resultTable := firsts resultTypes
      def resultOf : RegistryResults.ResultOf := fun sig => resultTable[sig]?
      #guard RegistryResults.checkOn graph evidence resultOf registryScope
      #{list_definition("registryEntries", "RegistryShape.Entry", shapes.values)}
      #{keys_definition("shapeKeys", shapes.keys)}
      #guard registryEntries.map RegistryShape.key == shapeKeys
      #guard RegistryShape.checkAll evidence survivors registryScope registryEntries
      #{keys_definition("verifiedKeys", report.fetch(:verified))}
      #guard EmissionScope.agrees (EmissionScope.verifiedKeys survivors evidence.declared direct (registryEntries.map RegistryShape.key)) verifiedKeys
      #{negative.join("\n")}
    LEAN
    detail = { initial: keys, survivors: states.last, declared:, all:, where:, direct:, registry:, interfaces:,
               scope:, covered:, record_routes: routes, registry_shapes: shapes.keys, registry_results: result_keys, base: definitions(writer.baseline, nil) }
    [source, report, detail]
  end

  def ratio(verified, population)
    { verified: verified.size, total: population.size,
      percent: population.empty? ? nil : (100.0 * verified.size / population.size).round(2) }
  end

  # detail: true also returns what the per-method report reads, after the
  # same Lean check, so it never describes a run the check refused.
  def compare(writer, mutations: [], detail: false)
    initial = writer.rounds.first || writer.result
    keys = writer.members.group_by(&:method_name)
    raise "Ambiguous key" unless keys.size == writer.members.map { [_1.owner, _1.name] }.uniq.size
    raise "Changed type" unless initial.slice(*writer.result.keys) == writer.result
    # The last member that a module answers, by its class and that module.
    answered = {}
    writer.members.each { answered[[_1.owner, "#{_1.answered_by}##{_1.name}"]] = _1.method_name if _1.answered_by }
    # A member with a thousand methods to read passes Lean's recursion limit
    # by its own row, so such a list is a definition of its own.
    lists = []
    long = ->(list) { list.size <= 256 ? list.to_json : "rowKeys#{(lists << list).size - 1}" }
    rows = keys.map do |key, members|
      owner, name = members.first.owner, members.first.name
      deps = members.flat_map do |member|
        # A method that the app answered for on the class it is called on
        # needs no type of its own (Contracts.withdrawn).
        member.by.reject { Sigfactory::Contracts.asked_there?(member, _1) }.map do |dep|
          keys.key?(dep) ? dep : answered.fetch([member.owner, dep], dep)
        end
      end
      entries = writer.answers.select { _1.owner == owner && _1.name == name }.flat_map do |answer|
        writer.reached(answer).map { writer.entry(_1, answer, initial) }
      end
      "(#{key.to_json}, #{long.(deps)}, [#{entries.join(",")}], #{initial.fetch([owner, name], "").to_json})"
    end
    states = (writer.rounds + [writer.result]).map { |table| table.keys.map { _1.join("#") } }
    checks = states.each_cons(2).with_index.map do |_, index|
      "#guard round graph state#{index} == state#{index + 1}"
    end
    output, report, seen = emission(writer, initial, states, mutations)
    source = <<~LEAN
      open Withdrawal
      #{lists.each_with_index.map { |list, index| keys_definition("rowKeys#{index}", list) }.join}
      #{list_definition("rows", "(String × Keys × List Ahead × String)", rows)}
      -- What List.lookup gives: the first row of a key.
      def firsts {α : Type} (rows : List (String × α)) : Std.HashMap String α :=
        rows.foldr (fun row table => table.insert row.1 row.2) ∅
      def rowTable := firsts rows
      def graph : Graph where
        members := rows.map Prod.fst
        byKey k := rowTable[k]?.map Prod.fst |>.getD []
        ahead k := rowTable[k]?.map (·.2.1) |>.getD []
        signature k := rowTable[k]?.map (·.2.2) |>.getD ""
      #{states.each_with_index.map { |state, index| keys_definition("state#{index}", state) }.join}
      #{checks.join("\n")}
      #guard accepts graph state0 state#{states.size - 1}
      #{output}
      #{writer.candidates}
    LEAN
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Check.lean")
      names = %w[Withdrawal Emission Candidates RegistryResults EmissionScope RegistryShape RegistryToggle
                 RegistryColumn RegistryAssignments RegistryColumnValues RegistryArguments RecordEmission]
      models = names.map { File.read(File.join(__dir__, "#{_1}.lean")) }
      File.write(file, models.join("\n").gsub(/^import (#{names.join("|")})$/, "") + "\n" + source)
      log, status = Open3.capture2e("lean", file)
      unless status.success?
        lines = File.readlines(file)
        failures = log.scan(/Check\.lean:(\d+):\d+: error[^\n]*/).flatten.map do |number|
          line = lines.fetch(number.to_i - 1, "")
          label = line[/^\s*(?:#guard |def )!?([A-Za-z.]+)/, 1] || "input"
          "#{number}/#{label}"
        end
        kind = log[/maximum recursion depth|deterministic timeout|out of memory|stack overflow|guard expression|type mismatch/i] || "other"
        raise "Lean #{kind}: #{failures.uniq.take(12).join(", ")}\n" + log.lines.first(30).join
      end
    end
    detail ? [report, seen] : report
  end
end
