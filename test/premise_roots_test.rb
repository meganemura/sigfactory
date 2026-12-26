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
        "lib/cart.rb" => "class Cart\n  def price = 1\nend\n",
        "sig/hand/cart.rbs" => "class Cart\n  def price: () -> String\nend\n",
        "Steepfile" => "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true\n"
      }
      files.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, out, err = Shop.sigfactory(dir, "assumed", "--roots", "--json")
      assert_equal 0, status, err
      assert out.lines.map { JSON.parse(_1) }.any? { |item| item["subjects"].any? { _1.include?("price") } }
    end
  end
end
