# frozen_string_literal: true

require "test_helper"
require "open3"
require "tmpdir"

# The ledger is written only with its switch, follows a type through the
# rows it reads, and is what the Lean checker certifies.
class LedgerTest < Minitest::Test
  SOURCE = <<~RUBY
    class Box
      def initialize(n)
        @n = n
      end
      def n = @n
      def twice = n * 2
      def label = "x" + twice.to_s
      def raw = JSON.parse("1")
      def wrap = raw
      def self.make = new(1)
    end
  RUBY

  def project(root, ledger:, source: SOURCE)
    Probe.write(root, "box.gemspec", 'Gem::Specification.new { |s| s.name = "box" }')
    Probe.write(root, "lib/box.rb", source)
    status, _, err = Shop.sigfactory(root, "init")
    assert_equal 0, status, err
    File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
    saved = ENV.fetch("SIGFACTORY_LEDGER", nil)
    ledger ? ENV["SIGFACTORY_LEDGER"] = "1" : ENV.delete("SIGFACTORY_LEDGER")
    status, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, err
  ensure
    saved.nil? ? ENV.delete("SIGFACTORY_LEDGER") : ENV["SIGFACTORY_LEDGER"] = saved
  end

  def rows(root)
    head, *lines = File.readlines(File.join(root, ".sigfactory/ledger.tsv"), chomp: true).map { _1.split("\t", -1) }
    lines.to_h { |line| row = head.zip(line).to_h; [row.fetch("row_id"), row] }
  end

  def test_no_ledger_without_the_switch
    Dir.mktmpdir do |root|
      project(root, ledger: false)
      refute File.exist?(File.join(root, ".sigfactory/ledger.tsv"))
    end
  end

  def test_a_type_reads_the_rows_it_follows_from
    Dir.mktmpdir do |root|
      project(root, ledger: true)
      rows = rows(root)
      assert_equal ["sig:::Box.new"], JSON.parse(rows.fetch("p:::Box#initialize(n)").fetch("assumes_json"))
      assert_equal "p:::Box#initialize(n)", rows.fetch("v:::Box@n").fetch("deps")
      assert_equal "v:::Box@n", rows.fetch("m:::Box#n").fetch("deps")
      assert_equal "m:::Box#n", rows.fetch("m:::Box#twice").fetch("deps")
      assert_equal ["sig:::Integer#*"], JSON.parse(rows.fetch("m:::Box#twice").fetch("assumes_json"))
      assert_equal "m:::Box#raw", rows.fetch("m:::Box#wrap").fetch("deps")
      rows.each_value { |row| row.fetch("deps").split(",").each { assert_operator rows.fetch(_1).fetch("layer").to_i, :<, row.fetch("layer").to_i } }
      # raw loses its type first, and wrap reads it.
      assert_equal "m:::Box#raw\t1", File.readlines(File.join(root, ".sigfactory/ledger_roots.tsv"), chomp: true)[1].split("\t").first(2).join("\t")
    end
  end

  # A parameter reads the parameters of the method that passes it on,
  # or a withdrawal would leave a type standing.
  def test_a_parameter_reads_the_parameters_it_is_passed_from
    Dir.mktmpdir do |root|
      project(root, ledger: true, source: <<~RUBY)
        class Box
          def total = add(2)

          private

          def add(n) = plus(n)
          def plus(m) = m + 1
        end
        Box.new.total
      RUBY
      rows = rows(root)
      # The methods call each other's rows in a ring, so one group holds them.
      assert_equal rows.fetch("p:::Box#add(n)").fetch("deps"), rows.fetch("p:::Box#plus(m)").fetch("deps")
    end
  end

  def test_lean_reads_each_assumption_as_one_name
    skip "lean is not installed" unless system("lean", "--version", out: File::NULL, err: File::NULL)

    premise = "assumed:one, two\t\"three\"\n四"
    row = Sigfactory::Ledger::Row.new(id: "m:A#read", layer: 0, assumes: [premise, "other"],
                                       deps: [], kind: "method", type: "Integer", reason: nil)
    caller = row.with(id: "m:A#relay", layer: 1, assumes: [], deps: [row.id])
    text = Sigfactory::Ledger.tsv([row, caller])
    runner = File.expand_path("../bin/lean-run", __dir__)
    model = File.expand_path("../verification/lean/LedgerMain.lean", __dir__)
    Dir.mktmpdir do |root|
      path = File.join(root, "ledger.tsv")
      File.write(path, text)
      { premise => 2, "other" => 2, "assumed:one" => 0 }.each do |name, count|
        out, status = Open3.capture2e(runner, model, path, name)
        assert status.success?, out
        assert_includes out, "withdrawn\t#{count}\ncertified\ttrue"
      end
      [text.sub("assumes_json", "assumes"), text.sub(JSON.generate(row.assumes), "null")].each do |bad|
        File.write(path, bad)
        out, status = Open3.capture2e(runner, model, path, premise)
        refute status.success?, out
        refute_includes out, "certified\ttrue"
      end
    end
  end

  def test_lean_certifies_the_withdrawal
    skip "lean is not installed" unless system("lean", "--version", out: File::NULL, err: File::NULL)

    Dir.mktmpdir do |root|
      project(root, ledger: true)
      runner = File.expand_path("../bin/lean-run", __dir__)
      model = File.expand_path("../verification/lean/LedgerMain.lean", __dir__)
      out, status = Open3.capture2e(runner, model, File.join(root, ".sigfactory/ledger.tsv"), "sig:::Integer#*")
      assert status.success?, out
      # twice multiplies, and label reads twice.
      assert_includes out, "withdrawn\t2\ncertified\ttrue"
    end
  end
end
