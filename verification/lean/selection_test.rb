# frozen_string_literal: true

# Observe the real Writer without changing its decisions. The initial
# candidates are checked from expanded rows before withdrawal and emission.
require_relative "../../test/test_helper"
require "hegel"
require_relative "selection"

class SelectionTest < Minitest::Test
  include Hegel::Syntax::Methods
  include VerifiedGeneration

  def lean_check(source)
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Check.lean")
      File.write(file, source)
      Open3.capture2e("lean", file)
    end
  end

  def test_shop
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    refute_empty writer.result
    report = compare(writer)
    covered, registry, interface = report.values_at(:verified, :registry, :record_interface)
    results = report.fetch(:registry_results)
    assert_includes results, "Comment#update"
    assert_includes results, "Order#increment"
    assert_equal "Order::_Record#increment", report[:record_routes].fetch("Order#increment")
    assert_equal "Order::_Record#save", report[:record_routes].fetch("Order#save")
    assert_includes covered, "Order#save"
    assert_includes covered, "Order#increment"
    shapes = report.fetch(:registry_shapes)
    assert_includes shapes, "Comment#update"
    assert_includes shapes, "Comment#increment"
    assert_includes shapes, "Comment#toggle!"
    assert_includes shapes, "Comment#update_columns"
    assert_includes shapes, "Order#update_columns"
    assert_empty registry
    assert_empty interface
    assert_equal report[:contract_methods][:total], covered.size
    assert_empty shapes - covered
    assert_empty shapes - results
    assert_empty results - shapes - registry
    assert_equal shapes, results & covered
    refute_empty covered
    assert_equal report[:contract_methods][:total], (covered + registry + interface).uniq.size
    assert_equal covered.size, report[:generated_methods][:verified]
    assert_operator report[:generated_methods][:total], :>=, covered.size
  end

  # A big app has more keys than Lean elaborates in one flat literal, and
  # the parts the check writes them in have to hold them all, in order.
  def test_more_keys_than_one_literal_holds
    keys = Array.new(6000) { "Owner#{_1}#name" }
    log, status = lean_check(<<~LEAN)
      #{VerifiedGeneration.keys_definition("keys", keys)}
      #guard keys == (List.range 6000).map (fun n => s!"Owner{n}#name")
    LEAN
    assert status.success?, log[0, 2000]
    log, status = lean_check("def keys : List String := #{keys.to_json}\n")
    refute status.success?
    assert_match(/maximum recursion depth/, log)
  end

  # A grouped or extending association makes the writer refuse contract
  # rows for reasons the Lean model does not hold. The bridge has to
  # leave out the same rows, or the count of an app with such an
  # association fails as a whole. The shop has none, so add one here.
  def test_shop_with_a_grouped_association
    grouped = Shop.facts.with(models: Shop.facts.models.map do |model|
      next model unless model.name == "Order"

      model.with(untyped: model.untyped + [F::Untyped.new(subject: "grouped proxy", reason: "a scope ends with group", fix: nil, library: nil)])
    end)
    covered = compare(Observed.new(grouped, Shop.declarations, Shop.outlines, C.shipped)).fetch(:verified)
    refute_includes covered, "Order::<<self#take"
    assert_includes covered, "Comment::<<self#take"
    # A count of a grouped relation is a Hash, and one? reads through it.
    refute_includes covered, "Order::ActiveRecord_Relation#count"
    refute_includes covered, "Order::ActiveRecord_Relation#one?"
    assert_includes covered, "Comment::ActiveRecord_Relation#count"
    assert_includes covered, "Comment::ActiveRecord_Relation#one?"
  end

  def test_registry_after_a_late_column_change
    writes = { Sigfactory::Signatures.changed_key("Order", "placed_at") => "app/models/installer.rb" }
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped, written: writes)
    column = ->(model) { model.attributes.find { _1.name == "placed_at" } }
    refute_nil column.call(writer.observed_facts.model("Order")).writes
    assert_nil column.call(writer.model_for("Order")).writes
    shapes = compare(writer).fetch(:registry_shapes)
    assert_includes shapes, "Order#update_columns"
    assert_includes shapes, "Order#update"
  end

  # The file leaves untyped what a module may answer in place of the def a
  # contract read, and what a relation of another class answers. The
  # selection has to say so first: a type that it keeps and the file does
  # not hold stops the whole check. One shop holds the three forms, as
  # each run of Lean takes long: a default scope that extends, an all of
  # the app's own, and a collection with disable_joins.
  def test_shop_with_relations_that_a_module_may_extend
    models = Shop.facts.models.map do |model|
      case model.name
      when "GiftCoupon" then model.with(untyped: model.untyped + [F::Untyped.new(subject: "grouped relation", reason: "its default scope calls extending", fix: nil, library: nil)])
      when "Order" then model.with(associations: model.associations.map { _1.name == "line_items" ? _1.with(disable_joins: true) : _1 })
      else model
      end
    end
    all = F::Method.new(name: "all", singleton: true, visibility: "public", parameters: [])
    namespaces = Shop.facts.namespaces.map { _1.name == "Comment" ? _1.with(defined_methods: _1.defined_methods + [all]) : _1 }
    facts = Shop.facts.with(models:, namespaces:)
    covered = compare(Observed.new(facts, Shop.declarations, Shop.outlines, C.shipped)).fetch(:verified)
    %w[GiftCoupon Comment].each do |name|
      refute_includes covered, "#{name}::<<self#find_each"
      refute_includes covered, "#{name}::ActiveRecord_Relation#find_each"
    end
    refute_includes covered, "LineItem::<<self#in_batches"
    assert_includes covered, "Order::<<self#find_each"
    assert_includes covered, "Order::ActiveRecord_Relation#find_each"
  end

  def test_record_include_must_belong_to_the_same_model
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    altered = files.transform_values { _1.sub("include ::Order::_Record", "include ::Coupon::_Record") }
    refute_equal files, altered
    # The method inventory alone cannot detect this change.
    assert_equal definitions(files, nil), definitions(altered, nil)
    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RecordEmission.checkOn"
  end

  def test_registry_rejects_a_changed_later_overload
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    altered = files.transform_values do |text|
      next text unless text.include?("class ::Comment\n") || text.include?("class ::Comment ")
      text.sub(/(  def update: .*? -> bool\?\n +\| .*? -> )bool\?/) { "#{$1}::String" }
    end
    key = "Comment#update"
    before = definitions(files, [key]).fetch(key).fetch(0)
    after = definitions(altered, [key]).fetch(key).fetch(0)
    assert_equal before.first, after.first
    refute_equal before.fetch(1), after.fetch(1)
    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryResults.checkOn"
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

  def partial_writer(held: true, ordinary: false)
    chain(nil) do |facts, contract|
      first = contract.typed.first.with(partial: true)
      refused = first.with(type: "() -> ::MissingType")
      rows = held ? [first, refused, first.with(type: "() -> ::Integer"), first] : [refused]
      rows << first.with(partial: false, type: "() -> ::Symbol") if ordinary
      Observed.new(facts, Shop.declarations, [], [contract.with(typed: rows)])
    end
  end

  def test_partial_precedence
    [true, false].each do |held|
      writer = partial_writer(held:, ordinary: true)
      signature = writer.result.fetch(["First", "path"])
      assert_equal !held, signature == "() -> ::Symbol"
      assert_includes compare(writer)[:verified], "First#path"
    end
  end

  def test_partial_assembly
    writer = partial_writer
    a = "() -> ::Integer"
    b = "() -> ::String"
    fallback = "() ?{ (untyped) -> untyped } -> untyped"
    signature = [a, b, fallback].join(" | ")
    assert_equal signature, writer.result.fetch(["First", "path"])
    edits = [[a, fallback], [a, b, b, fallback], [b, a, fallback], [a, b],
             [fallback, a, b], [a, b, "() -> untyped"]].map do |arms|
      ->(text) { text.sub(signature, arms.join(" | ")) }
    end
    assert_includes compare(writer, mutations: edits)[:verified], "First#path"
  end

  def test_no_held_partial
    writer = partial_writer(held: false)
    assert_empty writer.result
    assert_empty compare(writer)[:verified]
  end

  def test_partial_withdrawal
    writer = chain(F::Ahead.new(name: nil, kind: "module")) do |facts, contract|
      first, second, third = contract.typed
      rows = [first.with(partial: true), first.with(partial: true, type: "() -> ::Integer", by: [second.method_name]), second, third]
      Observed.new(facts, Shop.declarations, [], [contract.with(typed: rows)])
    end
    assert_equal [3, 2, 1], writer.rounds.map(&:size)
    assert_empty writer.result
    assert_equal 3, compare(writer)[:withdrawn]
  end

  def test_no_eligible_row
    writer = chain(nil) do |facts, contract|
      Observed.new(facts.with(typed_methods: []), Shop.declarations, [], [contract])
    end
    assert_empty writer.result
    report = compare(writer)
    assert_nil report[:contract_methods][:percent]
    assert_empty report[:verified]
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
    report = compare(writer, mutations: edits)
    assert_equal %w[Fifth#path Fourth#path], report[:verified]
    assert_equal 3, report[:withdrawn]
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
