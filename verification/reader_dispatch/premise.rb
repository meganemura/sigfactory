# frozen_string_literal: true

require "test_helper"
require "digest"
require "json"
require "open3"
require "rbs"
require "set"

class LibraryPremiseReplay < Minitest::Test
  PREMISE = Sigfactory::Contracts::LIBRARY_VALUES
  APP = %w[zone_value now_value zone_again now_again].freeze

  def test_library_values
    assert_equal "1", ENV["SIGFACTORY_LEDGER"]
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      config = File.join(root, Sigfactory::Init::CONFIG)
      base = File.read(config) + "\nSigfactory.types_from_bodies = true\n"
      Probe.write(root, "app/models/clock_reader.rb", <<~SRC)
        class ClockReader
          def zone_value = Time.zone
          def now_value = Time.current
          def zone_again = zone_value
          def now_again = now_value
          def independent = 42
        end
      SRC
      trees = {}
      ledgers = {}
      %i[plain withdraw restore].each do |stage|
        off = stage == :withdraw
        File.write(config, base + (off ? "Sigfactory.does_not_hold #{PREMISE.dump}\n" : ""))
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        dir = File.join(root, "sig/sigfactory")
        trees[stage] = Dir.glob("**/*.rbs", base: dir).to_h do |path|
          [path, Digest::SHA256.file(File.join(dir, path)).hexdigest]
        end
        types = returns(dir, "time", :singleton, %w[zone current])
        types += returns(dir, "clock_reader", :instance, APP + ["independent"])
        pair = off ? %w[untyped untyped] : %w[::ActiveSupport::TimeZone ::ActiveSupport::TimeWithZone]
        assert_equal pair * 3 + ["::Integer"], types

        file = File.join(root, Sigfactory::Workspace::LEDGER)
        ledgers[stage] = read_rows(file)
        rows = ledgers.fetch(stage)
        affected = closure(rows)
        assert_equal off ? [] : APP.map { |name| "m:::ClockReader##{name}" }.sort,
                     affected.grep(/\Am:::ClockReader#/).sort
        assert_equal affected.size, certified_count(file, rows.size)
        unless affected.empty?
          assert_equal affected.size, matching_ids(file, rows, affected)
          if stage == :plain
            swapped = affected.to_a
            swapped[0] = "m:::ClockReader#independent"
            assert_equal affected.size - 1, matching_ids(file, rows, swapped)
          end
        end
        p [stage, rows.size, affected.size, affected.count { |id| typed?(rows.fetch(id)) }]
      end
      assert_equal trees[:plain], trees[:restore]
      assert_equal ledgers[:plain], ledgers[:restore]
      before = ledgers.fetch(:plain)
      after = ledgers.fetch(:withdraw)
      predicted = closure(before).select { |id| typed?(before.fetch(id)) }
      lost = before.keys.select { |id| typed?(before.fetch(id)) && !typed?(after.fetch(id)) }
      assert_equal predicted.sort, lost.sort
    end
  end

  private

  def certified_count(file, count)
    out, status = Open3.capture2e("bin/lean-run", "verification/lean/LedgerMain.lean", file, "assumed:#{PREMISE}")
    assert status.success?, out
    match = out.match(/^rows\t#{count}\nwithdrawn\t(\d+)\ncertified\ttrue$/)
    refute_nil match, out
    Integer(match[1])
  end

  # No original row reads these fresh leaves. Each leaf is withdrawn
  # exactly when its sole dependency is withdrawn. With equal totals,
  # matching every predicted ID therefore excludes any other ID.
  def matching_ids(file, rows, ids)
    assert_equal ids.size, ids.to_a.uniq.size
    layer = rows.values.map { |row| Integer(row.fetch("layer")) }.max + 1
    probe = "#{file}.probe"
    File.open(probe, "w") do |io|
      io.write(File.read(file))
      ids.each_with_index do |id, i|
        assert rows.key?(id)
        refute_match(/[,\n\t]/, id)
        io.puts ["probe:#{i}", layer, "[]", id, "method", "", ""].join("\t")
      end
    end
    certified_count(probe, rows.size + ids.size) - ids.size
  end

  def returns(dir, file, kind, names)
    decls = RBS::Parser.parse_signature(File.read(File.join(dir, "#{file}.rbs"))).last
    methods = decls.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    names.map do |name|
      found = methods.select { |m| m.kind == kind && m.name.to_s == name }
      assert_equal 1, found.size
      assert_equal 1, found.first.overloads.size
      found.first.overloads.first.method_type.type.return_type.to_s
    end
  end

  def read_rows(file)
    header, *body = File.readlines(file, chomp: true).map { |line| line.split("\t", -1) }
    body.to_h { |fields| [fields.first, header.zip(fields).to_h] }
  end

  def typed?(row)
    !["", "untyped"].include?(row.fetch("type"))
  end

  def closure(rows)
    affected = Set.new
    rows.sort_by { |_, row| Integer(row.fetch("layer")) }.each do |id, row|
      direct = JSON.parse(row.fetch("assumes_json")).include?("assumed:#{PREMISE}")
      affected << id if direct || row.fetch("deps").split(",").any? { |dep| affected.include?(dep) }
    end
    affected
  end
end
