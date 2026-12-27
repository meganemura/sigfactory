# frozen_string_literal: true

require "test_helper"
require "sigfactory/premise_roots"

class PremiseRootsTest < Minitest::Test
  def report(root, *rows)
    reader = Sigfactory::PremiseRoots.new(root)
    rows.each { reader.add(_1) }
    reader.lines(json: true).map { JSON.parse(_1) }
  end

  def test_one_condition_counts_distinct_shop_types_and_keeps_each_unresolved_site
    Dir.mktmpdir do |root|
      one = { "method" => "Cart#items", "assumed" => "the collection returns an array" }
      two = one.merge("method" => "Order#items")
      send = { "path" => "app/models/cart.rb", "line" => 1, "assumed" => "the name is a reader" }
      rows = report(root, send, one, two, two, send.merge("line" => 2))
      assert_equal [2, nil, nil], rows.map { _1["count"] }
      assert_equal %w[Cart#items Order#items], rows.first["subjects"]
      assert_equal 3, rows.map { _1["id"] }.uniq.size
    end
  end

  def test_a_review_names_the_exact_version_and_expires_with_the_lock
    Dir.mktmpdir do |root|
      path = File.join(root, "Gemfile.lock")
      File.write(path, "    rack (3.2.9)\n")
      row = { "method" => "Rack::Request#params", "assumed" => "the parser returns a hash" }
      item = report(root, row).fetch(0)
      Dir.mkdir(File.join(root, ".sigfactory"))
      review = { stamp: item["stamp"], evidence: "Read the parser", gem: "rack", version: "3.2.9" }
      File.write(File.join(root, ".sigfactory/premises.json"), JSON.generate(item["id"] => review))
      assert_equal "reviewed", report(root, row).first["status"]
      assert_equal "open", report(root, row.merge("assumed" => "another check")).first["status"]
      File.write(path, "    rack (3.3.0)\n")
      assert_equal "open", report(root, row).first["status"]
    end
  end

  def test_shared_input_and_unknown_claims
    Dir.mktmpdir do |root|
      row = { "subject" => "Cart#total", "kind" => "rule", "at" => "cart.rb:7", "what" => "price is untyped" }
      hand = { "agree" => 0, "of" => "Cart#total", "message" => "unknown" }
      rows = report(root, hand, row, row.merge("subject" => "Cart#tax"), hand.merge("of" => "Cart#size"))
      assert_equal [2, 1], rows.map { _1["count"] }
      assert_equal %w[application unknown], rows.map { _1["source"] }
    end
  end

  def test_the_command_reads_a_shop_signature
    Dir.mktmpdir do |dir|
      files = {
        "shop.gemspec" => 'Gem::Specification.new { |s| s.name = "shop"; s.version = "1"; s.summary = "Shop"; s.authors = ["Shop"]; s.files = ["lib/cart.rb"] }',
        "lib/cart.rb" => "class Cart\n  def price(*args) = 1\nend\n",
        "sig/hand/cart.rbs" => "class Cart\n  def price: () -> String\n           | (untyped) -> Integer\nend\n",
        "Steepfile" => "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true\n"
      }
      files.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      generated = File.join(dir, "sig/sigfactory")
      FileUtils.mkdir_p(generated)
      pinned = File.join(generated, "saved.rbs")
      File.write(pinned, Sigfactory::Signatures::HEADER + "# fixed before analysis\n")
      snapshot = -> { Dir[File.join(generated, "**/*")].select { File.file?(_1) }.to_h { [_1, File.binread(_1)] } }
      before = snapshot.call
      status, out, err = Shop.sigfactory(dir, "assumed", "--roots", "--json")
      assert_equal before, snapshot.call
      assert_equal 0, status, err
      rows = out.lines.map { JSON.parse(_1) }
      items = rows.flat_map { _1.fetch("declarations", []) }.uniq
      assert_equal [[2, "String"], [3, "Integer"]], items.map { _1.values_at("line", "type") }.sort
      assert items.all? { _1["column"].is_a?(Integer) }

      status, out, err = Shop.sigfactory(dir, "assumed", "--roots", "--json", "--with-inputs")
      assert_equal 0, status, err
      assert_equal before, snapshot.call
      combined = JSON.parse(out)
      assert_equal rows, combined.fetch("roots")
      { "assumed" => [], "leaks" => ["--leaks"] }.each do |key, args|
        status, raw, err = Shop.sigfactory(dir, "assumed", "--json", *args)
        assert_equal 0, status, err
        assert_equal raw.lines.map { JSON.parse(_1) }, combined.fetch(key)
      end
      refute_empty combined.fetch("leaks")

      before = snapshot.call
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = false\n")
      status, out, = Shop.sigfactory(dir, "assumed", "--roots", "--json", "--with-inputs")
      assert_equal 2, status
      assert_equal before, snapshot.call
      assert_empty out

      File.rename(File.join(dir, "sig/hand/cart.rbs"), File.join(dir, "cart.rbs"))
      status, out, err = Shop.sigfactory(dir, "assumed", "--roots", "--json", "--with-inputs")
      assert_equal 0, status, err
      assert_empty JSON.parse(out).fetch("leaks")
    end
  end

  def test_inputs_require_a_whole_project_json_report
    Dir.mktmpdir do |dir|
      [[], ["--json"], ["--roots"], %w[--leaks --json], %w[--roots --json sig/hand]].each do |args|
        status, out, = Shop.sigfactory(dir, "assumed", "--with-inputs", *args)
        refute_equal 0, status
        assert_empty out
      end
    end
  end

  def test_coverage_does_not_hide_another_overload
    Dir.mktmpdir do |root|
      hand = { "agree" => 0, "of" => "Cart#tax", "message" => "unknown",
               "path" => "cart.rbs", "line" => 2, "column" => 8, "type" => "String" }
      leak = { "subject" => "Cart#tax", "kind" => "rule", "what" => "unknown",
               "path" => "cart.rbs", "line" => 2, "column" => 8, "type" => "String" }
      other = hand.merge("column" => 21)
      rows = report(root, hand, other, leak, leak)
      assert_equal rows, report(root, leak, other, hand)
      assert_equal [8, 21], rows.flat_map { _1.fetch("declarations") }.map { _1.fetch("column") }.sort
      assert_equal [21], rows.find { _1["kind"] == "hand" }.fetch("declarations").map { _1.fetch("column") }
    end
  end

  def test_shared_summary_maps_each_leak_to_its_original_root
    Dir.mktmpdir do |root|
      reader = Sigfactory::PremiseRoots.new(root)
      reader.add("method" => "Cart#save", "assumed" => "one caller")
      sites = %w[cart.rb:2 cart.rb:3 cart.rb:2]
      sites.each_with_index do |site, index|
        reader.add("path" => "cart.rbs", "line" => index + 1, "column" => 7,
                   "subject" => "item of Cart#save", "kind" => "rule", "type" => "String",
                   "at" => site, "what" => "the value passed at #{site} is untyped")
      end
      json = reader.lines(json: true)
      lines = reader.lines(json: false)
      assert_equal 2, lines.size
      assert_includes lines.first, "one caller"
      assert_includes lines.last, "3 leaks at 2 places"
      assert_includes lines.last, "[--leaks --json lines 1-3]"
      original = json.map { JSON.parse(_1) }
      refs = original.each_index.select { original[_1]["kind"] == "rule" }.map { _1 + 1 }
      assert_includes lines.last, "[--roots --json lines #{Sigfactory::Leaks.ranges(refs)}]"
      assert_equal 2, refs.size
      assert_equal 2, refs.map { original[_1 - 1]["id"] }.uniq.size
      sites.each_with_index do |site, i|
        item = original.find { _1["site"] == site }
        assert_includes item["declarations"].map { _1.values_at("path", "line", "column") }, ["cart.rbs", i + 1, 7]
      end
      assert_equal json, reader.lines(json: true)
    end
  end

  def test_an_unlocated_overload_keeps_both_columns_and_counts_the_name_once
    Dir.mktmpdir do |root|
      text = "class Cart\n  def tax: () -> String | (untyped) -> String\nend\n"
      claims = Sigfactory::HandLines.claims("cart.rbs" => text)
      reader = Sigfactory::PremiseRoots.new(root)
      claims.each { reader.declare(_1) }
      reader.add("path" => "cart.rbs", "line" => 2, "type" => "String",
                 "subject" => "the result of Cart#tax", "kind" => "unread", "what" => "unknown")
      item = JSON.parse(reader.lines(json: true).fetch(0))
      assert_equal 1, item.fetch("count")
      assert_equal [17, 39], item.fetch("declarations").map { _1.fetch("column") }.sort
      assert_equal 2, reader.lines(json: false).first.scan("cart.rbs:2:").size
    end
  end
end
