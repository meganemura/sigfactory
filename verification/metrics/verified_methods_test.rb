# frozen_string_literal: true

# The per-method report says per key what the published counts say in
# total. The cases are built by hand for each kind of key; the shop case
# runs the real comparison where Lean is installed.
require "minitest/autorun"
require "set"
require_relative "verified_methods"

class VerifiedMethodsTest < Minitest::Test
  Member = Struct.new(:owner, :name, :registry, :contract, keyword_init: true) do
    def method_name = "#{owner}##{name}"
  end
  Contract = Struct.new(:name, :assumed)

  A = Contract.new("gem/a", ["first", "second"])
  B = Contract.new("gem/b", [])

  def members
    [Member.new(owner: "Order", name: "total", contract: A),
     Member.new(owner: "Order", name: "total", contract: B),
     Member.new(owner: "Order", name: "find", registry: "attribute", contract: A),
     Member.new(owner: "Order", name: "state", contract: B),
     Member.new(owner: "Order::<<self", name: "build", contract: A),
     Member.new(owner: "Order", name: "gone", contract: A),
     Member.new(owner: "Order", name: "mine", contract: B),
     Member.new(owner: "Order", name: "unfit", contract: B)]
  end

  # Order#total is direct; #find is registry and also on the interface;
  # #state is only on the interface; .build is a direct singleton; #gone
  # was withdrawn; #unfit was never eligible; #mine is the app's own; #cast comes from the Writer
  # without contracts, and #extra from nowhere this run can tell.
  def seen
    all = { "Order#total" => [["() -> ::Integer"]], "Order#find" => [["(untyped) -> ::Order"]],
            "Order::_Record#find" => [["(untyped) -> ::Order"]], "Order::_Record#state" => [["() -> ::String"]],
            "Order::<<self#build" => [["() -> ::Order"]], "Order#gone" => [["() -> untyped"]],
            "Order#cast" => [["(untyped) -> untyped"]], "Order#extra" => [["() -> untyped"]] }
    initial = %w[Order#total Order#find Order#state Order::<<self#build Order#gone Order#mine]
    survivors = initial - ["Order#gone"]
    scope = survivors - ["Order#mine"]
    { initial:, survivors:, declared: ["Order#mine"], all:, where: all.keys.each_with_index.to_h { [_1, "order.rbs:#{_2 + 1}"] },
      direct: initial - %w[Order#find Order#state], registry: ["Order#find"], interfaces: ["Order#state"],
      scope:, covered: ["Order#total", "Order::<<self#build"], base: { "Order#cast" => [], "Order#gone" => [] } }
  end

  def report(generated: 8, contract: 4, verified: %w[Order#total Order::<<self#build])
    { generated_methods: { total: generated, verified: verified.size },
      contract_methods: { total: contract, verified: verified.size }, verified: }
  end

  def build(report = self.report)
    VerifiedMethods.build(members:, contract_of: ->(m) { m.contract }, seen:, report:,
                          app: "shop", revision: "abc", fixture: "def")
  end

  def row(document, key) = document.fetch("methods").find { _1["key"] == key } || flunk("no row #{key}")

  def test_totals_reconcile_with_the_report
    document = build
    assert_equal({ "generated" => 8, "contract" => 4, "verified" => 2 }, document["totals"].slice("generated", "contract", "verified"))
    assert_equal 10, document["methods"].size
    assert document["measured"]
    assert_nil document["failure"]
  end

  def test_direct_key_names_the_theorem_and_every_source
    total = row(build, "Order#total")
    assert_equal "verified", total["status"]
    assert_empty total["unmet"]
    assert_equal %w[contract:gem/a contract:gem/b], total["sources"]
    assert_equal "Withdrawal.Candidates.verified_on", total.dig("evidence", "theorem")
    assert_equal "abc", total.dig("evidence", "revision")
    assert_equal ["() -> ::Integer"], total.dig("evidence", "overloads")
    assert_equal ["gem/a.assumed.0", "gem/a.assumed.1"], total.dig("evidence", "assumptions")
    assert_equal "order.rbs:1", total["output"]
  end

  def test_registry_key_with_its_interface_copy
    document = build
    find = row(document, "Order#find")
    assert_equal ["checked", ["registry_correspondence"]], find.values_at("status", "unmet")
    assert_equal %w[contract:gem/a registry:attribute interface:_Record], find["sources"]
    assert_equal "Order#find", find["emitted_key"]
    copy = row(document, "Order::_Record#find")
    assert_equal ["checked", ["interface_correspondence"]], copy.values_at("status", "unmet")
    refute copy["in_scope"]
  end

  def test_interface_only_key_keeps_its_logical_key
    state = row(build, "Order#state")
    assert_equal "Order::_Record#state", state["emitted_key"]
    assert_equal ["checked", ["interface_correspondence"]], state.values_at("status", "unmet")
    assert state["in_scope"]
  end

  def test_singleton_key_round_trips
    build_row = row(build, "Order.build")
    assert_equal "verified", build_row["status"]
    assert_equal "Order.build", build_row["emitted_key"]
    %w[Order#total Order::<<self#build A::B::<<self#c=].each do |key|
      assert_equal key, VerifiedMethods.internal(VerifiedMethods.public_key(key))
    end
  end

  def test_withdrawn_ineligible_declared_base_and_unknown
    document = build
    assert_equal ["checked", ["withdrawn"]], row(document, "Order#gone").values_at("status", "unmet")
    assert_equal ["checked", ["not_eligible"]], row(document, "Order#unfit").values_at("status", "unmet")
    mine = row(document, "Order#mine")
    assert_equal ["unchecked", ["declared_by_app"]], mine.values_at("status", "unmet")
    assert_nil mine["emitted_key"]
    assert_equal ["writer:base"], row(document, "Order#cast")["sources"]
    extra = row(document, "Order#extra")
    assert_equal ["unknown_origin", ["writer:with_contracts"]], extra.values_at("status", "sources")
  end

  def test_only_verified_rows_have_no_unmet_obligation
    build["methods"].each do |r|
      assert_includes VerifiedMethods::STATUSES, r["status"]
      assert_equal r["status"] == "verified", r["unmet"].empty?, r["key"]
    end
  end

  def test_a_disagreeing_report_is_refused
    assert_raises(RuntimeError) { build(report(generated: 9)) }
    assert_raises(RuntimeError) { build(report(contract: 5)) }
    assert_raises(RuntimeError) { build(report(verified: %w[Order#total Order#find])) }
  end

  # Each fake contract adds the definitions it names to one file of its
  # own; "both" is written while either of two contracts stands.
  def fake_emit(contracts)
    lambda do |removed|
      kept = contracts - removed
      files = kept.to_h { |c| [c.name, c.assumed.join(",")] }
      files["shared"] = "Order#both" if kept.any? { %w[x y].include?(_1.name) }
      files
    end
  end

  def fake_parse = ->(files) { files.values.flat_map { _1.split(",") }.to_h { [_1, [["() -> untyped"]]] } }

  def test_attribute_finds_the_one_contract_a_definition_needs
    contracts = [Contract.new("a", ["Order#m"]), Contract.new("b", []), Contract.new("x", ["Order#x"]), Contract.new("y", [])]
    origins = VerifiedMethods.attribute(%w[Order#m Order#x Order#both], contracts, fake_emit(contracts), fake_parse)
    assert_equal({ "Order#m" => ["a"], "Order#x" => ["x"] }, origins[:keys])
    assert origins[:complete]
  end

  def test_attribute_stops_at_the_deadline
    contracts = [Contract.new("a", ["Order#m"]), Contract.new("b", [])]
    origins = VerifiedMethods.attribute(%w[Order#m], contracts, fake_emit(contracts), fake_parse, deadline: 0)
    refute origins[:complete]
    assert_empty origins[:keys]
  end

  def test_attributed_rows_name_their_contracts
    document = VerifiedMethods.build(members:, contract_of: ->(m) { m.contract }, seen:, report:, app: "shop", revision: "abc",
                                     origins: { keys: { "Order#extra" => ["gem/c"] }, complete: true, runs: 3 })
    extra = row(document, "Order#extra")
    assert_equal ["unchecked", ["contract:gem/c"], ["expansion_correspondence"]], extra.values_at("status", "sources", "unmet")
    assert_equal({ "complete" => true, "runs" => 3 }, document["attribution"])
  end

  def test_failed_measurement_has_no_list_and_no_totals
    document = VerifiedMethods.failed("Lean check failed", app: "shop", revision: "abc")
    refute document["measured"]
    assert_equal "Lean check failed", document["failure"]
    refute document.key?("methods")
    refute document.key?("totals")
  end

  def test_base_writer_uses_the_cli_record_layout
    require_relative "../../test/test_helper"
    require_relative "verified_rbs"
    writer = VerifiedRbs.base_writer(Shop::DIR)
    disk = File.read(File.join(Shop::DIR, "sig/sigfactory/order.rbs"))
    [writer.files, writer.files_without([])].each do |files|
      assert_equal disk, files.fetch("order.rbs")
    end
    assert_match(/def assign_attributes:/, disk.split("interface ::Order::_Record").first)
  end

  def test_shop_matches_the_published_counts
    skip "Lean is not installed" unless system("lean --version", out: File::NULL, err: File::NULL)
    require_relative "../../test/test_helper"
    require_relative "../lean/selection"
    writer = VerifiedGeneration::Observed.new(Shop.facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped)
    report, seen = VerifiedGeneration.compare(writer, detail: true)
    document = VerifiedMethods.build(members: writer.members, contract_of: writer.method(:contract_of), seen:, report:,
                                     app: "shop", revision: nil)
    rows = document.fetch("methods").to_h { [_1.fetch("key"), _1] }
    increment = rows.fetch("Comment#increment")
    assert_equal "verified", increment["status"]
    assert_equal "Withdrawal.RegistryShape.verified", increment.dig("evidence", "theorem")
    assert_includes increment.dig("evidence", "checkers"), "Withdrawal.RegistryShape.checkAll"
    assert_includes increment.dig("evidence", "checkers"), "Withdrawal.EmissionScope.complete"
    %w[increment! decrement! update_column update_columns update update! assign_attributes].each do |name|
      row = rows.fetch("Comment##{name}")
      assert_equal "verified", row["status"]
      assert_equal "Withdrawal.RegistryShape.verified", row.dig("evidence", "theorem")
    end
    assert_equal 4, rows.fetch("Comment#update").dig("evidence", "overloads").size
    assert_equal 3, rows.fetch("Comment#update_columns").dig("evidence", "overloads").size
    %w[save increment update update_columns].each do |name|
      routed = rows.fetch("Order##{name}")
      assert_equal "verified", routed["status"]
      assert_equal "Order::_Record##{name}", routed["emitted_key"]
      assert_equal "Withdrawal.RecordEmission.verified", routed.dig("evidence", "theorem")
      assert_includes routed.dig("evidence", "checkers"), "Withdrawal.RecordEmission.checkOn"
      assert_equal seen[:all].fetch(routed["emitted_key"]).first, routed.dig("evidence", "overloads")
      refute rows.key?(routed["emitted_key"])
    end
    assert_equal 3, rows.fetch("Order#update_columns").dig("evidence", "overloads").size
    assert_equal report.dig(:generated_methods, :total), document.dig("totals", "generated")
    assert_equal report[:verified].sort,
                 document["methods"].select { _1["status"] == "verified" }.map { VerifiedMethods.internal(_1["key"]) }.sort
    assert_equal document["methods"].size, document["methods"].map { _1["key"] }.uniq.size
  end
end
