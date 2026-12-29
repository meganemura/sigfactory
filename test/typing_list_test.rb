# frozen_string_literal: true

# Every place counted as untyped needs a row, even when the rounds
# recorded no reason or an overload makes a parameter ambiguous.
require_relative "test_helper"
require "open3"
load File.expand_path("../bin/typing-list", __dir__)

class TypingListTest < Minitest::Test
  FILES = {
    "lib/item.rb" => <<~RUBY,
      class Item
        def price(n, tax:)
          @amount = n
          tax
        end
        def self.price(n) = n
      end
    RUBY
    "lib/use.rb" => "Item.new.price(1, tax: 2)\n"
  }.freeze

  RBS = <<~RBS
    class Item
      def price: (Integer, tax: untyped) -> untyped
      def self.price: (untyped) -> Integer
    end
  RBS

  RESULTS = {
    "methods" => [{ "owner" => "::Item", "name" => "price", "reason" => "unknown result" }],
    "parameters" => [{ "owner" => "::Item", "method" => "price", "parameter" => "tax", "reason" => "unknown tax" }],
    "variables" => [{ "owner" => "::Item", "name" => "@amount", "reason" => "unknown store" }]
  }.freeze

  def test_preview_gives_source_locations_without_a_saved_inventory
    Dir.mktmpdir do |dir|
      path = File.join(dir, "item.rbs")
      File.write(path, "# Provisional. For drafting only. Recheck against the final signatures.\n" + RBS)
      result = JSON.parse(JSON.generate(TypingList.preview(FILES, dir)))
      assert result.fetch("provisional")
      rows = result.fetch("candidates").fetch("lib/item.rb")
      price = rows.find { _1.fetch("subject") == "Item#price" }
      assert_equal ["key", "result"], price.fetch("positions").map { _1.fetch("slot").first }.sort
      assert_equal "lib/use.rb", price.fetch("possible_callers").first.fetch("path")
      refute_includes JSON.generate(result), "Integer"
      refute_includes JSON.generate(result), "reason"
      assert_raises(ArgumentError) { TypingList.next_batch(result, {}) }
      assert_raises(ArgumentError) { TypingList.review(result, {}) }
    end
  end

  def test_preview_rejects_an_empty_or_mixed_directory
    Dir.mktmpdir do |dir|
      assert_raises(ArgumentError) { TypingList.preview(FILES, dir) }
      File.write(File.join(dir, "draft.rbs"), "# Provisional. For drafting only.\n" + RBS)
      File.write(File.join(dir, "final.rbs"), RBS)
      assert_raises(ArgumentError) { TypingList.preview(FILES, dir) }
    end
  end

  def test_next_batch_preserves_context_and_requires_an_account_for_every_slot
    saved = JSON.parse(JSON.generate(TypingList.report(FILES, [RBS], RESULTS)))
    original = JSON.generate(saved)
    notes = {}
    first = TypingList.next_batch(saved, notes)
    assert_equal 4, first[:total]
    assert_equal "lib/item.rb", first[:path]
    assert first[:batch].any? { _1["possible_callers"].any? && _1["bodies"].any? }
    ids = first[:batch].flat_map { _1["missing"] }.map { _1.fetch("id") }
    assert_equal 4, ids.uniq.size
    notes[ids.first] = { "draft" => "Integer", "why" => "literal" }
    notes[ids.last] = { "skip" => "caller", "why" => "unknown receiver" }
    second = TypingList.next_batch(saved, notes)
    assert_equal [2, 1, 1, 2], second.values_at(:attempted, :drafted, :skipped, :untouched)
    refute_includes second[:batch].flat_map { _1["missing"] }.map { _1.fetch("id") }, ids.first
    assert_equal original, JSON.generate(saved)
    assert_equal 2, notes.size
    ids.each { |id| notes[id] ||= { "skip" => "dynamic", "why" => "dynamic send" } }
    complete = TypingList.next_batch(saved, notes)
    assert_empty complete[:batch]
    assert_equal 0, complete[:untouched]
    assert_raises(ArgumentError) { TypingList.next_batch(saved.merge("limits" => "changed"), notes) }
    assert_raises(ArgumentError) { TypingList.next_batch(saved, ids.first => { "skip" => "caller" }) }
    assert_raises(ArgumentError) { TypingList.next_batch(saved, ids.first => { "skip" => "busy", "why" => "later" }) }
  end

  def test_a_hand_written_untyped_shows_its_signature_comment
    files = { "lib/order.rb" => <<~RUBY }
      class Order
        attr_reader :note
        def add(item) = item
        def total = @total
      end
    RUBY
    rbs = <<~RBS
      module Shop
      end
      class Order
        # Whatever the scanner read.
        def add: (untyped) -> untyped

        # Set by the
        # importer.
        attr_reader note: untyped

        def total: () -> untyped
      end
    RBS
    rows = TypingList.report(files, [rbs], { "methods" => [], "parameters" => [], "variables" => [] })[:files].values.flatten
    reasons = rows.flat_map { |row| row[:missing].map { [row[:subject], _1[:reason]] } }.group_by(&:first)
    assert_equal ["Its signature comment: Whatever the scanner read."], reasons.fetch("Order#add").map(&:last).uniq
    assert_equal ["Its signature comment: Set by the importer."], reasons.fetch("Order#note").map(&:last)
    assert_equal ["No reason recorded for this place"], reasons.fetch("Order#total").map(&:last)
  end

  def test_batches_stop_at_the_file_boundary_and_keep_methods_whole
    row = ->(n) { { "missing" => Array.new(n) { { "slot" => ["result"] } } } }
    saved = { "counts" => { "untyped" => 13 }, "files" => { "a" => [row.call(9), row.call(3)], "b" => [row.call(1)] } }
    notes = {}
    [["a", 9], ["a", 3], ["b", 1]].each do |path, size|
      result = TypingList.next_batch(saved, notes)
      assert_equal path, result[:path]
      gaps = result[:batch].flat_map { _1["missing"] }
      assert_equal size, gaps.size
      gaps.each { notes[_1["id"]] = { "skip" => "missing", "why" => "body unavailable" } }
    end
    saved["counts"]["untyped"] += 1
    assert_raises(ArgumentError) { TypingList.next_batch(saved, {}) }
  end

  def test_next_command_reads_saved_notes_without_the_project_or_checker
    Dir.mktmpdir do |dir|
      script = File.join(dir, "typing-list")
      FileUtils.cp(File.expand_path("../bin/typing-list", __dir__), script)
      saved = JSON.parse(JSON.generate(TypingList.report(FILES, [RBS], RESULTS)))
      File.write(File.join(dir, "list.json"), JSON.generate(saved))
      id = TypingList.next_batch(saved, {})[:batch].first["missing"].first["id"]
      note = { "id" => id, "skip" => "caller", "why" => "unknown receiver" }
      File.write(File.join(dir, "notes.jsonl"), JSON.generate(note))
      out, err, status = Open3.capture3(Bundler.unbundled_env, RbConfig.ruby, script,
                                       "--next", "list.json", "notes.jsonl", chdir: dir, unsetenv_others: true)
      assert status.success?, err
      expected = TypingList.next_batch(saved, id => note)
      assert_equal JSON.pretty_generate(expected) + "\n", out
    end
  end

  def test_notes_reject_duplicates_and_bad_rows
    Dir.mktmpdir do |dir|
      file = File.join(dir, "notes")
      row = JSON.generate("id" => "one") + "\n"
      File.write(file, row)
      assert_equal ["one"], TypingList.read_notes(file).keys
      [row + row, "[]", "{", "{}"].each do |bad|
        File.write(file, bad)
        assert_raises(ArgumentError) { TypingList.read_notes(file) }
      end
    end
  end

  def test_review_keeps_unmatched_claims_and_separates_sides
    saved = JSON.parse(JSON.generate(TypingList.report(FILES, [RBS], RESULTS)))
    hand = { "sig/hand/item.rbs" => <<~RBS }
      class Item
        def price: (Integer, tax: Integer) -> Integer
        def self.price: (Integer) -> Integer
        @amount: Integer
      end
    RBS
    claims = TypingList.review(saved, hand).fetch(:claims)
    assert_equal 6, claims.size
    by_subject = claims.to_h { [_1[:subject], _1[:prior_reason]] }
    assert_equal "unknown tax", by_subject.fetch("tax of Item#price")
    assert_equal "unknown store", by_subject.fetch("@amount of Item")
    assert_equal "unknown result", by_subject.fetch("the result of Item#price")
    assert_nil by_subject.fetch("the result of Item.price")
    assert_nil by_subject.fetch("parameter 1 of Item#price")
    assert_match(/No reason/, by_subject.fetch("parameter 1 of Item.price"))
  end

  def test_saved_declarations_include_all_sides_even_without_a_gap
    Dir.mktmpdir do |dir|
      Dir.mkdir(File.join(dir, "sigfactory"))
      File.write(File.join(dir, "sigfactory/item.rbs"), RBS)
      hand = { "sig/item.rbs" => "class Item\n  def self?.price: () -> Integer\n  def cost: () -> Integer\nend\n" }
      rows = TypingList.review({ "files" => {} }, hand, before: dir).fetch(:claims)
      prior = rows.to_h { [_1[:subject], _1[:previous]] }
      assert_equal [2], prior.fetch("the result of Item#price").map { _1[:line] }
      assert_equal [3], prior.fetch("the result of Item.price").map { _1[:line] }
      assert_empty prior.fetch("the result of Item#cost")
      assert rows.all? { _1[:prior_reason].nil? }
    end
  end

  def test_overloaded_drafts_keep_the_old_method_without_guessing_a_slot
    saved = JSON.parse(JSON.generate(TypingList.report(FILES, [RBS], RESULTS)))
    hand = { "sig/item.rbs" => <<~RBS }
      class Item
        def price: (Integer) -> Integer
                 | (String) -> String
      end
    RBS
    Dir.mktmpdir do |dir|
      Dir.mkdir(File.join(dir, "sigfactory"))
      File.write(File.join(dir, "sigfactory/item.rbs"), RBS)
      rows = TypingList.review(saved, hand, before: dir).fetch(:claims)
      assert_equal 4, rows.size
      assert rows.all? { _1[:prior_reason].nil? }
      assert_equal [[2]] * 4, rows.map { |row| row[:previous].map { _1[:line] } }
    end
  end

  def test_object_replacements_are_name_matches_only_for_instance_methods
    path = "test/shop_test.rb"
    tests = { path => <<~RUBY }
      def @item.price = nil
      item = Item.new
      def item.price = 1
      def other.price = 2
      def Item.price = 3
      def self.price = 4
      def @item.size = 5
    RUBY
    report = TypingList.report(FILES, [RBS], RESULTS, {}, tests)
    assert_equal TypingList.report(FILES, [RBS], RESULTS)[:counts], report[:counts]
    rows = report[:files].fetch("lib/item.rb")
    price = rows.find { _1[:subject] == "Item#price" }
    expected = [[path, 1, "@item"], [path, 3, "item"], [path, 4, "other"]]
    assert_equal expected, price.fetch(:possible_replacements).map { _1.values_at(:path, :line, :receiver) }.sort
    assert_equal [price], rows.select { _1.key?(:possible_replacements) }
    assert_equal 1, price.fetch(:possible_callers).size
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "item.rbs"), "# Provisional. For drafting only.\n" + RBS)
      preview = TypingList.preview(FILES, dir, tests)[:candidates].fetch("lib/item.rb")
      assert_equal price[:possible_replacements], preview.find { _1[:subject] == "Item#price" }.fetch(:possible_replacements)
    end
  end

  def test_receive_without_an_explicit_response_is_a_lead_for_the_reader
    path = "spec/item_spec.rb"
    tests = { path => <<~RUBY }
      allow(item).to receive(:price)
      expect(@cart.item).to receive(:price).with(1).exactly(2).times
      expect(item).not_to receive(:price)
      allow(item).to receive(:price).and_return(1)
      expect(item).to receive(:price) { 2 }
      allow(item).to receive(:price).and_call_original
      expect(item).to receive(dynamic_name)
      expect(item).to receive(:price).with(1) do
        2
      end
      other.allow(item).to receive(:price)
      expect(item).to receive(:price).and_raise("missing")
      allow(item).to receive(:size)
    RUBY
    original = TypingList.report(FILES, [RBS], RESULTS)
    report = TypingList.report(FILES, [RBS], RESULTS, {}, tests)
    price = report[:files].fetch("lib/item.rb").find { _1[:subject] == "Item#price" }
    assert_equal [
      { path:, line: 1, receiver: "item", kind: "receive_without_response" },
      { path:, line: 2, receiver: "@cart.item", kind: "receive_without_response" }
    ], price.delete(:possible_replacements)
    assert_equal original, report
  end

  def test_tests_outside_the_inventory_can_supply_replacement_sites
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        FileUtils.mkdir_p(%w[app test sig .sigfactory])
        File.write("Steepfile", "target :app do\n  check \"app\"\n  signature \"sig\"\nend\n")
        File.write("app/item.rb", FILES.fetch("lib/item.rb"))
        File.write("test/item_test.rb", "def @item.price = nil\n@item.price\n")
        File.write("sig/item.rbs", RBS)
        File.write(".sigfactory/results.json", JSON.generate(RESULTS))
        read = lambda do |enabled|
          File.write(".sigfactory/facts.json", JSON.generate(check_tests: enabled))
          TypingList.run(dir, nil)[:files].fetch("app/item.rb").find { _1[:subject] == "Item#price" }
        end
        original = read.call(false)
        refute original.key?(:possible_replacements)
        checked = read.call(true)
        assert_equal [{ path: "test/item_test.rb", line: 1, receiver: "@item" }], checked.delete(:possible_replacements)
        assert_equal original, checked
      end
    end
  end

  def test_inventory
    report = TypingList.report(FILES, [RBS], RESULTS, "Item#price" => 7)
    rows = report[:files].fetch("lib/item.rb")
    assert_equal 4, report[:counts]["untyped"]
    assert_equal 4, rows.sum { _1[:missing].size }
    first = rows.first
    assert_equal "Item#price", first[:subject]
    assert_equal 7, first[:estimate]
    assert_equal ["unknown result", "unknown tax"], first[:missing].map { _1[:reason] }
    assert_equal "lib/use.rb", first[:possible_callers].first[:path]
    assert_includes first[:bodies].first[:code], "@amount = n"
    variable = rows.find { _1[:subject] == "Item @amount" }
    assert_equal "unknown store", variable[:missing].first[:reason]
    assert_equal first[:bodies], variable[:bodies]
    singleton = rows.find { _1[:subject] == "Item.price" }
    assert_equal "n", singleton[:missing].first[:name]
    assert_match(/No reason/, singleton[:missing].first[:reason])
  end

  def test_declarations_without_a_def
    files = { "lib/cart.rb" => "class Cart\n  attr_reader :price\n  delegate :count, to: :items, prefix: true\nend\n" }
    report = TypingList.report(files, ["class Cart\nend\n"], RESULTS)
    rows = report[:files].fetch("lib/cart.rb")
    assert_equal report[:counts]["untyped"], rows.sum { _1[:missing].size }
    assert_equal [2, 3], rows.flat_map { _1[:possible_declarations].map { |site| site[:line] } }.sort
  end

  def test_overloads_and_reopenings
    signatures = [RBS.sub("-> untyped", "-> untyped\n           | () -> String")]
    files = FILES.merge("lib/again.rb" => "class Item\n  def price(n) = n\nend\n")
    report = TypingList.report(files, signatures, RESULTS)
    rows = report[:files].values.flatten
    assert_equal report[:counts]["untyped"], rows.sum { _1[:missing].size }
    price = rows.find { _1[:subject] == "Item#price" }
    assert_equal 2, price[:bodies].size
    assert_includes price[:missing].map { _1[:slot] }, ["place", 0]
  end

  def test_variable_readers_and_their_callers
    files = FILES.merge("lib/again.rb" => <<~RUBY)
      class Item
        attr_reader :amount
        def total = @amount + @amount
        def default = @amount ||= 1
        def self.ignore = @amount
        def assign = @amount = 2
      end
      class Other
        def unrelated = @amount
      end
      item.total
      item.amount
    RUBY
    rows = TypingList.report(files, [RBS], RESULTS)[:files].values.flatten
    readers = rows.find { _1[:subject] == "Item @amount" }.fetch(:possible_readers)
    assert_equal %w[amount default total], readers.map { _1[:method] }.sort
    assert_equal %w[item.amount item.total], readers.flat_map { _1[:possible_callers] }.map { _1[:code] }.sort
    assert_equal ["lib/again.rb"], readers.map { _1[:path] }.uniq
  end
end
