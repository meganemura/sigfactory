# frozen_string_literal: true

# Observe the real Writer without changing its decisions. The initial
# candidates are checked from expanded rows before withdrawal and emission.
require_relative "../../test/test_helper"
require "hegel"

class SelectionTest < Minitest::Test
  include Hegel::Syntax::Methods
  C = Sigfactory::Contracts
  F = Sigfactory::Facts

  class Observed < Sigfactory::Signatures::Writer
    attr_reader :members, :answers, :rounds, :result

    def initialize(facts, declarations, outlines, contracts, written: {})
      @writes = written
      @inputs = [facts, declarations, outlines]
      super
    end

    def baseline = Sigfactory::Signatures.of(*@inputs, [], written: @writes)

    def contracted(standing, answers)
      @standing_rows = standing
      @decisions = {}
      @members = standing.flat_map { _1.contract.typed }
      @answers = answers || []
      @rounds = []
      @result = super
      @decisions.freeze
      @result
    end

    def withheld(stood, member, method, answer, answers = nil)
      decision = super
      @decisions[[stood.object_id, member.object_id]] = decision.nil? unless @decisions.frozen?
      decision
    end

    # The Ruby verdicts are comparison targets only. The checker receives
    # the matched bodies, methods and writes independently of those verdicts.
    def candidates
      bodies = (@facts.bodies || []).to_h { [[_1.gem, _1.path, _1.key], _1] }
      known = C.names(members).select { known?(_1) || model_made?(_1, false) }
      standing_checks = []
      decisions = []
      input = @standing_rows.flat_map do |stood|
        contract = stood.contract
        premises = contract.premises.filter_map do |p|
          body = bodies[[p.gem, p.path, p.key]]
          next if (p.where_loaded && body&.state == "unloaded") || (p.where_written && body&.state == "unwritten")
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
        def contextData : Candidates.Context := ⟨#{@written.keys.to_json}, #{known.to_json}⟩
        def candidates : List Candidates.Row := [
          #{input.join(",\n  ")}]
        #{standing_checks.join("\n")}
        #guard candidates.map (Candidates.eligible contextData) == #{decisions.to_json}
        #guard Candidates.checks contextData candidates graph initial
        #guard !Candidates.checks contextData candidates graph ("extra" :: initial)
        #guard initial.isEmpty || !Candidates.checks contextData candidates graph (initial.drop 1)
        #guard initial.isEmpty || !Candidates.checks contextData candidates { graph with signature := fun _ => "" } initial
      LEAN
    end

    def option(value) = value.nil? ? "none" : "some #{value.to_json}"

    def candidate(member, premises, originals)
      a = answers.find { _1.owner == member.owner && _1.name == member.name }
      answer = if a
                 "some ⟨#{a.state.to_json}, #{[a.gem, a.path, a.reads, a.defined_as, a.defined_by].map { option(_1) }.join(", ")}⟩"
               else
                 "none"
               end
      parameters = if member.answered_by
                     base = member.owner.delete_suffix("::<<self")
                     (a&.parameters || []) if model_made?(base, base != member.owner) || (base == member.owner && (configured_application?(base) || route_parameters?(base)))
                   else
                     contracted_method(member.owner, member.name)&.parameters
                   end
      shape = Sigfactory::Signatures.parameters(parameters) if parameters
      # Availability includes lookup checks outside the formal model.
      shape = nil if member.answered_by && a&.ahead&.any? { _1.kind == "class" }
      shape = nil if displaced_call(member, answers, originals)
      if member.closed
        names = [member.name, *member.calls.map { _1.split("#", 2).last }]
        shape = nil if names.any? { @written.key?("##{_1}") }
      end
      fields = [member.method_name.to_json, member.type.to_json, "[#{premises.join(",")}]",
                member.gem.to_json, member.path.to_json, option(member.reads), option(member.reaches),
                member.writers.to_json, option(member.generator), option(member.defined_by),
                member.shape.to_json, option(shape), C.names([member]).to_json, answer]
      "⟨#{fields.join(", ")}⟩"
    end

    def obstruction(answer, type, types)
      @rounds << types.dup if @rounds.last != types
      super
    end

    def entry(ahead, method)
      name = ahead.name
      return ".other" unless name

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
  def definitions(files, keys)
    found = {}
    visit = lambda do |decl, parent|
      next unless decl.respond_to?(:members)

      owner = (decl.name.absolute? ? "" : parent) + decl.name.to_s.delete_prefix("::")
      decl.members.each do |member|
        unless member.is_a?(RBS::AST::Members::MethodDefinition)
          visit.call(member, "#{owner}::")
          next
        end
        kinds = member.kind == :singleton_instance ? [:instance, :singleton] : [member.kind]
        kinds.each do |kind|
          key = "#{owner}#{'::<<self' if kind == :singleton}##{member.name}"
          next unless keys.include?(key)

          types = member.overloads.map { _1.method_type.to_s }
          types << "..." if member.overloading?
          (found[key] ||= []) << types
        end
      end
    end
    files.each_value do |text|
      RBS::Parser.parse_signature(text).last.each { visit.call(_1, "") }
    end
    found
  end

  def table(hash)
    "[" + hash.map { |k, v| "(#{k.to_json}, #{v.to_json})" }.join(",\n") + "]"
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
    written = definitions(files, keys)
    # Registry overloads and methods emitted on a separate interface
    # need a different correspondence theorem. Keep these gaps explicit.
    indirect = writer.members.select(&:registry).map(&:method_name)
    interfaces = definitions(files, keys.map { _1.sub("#", "::_Record#") })
    indirect += keys.select { !written.key?(_1) && interfaces.key?(_1.sub("#", "::_Record#")) }
    direct = keys - indirect
    fallback = definitions(writer.baseline, keys - states.last)
    negative = mutations.map.with_index do |change, index|
      changed = files.transform_values(&change)
      refute_equal files, changed
      altered = definitions(changed, keys)
      output = "{ evidence with written := readDefs #{table(altered)} }"
      guard = "#guard !Emission.checks graph #{output} initial survivors"
      # Removing the survivor from both sides must still fail against
      # the original candidates and dependencies.
      if index.zero?
        guard += "\n#guard !Emission.checks graph #{output} initial (survivors.erase \"Fourth#path\")"
      end
      guard
    end
    <<~LEAN
      def initial : Keys := #{keys.to_json}
      def survivors : Keys := #{states.last.to_json}
      def readDefs (xs : List (String × List Emission.Overloads)) (k : String) :=
        (xs.lookup k).getD []
      def parsed : List (String × Emission.Overloads) := #{table(parsed)}
      def evidence : Emission.Evidence where
        parse t := (parsed.lookup t).getD []
        declared := #{declared.to_json}
        written := readDefs #{table(written)}
        fallback := readDefs #{table(fallback)}
      def direct : Keys := #{direct.to_json}
      #guard Emission.checkOn graph evidence initial survivors direct
      #{negative.join("\n")}
    LEAN
  end

  def compare(writer, mutations: [])
    initial = writer.rounds.first || writer.result
    refute writer.members.any?(&:partial), "partial overload assembly needs its own model"
    keys = writer.members.group_by(&:method_name)
    assert_equal keys.size, writer.members.map { [_1.owner, _1.name] }.uniq.size
    assert_equal initial.slice(*writer.result.keys), writer.result
    rows = keys.map do |key, members|
      owner, name = members.first.owner, members.first.name
      deps = members.flat_map do |member|
        member.by.map do |dep|
          next dep if keys.key?(dep)
          resolved = writer.members.reverse.find { _1.owner == member.owner && _1.answered_by && "#{_1.answered_by}##{_1.name}" == dep }
          resolved ? resolved.method_name : dep
        end
      end
      ahead = writer.answers.select { _1.owner == owner && _1.name == name }.flat_map(&:ahead)
      entries = ahead.map { writer.entry(_1, name) }
      "(#{key.to_json}, #{deps.to_json}, [#{entries.join(",")}], #{initial.fetch([owner, name], "").to_json})"
    end
    states = (writer.rounds + [writer.result]).map { |table| table.keys.map { _1.join("#") } }
    checks = states.each_cons(2).map do |before, after|
      "#guard round graph #{before.to_json} == #{after.to_json}"
    end
    source = <<~LEAN
      open Withdrawal
      def rows : List (String × Keys × List Ahead × String) := [
        #{rows.join(",\n  ")}]
      def graph : Graph where
        members := rows.map Prod.fst
        byKey k := (rows.lookup k).map Prod.fst |>.getD []
        ahead k := (rows.lookup k).map (·.2.1) |>.getD []
        signature k := (rows.lookup k).map (·.2.2) |>.getD ""
      #{checks.join("\n")}
      #guard accepts graph #{states.first.to_json} #{states.last.to_json}
      #{emission(writer, initial, states, mutations)}
      #{writer.candidates}
    LEAN
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Check.lean")
      models = %w[Withdrawal Emission Candidates].map { File.read(File.join(__dir__, "#{_1}.lean")) }
      File.write(file, models.join("\n").gsub(/^import (Withdrawal|Emission)$/, "") + "\n" + source)
      log, status = Open3.capture2e("lean", file)
      assert status.success?, log.lines.first(30).join
    end
  end

  def test_shop
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    refute_empty writer.result
    compare(writer)
  end

  # A depends on B through a repeated row. B needs C as an equal
  # wrapper. C loses its type first, leaving a separate D/E cycle.
  def chain(blocker, different: false, declarations: Shop.declarations)
    base = Shop.facts.outside.find { _1.namespace.name == "AbstractController::Base" }
    owners = %w[First Second Third Fourth Fifth]
    method = F::Method.new(name: "path", singleton: false, visibility: "public", parameters: [])
    outside = owners.map do |name|
      base.with(namespace: base.namespace.with(name: name, kind: "module", superclass: nil, includes: [], defined_methods: [method]))
    end
    patches = []
    if declarations.declared?("Fourth")
      outside.reject! { _1.namespace.name == "Fourth" }
      patches << F::Patch.new(name: "Fourth", kind: "module", library: "paper", includes: [], extends: [],
                              prepends: [], defined_methods: [], library_methods: [method], ruby: true,
                              ancestors: ["Fourth"], superclasses: [], extended: [])
    end
    members = owners.map do |owner|
      type = different && owner == "Third" ? "() -> ::Integer" : "() -> ::String"
      C::Member.new(owner:, name: method.name, gem: "paper", path: "paper.rb", shape: "()", type:,
                    defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil)
    end
    wrap = ->(name) { F::Ahead.new(name:, kind: "module") }
    links = [[], [wrap.call("Third")], [blocker].compact, [wrap.call("Fifth")], [wrap.call("Fourth")]]
    answers = members.zip(links).map do |m, ahead|
      F::TypedMethod.new(owner: m.owner, name: m.name, state: "defined", gem: m.gem, path: m.path,
                         defined_as: "def", defined_by: nil, reads: nil, ahead:)
    end
    facts = Shop.facts.with(outside:, typed_methods: answers, models: [], namespaces: [], views: [], patches:, controllers: [])
    members << members.first.with(by: [members[1].method_name])
    contract = C::Contract.new(name: "paper", premises: [], typed: members, guards: [], assumed: [])
    return yield(facts, contract) if block_given?

    Observed.new(facts, declarations, [], [contract])
  end

  def test_last_successful_row_and_refusals
    writer = chain(nil) do |facts, contract|
      first, second, third, fourth, fifth = contract.typed
      rows = [first, first.with(type: "() -> ::Integer"), first.with(shape: "(untyped)"),
              second.with(reaches: "@path"), third.with(writers: ["Paper#write"]),
              fourth.with(type: "() -> ::MissingType"), fifth.with(path: "changed.rb")]
      premise = C::Premise.new(gem: "paper", path: "paper.rb", key: "Second#path@0", bodies: ["old"])
      broken = contract.with(name: "changed", typed: [second], premises: [premise])
      body = F::Body.new(gem: "paper", version: "1", path: premise.path, key: premise.key,
                         digest: "new", state: "active", detail: nil)
      Observed.new(facts.with(bodies: [body]), Shop.declarations, [], [contract.with(typed: rows), broken],
                   written: { "@path" => "app.rb", "Paper#write" => "app.rb" })
    end
    assert_equal({ ["First", "path"] => "() -> ::Integer" }, writer.rounds.first)
    compare(writer)
  end

  def test_no_eligible_row
    writer = chain(nil) do |facts, contract|
      Observed.new(facts.with(typed_methods: []), Shop.declarations, [], [contract])
    end
    assert_empty writer.result
    compare(writer)
  end

  def test_definition_sources
    writer = chain(nil) do |facts, contract|
      a, b, c, d, e = facts.typed_methods
      answers = [a.with(reads: "@v", gem: nil, path: nil), b.with(defined_as: "statement", defined_by: "line"),
                 c.with(defined_as: "generated", defined_by: "macro"), d.with(reads: "@other"), e.with(state: "missing")]
      first, second, third, fourth, fifth = contract.typed
      rows = [first.with(reads: "@v"), second.with(defined_by: "line"), third.with(generator: "macro"),
              fourth.with(reads: "@v"), fifth]
      Observed.new(facts.with(typed_methods: answers), Shop.declarations, [], [contract.with(typed: rows)])
    end
    assert_equal %w[First Second Third], writer.rounds.first.keys.map(&:first)
    compare(writer)
  end

  def test_mixed_rounds
    writer = chain(F::Ahead.new(name: nil, kind: "module"))
    assert_equal [5, 4, 3, 2], writer.rounds.map(&:size)
    assert_equal %w[Fourth Fifth], writer.result.keys.map(&:first)
    typed = "  def path: () -> ::String"
    edits = ["", "  def path: () -> ::Integer", "  def self.path: () -> ::String",
             "#{typed} | () -> nil", "#{typed}\n#{typed}"].map do |replacement|
      ->(text) { text.include?("module ::Fourth\n") ? text.sub(typed, replacement) : text }
    end
    edits << ->(text) { text.sub("module ::Fourth\n", "module ::Elsewhere\n") }
    edits << ->(text) { text.sub("  def path: () ?{ (untyped) -> untyped } -> untyped", typed) }
    compare(writer, mutations: edits)
    mismatch = chain(nil, different: true)
    assert_equal %w[Third Fourth Fifth], mismatch.result.keys.map(&:first)
    compare(mismatch)
  end

  def test_application_declaration_takes_precedence
    declarations = Sigfactory::Declarations.read(Shop::DIR, [Shop.library])
    text = "module Fourth\n  def path: () -> ::Integer\nend"
    declarations.add(RBS::Parser.parse_signature(text).last, app: true)
    writer = chain(nil, declarations:)
    assert writer.result.key?(["Fourth", "path"])
    compare(writer)
  end

  def test_class_lookup
    Hegel.test(test_cases: 4, database: nil) do |tc|
      name = [nil, "AbsentClass", "String", "Object"][tc.draw(integers(min_value: 0, max_value: 3))]
      compare(chain(F::Ahead.new(name:, kind: "class")))
    end
  end
end
