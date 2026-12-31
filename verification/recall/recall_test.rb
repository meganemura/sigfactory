# frozen_string_literal: true

# A share of found mistakes is only worth reading if each mistake is one
# small change, the app is put back after it, and an outcome is read from
# what the tests printed. The texts here are invented.
require "minitest/autorun"
require "tmpdir"
require "hegel"
require_relative "recall"

class RecallTest < Minitest::Test
  include Hegel::Syntax::Methods

  SHOP = <<~RUBY
    class Order < ApplicationRecord
      def summary(customer, coupon = nil)
        label = customer&.name || "guest"
        return if coupon.nil?
        line = Line.find(coupon.line_id)
        broadcast :sold, line.price, to: label if @open
        line.note.first!
      end
    end
  RUBY
  PAGE = <<~ERB
    <%# render nothing %>
    <h1>Größe <%= link_to @order.label, order_path(@order), class: "btn" %></h1>
    <% if @order.note.present? %><p><%= @order.note.strip %></p><% end %>
  ERB
  NAMES = Recall.names([[SHOP, false], [PAGE, true]])

  def places(text, erb)
    Recall.places(text, erb:, names: NAMES, random: Random.new(1))
  end

  def test_every_kind_has_a_place_and_each_place_changes_the_text_there_alone
    all = [[SHOP, false], [PAGE, true]].flat_map { |text, erb| places(text, erb).map { [text, erb, _1] } }
    assert_empty Recall::KINDS - all.map { _1.last.kind }
    Hegel.test(test_cases: 200, seed: 7) do |tc|
      text, erb, place = all.fetch(tc.draw(integers(min_value: 0, max_value: all.size - 1)))
      planted = Recall.planted(text, place)
      refute_equal text, planted
      assert planted.valid_encoding?
      assert Recall.tree(planted, erb:)
      assert_equal text.byteslice(0, place.from), planted.byteslice(0, place.from)
      assert planted.end_with?(text.byteslice(place.from + place.size..))
    end
  end

  def test_an_invented_name_is_one_the_app_spells_nowhere
    Hegel.test(test_cases: 100, seed: 3) do |tc|
      word = tc.draw(sampled_from(NAMES.words.keys))
      refute NAMES.words.key?(Recall.unknown(word, NAMES))
    end
  end

  def test_the_ruby_of_a_template_keeps_every_offset
    ruby = Recall.ruby_of(PAGE)
    assert_equal PAGE.bytesize, ruby.bytesize
    %w[link_to order_path @order.note.strip].each { assert_equal PAGE.b.index(_1), ruby.b.index(_1) }
    refute_includes ruby, "render"
  end

  def test_a_layout_that_yields_is_read
    assert Recall.tree("<body><%= yield :head %><%= yield if block_given? %></body>", erb: true)
    refute Recall.tree("yield", erb: false)
  end

  def test_one_seed_gives_one_plan_and_a_run_puts_each_file_back
    in_app do |app, dir|
      plan = Recall.plan(app, seed: 5, each: 2)
      assert_equal plan, Recall.plan(app, seed: 5, each: 2)
      before = Recall.sources(app)
      Recall.run(app, plan.first(3), "#{dir}/out", ["sh", "-c", "cat #{app}/app/order.rb #{app}/app/page.html.erb > $RECALL_OUT/seen"])
      assert_equal before, Recall.sources(app)
      plan.first(3).each { refute_equal before.values.join, File.read("#{dir}/out/#{_1["id"]}/seen") }
    end
  end

  def test_a_run_that_broke_off_is_taken_again
    in_app do |app, dir|
      plan = Recall.plan(app, seed: 5, each: 1).first(1)
      Recall.run(app, plan, "#{dir}/out", ["false"])
      assert_empty Recall.results(plan, "#{dir}/out", [], [])
      Recall.run(app, plan, "#{dir}/out", ["sh", "-c", "echo x > $RECALL_OUT/test.txt"])
      assert_equal ["boot"], Recall.results(plan, "#{dir}/out", [], []).map { _1["outcome"] }
    end
  end

  def test_a_file_is_put_back_when_the_run_is_cut_off
    in_app do |app, _|
      before = Recall.sources(app)
      assert_raises(Interrupt) { Recall.plant(app, Recall.plan(app, seed: 5, each: 1).first) { raise Interrupt } }
      assert_equal before, Recall.sources(app)
    end
  end

  def test_the_outcome_is_read_from_the_tests
    raised = "Error:\nOrderTest#test_a:\nNoMethodError: undefined method 'x' for nil\n    app/order.rb:3:in 'a'\n\nbin/rails test test/a.rb:1\n\n1 runs, 0 assertions, 0 failures, 1 errors, 0 skips\n"
    in_test = "Error:\nOrderTest#test_a:\nNoMethodError: undefined method 'x' for nil\n    test/order_test.rb:3:in 'a'\n\nbin/rails test test/a.rb:1\n\n1 runs, 0 assertions, 0 failures, 1 errors, 0 skips\n"
    assert_equal "raises", outcome(raised)
    assert_equal "wrong", outcome(in_test)
    assert_equal "wrong", outcome("Failure:\nOrderTest#test_a [test/a.rb:3]:\nExpected 1\n\n1 runs, 1 assertions, 1 failures, 0 errors, 0 skips\n")
    assert_nil outcome("1 runs, 1 assertions, 0 failures, 0 errors, 0 skips\n")
    assert_equal "boot", outcome("uninitialized constant Boosk (NameError)\n")
    assert_equal "boot", outcome("1 runs, 1 assertions, 0 failures, 0 errors, 0 skips\n", check: false)
  end

  def test_only_faults_are_in_the_share
    rows = %w[raises wrong same boot unsure].map { { "kind" => "method_unknown", "outcome" => _1, "found" => _1 != "wrong", "confirmed" => _1 == "raises" } }
    totals = Recall.totals(rows)
    assert_equal [1, 2, 50.0], totals["all"].values_at("found", "of", "percent")
    assert_equal [1, 1], totals["raises"].values_at("found", "of")
    assert_equal 1, totals["same_but_reported"]
    assert_equal 50.0, totals["average_of_kinds"]
  end

  def test_the_interval_holds_the_share
    Hegel.test(test_cases: 200, seed: 9) do |tc|
      all = tc.draw(integers(min_value: 1, max_value: 300))
      hits = tc.draw(integers(min_value: 0, max_value: all))
      low, high = Recall.wilson(hits, all)
      assert_operator low, :<=, hits.fdiv(all) + 1e-9
      assert_operator high, :>=, hits.fdiv(all) - 1e-9
    end
  end

  def test_a_test_that_fails_in_the_unchanged_app_says_nothing
    offline = "Error:\nDocsTest#test_clone:\nRuntimeError: no network\n    app/docs.rb:3:in 'clone'\n\nbin/rails test test/docs_test.rb:4\n\n"
    wrong = "Failure:\nOrderTest#test_total [test/order_test.rb:9]:\nExpected: 3\n  Actual: 2\n\nbin/rails test test/order_test.rb:7\n\n"
    usual = Recall.failed(offline).keys
    assert_equal ["DocsTest#test_clone"], usual
    assert_nil outcome("#{offline}2 runs, 2 assertions, 0 failures, 1 errors, 0 skips\n", usual:)
    assert_equal "wrong", outcome("#{offline}#{wrong}2 runs, 2 assertions, 1 failures, 1 errors, 0 skips\n", usual:)
    assert_equal "raises", outcome("#{offline}2 runs, 2 assertions, 0 failures, 1 errors, 0 skips\n")
  end

  def test_baseline_filter_keeps_new_failures_with_spaces_in_the_name
    old = "Failure:\nCartTest#test_: total [retail] [test/cart [legacy]/cart_test.rb:8]:\nExpected 1\n"
    new_failure = "Failure:\nCartTest#test_: total [trade] [test/cart_test.rb:9]:\nExpected 2\n"
    new_error = "Error:\nCartTest#test_: total after tax :\nNoMethodError: undefined method\n    app/cart.rb:4:in 'total'\n"
    usual = Recall.failed(old).keys
    assert_equal ["CartTest#test_: total [retail]"], usual
    assert_nil outcome("#{old.sub(':8]', ':11]')}1 runs, 1 assertions, 1 failures, 0 errors, 0 skips\n", usual:)
    assert_equal "wrong", outcome("#{old}#{new_failure}2 runs, 2 assertions, 2 failures, 0 errors, 0 skips\n", usual:)
    assert_equal "raises", outcome("#{old}#{new_error}2 runs, 1 assertions, 1 failures, 1 errors, 0 skips\n", usual:)
  end

  def test_minitest_errors_keep_labels_that_look_like_locations
    old = "Error:\nCartTest#test price [USD:1]:\nRuntimeError: unavailable\n    test/cart.rb:4\n"
    other = old.sub("USD:1", "USD:2").sub("test/cart.rb", "app/cart.rb")
    usual = Recall.failed(old).keys
    assert_equal ["CartTest#test price [USD:1]"], usual
    assert_equal "raises", outcome("#{old}#{other}2 runs, 0 assertions, 0 failures, 2 errors, 0 skips\n", usual:)
  end

  def test_score_needs_a_completed_baseline_even_when_it_has_no_findings
    Dir.mktmpdir do |dir|
      plan = "#{dir}/plan.jsonl"
      base = "#{dir}/base.jsonl"
      File.write(plan, JSON.generate(id: 1, kind: "argument_nil"))
      FileUtils.mkdir_p("#{dir}/1")
      File.write("#{dir}/1/done", "")
      File.write("#{dir}/1/test.txt", "1 runs, 0 assertions, 1 failures, 0 errors, 0 skips\n")
      finding = JSON.generate(path: "app/order.rb", id: "Ruby::NoMethod", message: "unknown method")
      File.write("#{dir}/1/check.jsonl", finding)
      score = -> { Recall.main(["score", plan, dir, "--base", base]) }

      assert_raises(Errno::ENOENT) { capture_io(&score) }
      File.write(base, JSON.generate(path: "app/other.rb", id: "Sigfactory::NotChecked", message: "stopped"))
      assert_raises(ArgumentError) { capture_io(&score) }
      File.write(base, [finding, JSON.generate(path: "app/other.rb", id: "Sigfactory::NotChecked", message: "stopped")].join("\n"))
      assert_raises(ArgumentError) { capture_io(&score) }
      File.write(base, "")
      assert_equal 1, JSON.parse(capture_io(&score).first).dig("all", "found")
      File.write(base, finding)
      assert_equal 0, JSON.parse(capture_io(&score).first).dig("all", "found")
    end
  end

  def test_a_stopped_check_is_not_a_detection
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p("#{dir}/1")
      File.write("#{dir}/1/done", "")
      File.write("#{dir}/1/test.txt", "1 runs, 0 assertions, 1 failures, 0 errors, 0 skips\n")
      File.write("#{dir}/1/check.jsonl", JSON.generate(path: "app/order.rb", id: "Sigfactory::NotChecked", message: "stopped"))
      error = assert_raises(ArgumentError) { Recall.results([{ "id" => 1 }], dir, [], []) }
      assert_includes error.message, "mistake 1"
      finding = { "path" => "app/order.rb", "id" => "Ruby::NoMethod", "message" => "unknown method" }
      File.open("#{dir}/1/check.jsonl", "a") { |file| file.puts "\n#{JSON.generate(finding)}" }
      assert_raises(ArgumentError) { Recall.results([{ "id" => 1 }], dir, [finding], []) }
    end
  end

  private

  def in_app
    Dir.mktmpdir do |dir|
      app = "#{dir}/shop"
      FileUtils.mkdir_p("#{app}/app")
      File.write("#{app}/app/order.rb", SHOP)
      File.write("#{app}/app/page.html.erb", PAGE)
      yield app, dir
    end
  end

  def outcome(text, check: true, usual: [])
    Dir.mktmpdir do |dir|
      File.write("#{dir}/test.txt", text)
      File.write("#{dir}/check.jsonl", "") if check
      Recall.tested(dir, usual)
    end
  end
end
