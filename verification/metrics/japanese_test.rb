# frozen_string_literal: true

# The Japanese page says all that the English one says, with the same
# numbers, and each page leads to the other.
require "minitest/autorun"
require_relative "dashboard"

class JapaneseTest < Minitest::Test
  PARTS = { "lean" => 5, "contracts/shapes" => 3, "contracts/shared" => 2, "contracts/gems/devise" => 1 }.freeze

  def kpi(typed)
    { "types" => { "methods" => 100, "methods_typed" => typed }, "rename" => { "share_of_free" => 0.4 },
      "everything_on" => { "check_false" => 3, "check_places" => 10, "check_ungraded" => 1, "share_of_free" => 0.5 },
      "read" => { "ruby_files_read" => 9, "ruby_files" => 10 },
      "gamma" => { "unconditional" => 30, "conditional" => 10, "methods_typed" => 40 },
      "slots" => { "total" => 100, "typed" => typed,
                   "by_kind" => { "results" => { "total" => 50, "typed" => 20, "interface" => 2 }, "parameters" => { "total" => 30, "typed" => 6 }, "ivars" => { "total" => 20, "typed" => 4 } },
                   "gamma" => { "unconditional" => 20, "conditional" => 15 },
                   "causes" => (1..20).map { { "cause" => "The setter #{_1}", "untyped" => _1, "freed_alone" => _1 } } },
      "trust" => { "lean_theorems" => 11, "lean_theorems_by_part" => PARTS, "shipped_contracts" => 1, "shipped_contracts_by_gem" => { "devise" => 1 } },
      "shop_rbs" => shop("checked"), "verified_rbs" => shop("checked") }
  end

  def shop(status) = { "status" => status, "verified" => 2, "generated" => 20, "contracts" => 4, "registry" => 1, "interface" => 1 }

  def made(day, targets, pending: 0)
    Dashboard::Run.new(name: "2026-12-#{day}T0100Z-aaaaaaa", at: Time.utc(2026, 12, day, 1), sigfactory: "a" * 40, targets:, pending:)
  end

  def row(kpi, status: 0) = { "status" => status, "kpi" => kpi }

  def runs
    [made(10, { "codetriage" => row(kpi(40)), "lobsters" => row(kpi(30)) }),
     made(12, { "codetriage" => row(kpi(50)), "lobsters" => row(kpi(35)).merge("patch" => "1" * 12) }),
     made(13, { "codetriage" => row(kpi(60)).merge("scarp" => { "flags" => %w[--split-arguments] }), "lobsters" => row(nil, status: 1) }, pending: 1),
     made(14, { "codetriage" => row(kpi(60).merge("shop_rbs" => shop("failed"))), "lobsters" => row({}).merge("scarp" => { "flags" => [] }) }, pending: 2)]
  end

  def counts(typed, **more)
    count = { "typed" => typed, "total" => 40, "interface" => 3, "void" => 2 }
    %w[results parameters ivars total calls].to_h { [_1, count] }.merge("partial" => false).merge(more.transform_keys(&:to_s))
  end

  def samples
    whole = { "at" => "2026-12-14T01:00:00Z", "sha" => "b" * 40, "pin" => "c" * 40, "default" => counts(5), "body" => counts(9), "forms" => counts(12),
              "versions" => { "ruby" => "3.4.10", "rails" => "8.1.4", "rbs" => "4.3.0" }, "scarp_flags" => %w[--split-arguments], "init_cost" => { "seconds" => 30.2, "peak_kib" => 500_000 } }
    { "lobsters" => whole.merge("patch" => "1" * 12), "codetriage" => whole, "campfire" => whole.merge("body" => nil), "writebook" => whole.merge("default" => counts(5, partial: true)) }
  end

  def history
    line = ->(day, files, pin, patch = nil) do
      { "target" => "lobsters", "sha" => day.to_s * 20, "at" => "2026-12-#{day}T01:00:00Z", "pin" => pin * 40, "files" => files, "patch" => patch, "on" => counts(9), "off" => counts(5), "forms" => counts(12) }
    end
    found = Dashboard.coverage_runs([line.(11, 3, "d"), line.(12, 4, "d"), line.(13, 4, "e"), line.(14, 4, "e", "1" * 12),
                                     line.(15, 4, "e", "2" * 12), line.(16, 4, "e"), line.(17, 4, "e")].map { JSON.generate(_1) }.join("\n"))
    [*found[0..-2], found.last.with(pending: 1)]
  end

  # The page with all it can show, one with nothing measured, and one whose
  # newest run failed.
  def pages
    [Dashboard.page(runs, samples:, history:, preliminary: true), Dashboard.page([]), Dashboard.page(runs.first(3))]
  end

  def test_no_sentence_is_left_in_english
    missing = pages.flat_map { Japanese.page(_1).last }.uniq

    assert_empty missing, "add the Japanese of each to verification/metrics/page.ja.txt"
  end

  # sigfactory's rules derive a type. Lean proves rules about a model, so
  # the page must not call a typed place a theorem.
  def test_a_typed_place_is_derived_and_not_called_a_theorem
    english = pages.first
    japanese, = Japanese.page(english)

    refute_match(/\(a (?:conditional )?theorem\)/, english)
    refute_match(/\((?:条件つきの)?定理\)/, japanese)
    assert_includes english, %(<h3 id="derived">Derived is not proved</h3>)
    assert_includes japanese, "「導出した」は「証明した」ではない"
  end

  def test_the_numbers_and_the_places_are_the_same
    pages.each do |english|
      japanese, = Japanese.page(english)

      assert_equal english.scan(/ id="[^"]*"/), japanese.scan(/ id="[^"]*"/)
      assert_equal english.scan(/\d+(?:\.\d+)?%/).tally, japanese.scan(/\d+(?:\.\d+)?%/).tally
      assert_equal english.scan(%r{<[a-z][a-z0-9]*|</[a-z0-9]+>}).tally.except("<a", "</a>", "<br", "<strong", "</strong>", "<code", "</code>"),
                   japanese.scan(%r{<[a-z][a-z0-9]*|</[a-z0-9]+>}).tally.except("<a", "</a>", "<br", "<strong", "</strong>", "<code", "</code>")
    end
  end

  def test_each_page_leads_to_the_other_and_to_the_chats_in_its_language
    english = Dashboard.page([])
    japanese, = Japanese.page(english)

    assert_includes english, %(<a href="./ja/" lang="ja")
    assert_includes japanese, %(<html lang="ja">)
    assert_includes japanese, %(<a href="../" lang="en")
    assert_includes japanese, %(<a href="./" lang="ja" hreflang="ja" title="日本語" aria-current="true">)
    assert_includes japanese, %(href="../learn/ja/")
    refute_match(%r{="\./(?:learn|sigfactory|ja/)}, japanese)
  end

  def test_a_sentence_with_no_japanese_stays_whole_and_is_named
    words = Japanese.words("= Ruby\n\nCalls\n呼び出し\n\n{1} of {2}\n{1} / {2}\n\nSee <a1>the runs</a> and <a2>the rules</a>.\n<a2>ルール</a>と<a1>記録</a>を見る。\n")
    page = lambda { |text| Japanese.page("<p>#{text}</p>", words) }

    assert_equal ["<p>3 / 4</p>", []], page.("3 of 4")
    assert_equal ["<p>Calls of a new kind</p>", ["Calls of a new kind"]], page.("Calls of a new kind")
    assert_equal ["<p><b>Calls</b> now</p>", ["<b>Calls</b> now"]], page.("<b>Calls</b> now")
    assert_equal [%(<p><a href="r">ルール</a>と<a href="l">記録</a>を見る。</p>), []], page.(%(See <a href="l">the runs</a> and <a href="r">the rules</a>.))
    assert_equal [%(<p translate="no">Calls</p>), []], Japanese.page(%(<p translate="no">Calls</p>), words)
  end

  def test_each_string_of_the_words_for_the_demo_is_in_its_code
    demo = File.read(File.join(__dir__, "behavior.html"))

    assert_empty Japanese.words.script.keys.reject { demo.include?(_1) }
  end
end
