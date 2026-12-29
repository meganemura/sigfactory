# frozen_string_literal: true

require "json"
require_relative "../../lib/sigfactory"
require_relative "../../test/shop_facts"

# Compare clean copies without loading a test file or relying on a saved baseline.
module ShopChange
  extend self

  MODEL = "app/models/shipping_label.rb"
  TEST = "test/models/shipping_label_test.rb"
  EXPECTED = [[MODEL, 7], [TEST, 4]].freeze
  SAFE = [[MODEL, 11], [TEST, 8]].freeze
  SOURCE = <<~SOURCE
    class ShippingLabel
      def code
        "READY"
      end

      def display
        code.upcase
      end

      def safe_display
        code&.upcase
      end
    end
  SOURCE
  TEST_SOURCE = <<~SOURCE
    require "test_helper"
    class ShippingLabelTest < ActiveSupport::TestCase
      def test_label
        ShippingLabel.new.code.upcase
      end

      def test_safe_label
        ShippingLabel.new.code&.upcase
      end
    end
  SOURCE

  def check(dir, changed:)
    ShopFacts.lay_shop(dir)
    FileUtils.cp(ShopFacts.database, File.join(dir, ShopFacts::DATABASE))
    File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true\nSigfactory.check_tests = true" }
    source = changed ? SOURCE.sub('"READY"', 'rand(2).zero? ? "READY" : nil') : SOURCE
    File.write(File.join(dir, MODEL), source)
    File.write(File.join(dir, TEST), TEST_SOURCE)
    root = ShopFacts::ROOT
    env = { "SIGFACTORY_ALLOW_BOOT" => "1", "RAILS_ENV" => "development", "DATABASE_URL" => nil }
    out, status = Open3.capture2(env, RbConfig.ruby, "-I#{root}/lib", "#{root}/exe/sigfactory",
      "check", "--json", "--no-baseline", chdir: dir)
    raise "check failed" unless [0, 1].include?(status.exitstatus)

    rows = out.lines.map { JSON.parse(_1) }
    raise "empty failure" if rows.empty? && !status.success?
    signature = File.read(File.join(dir, "sig/sigfactory/shipping_label.rbs"))
    result = signature.lines.find { _1.start_with?("  def code:") }
    raise "missing code type" unless result&.include?("::String")
    raise "wrong optionality" unless (result.include?("nil") || result.include?("::String?")) == changed

    assumptions, checked = Open3.capture2(env, RbConfig.ruby, "-I#{root}/lib", "#{root}/exe/sigfactory",
      "assumed", "--json", TEST, chdir: dir)
    raise "assumption check failed" unless checked.success?

    risks = assumptions.lines.map { JSON.parse(_1) }.select { _1["path"] == TEST && _1["id"] == "Ruby::NoMethod" }
    [rows, risks]
  end

  def report(rows)
    raise "incomplete check" if rows.any? { _1.fetch("id") == "Sigfactory::NotChecked" }

    local, other = rows.partition { [MODEL, TEST].include?(_1.fetch("path")) }
    detected, unexpected = local.partition do |row|
      EXPECTED.include?(row.fetch_values("path", "line")) &&
        row.fetch("id") == "Ruby::NoMethod" && row.fetch("message").include?("upcase")
    end
    { detected: detected.map { _1.fetch_values("path", "line") }.sort,
      safe_findings: local.count { SAFE.include?(_1.fetch_values("path", "line")) },
      unexpected:, outside_probe: other.size }
  end
end

if $PROGRAM_NAME == __FILE__
  Dir.mktmpdir do |root|
    outside = []
    before, after = [false, true].map do |changed|
      rows, risks = ShopChange.check(File.join(root, changed ? "after" : "before"), changed:)
      summary = ShopChange.report(rows + risks)
      summary[:test_premises] = risks.map { _1.fetch_values("path", "line", "message") }
      outside << rows.reject { [ShopChange::MODEL, ShopChange::TEST].include?(_1.fetch("path")) }.tally
      puts JSON.generate(changed:, **summary)
      summary
    end
    abort "unrelated diagnostics changed" unless outside.first == outside.last
    abort "unexpected finding" unless [before, after].all? { _1[:unexpected].empty? }
    abort "baseline finding" unless before[:detected].empty?
    abort "missing or duplicate finding" unless after[:detected] == ShopChange::EXPECTED
  end
end
