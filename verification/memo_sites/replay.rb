# frozen_string_literal: true

# Run from the checkout under review with bundle exec ruby -Itest PATH.
require "test_helper"
require File.expand_path("verification/inference/memo_result", Dir.pwd)

class MemoSites < Minitest::Test
  def generate(source)
    Dir.mktmpdir do |root|
      Shop.copy(root)
      File.open("#{root}/config/sigfactory.rb", "a") { |f| f.puts "\nSigfactory.types_from_bodies = true" }
      File.write("#{root}/app/services/memo_box.rb", source)
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      File.read("#{root}/sig/sigfactory/memo_box.rbs")
    end
  end

  def test_memo_sites
    compare({ get: "s", other: 1 }, :str) do |separator|
      %(class MemoBox\n  def get; @x ||= "s"; end;#{separator}  def other; @y ||= 1; end\nend\n)
    end
  end

  def test_write_sites
    compare({ get: nil }, :null) do |separator|
      %(class MemoBox\n  def get\n    @x ||= nil; end;#{separator}  def reset; @x = 1; end\nend\n)
    end
  end

  def compare(expected, rhs)
    before = ENV["SIGFACTORY_IVAR_MEMO"]
    ENV["SIGFACTORY_IVAR_MEMO"] = "1"
    rows = []
    failures = []
    ["\n", " "].each do |separator|
      source = yield separator
      box = Module.new.module_eval(source + "MemoBox.new")
      assert_equal expected.values, expected.keys.map { box.public_send(_1) }
      rbs = generate(source)
      p [separator, rbs.lines.grep(/def (get|other|reset):/)]
      expected.each_key do |name|
        result = RBS::Parser.parse_signature(rbs).last.first.members.grep(RBS::AST::Members::MethodDefinition)
        type = result.find { _1.name == name }.overloads.first.method_type.type.return_type
        next if type.to_s == "untyped" && separator == " "

        begin
          rows << MemoResult.row(source, rbs, name)
        rescue ArgumentError
          failures << [separator, name, type.to_s]
        end
      end
    end
    MemoResult.verify(rows)
    # Even if the old slot is absent, the fixture RHS rules out Integer alone.
    error = assert_raises(RuntimeError) { MemoResult.verify([[[:null], [rhs], [:int]]]) }
    assert_match(/Lean rejected/, error.message)
    assert_empty failures
  ensure
    ENV["SIGFACTORY_IVAR_MEMO"] = before
  end
end
