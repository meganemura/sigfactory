# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# An agent copies the line that sigfactory shows for a method, with the name
# of a generated interface in it. The interface then stays as it was, for the
# copied line and for every other parameter that has it.
class HeldInterfacesTest < Minitest::Test
  Interfaces = Sigfactory::Interfaces
  Declarations = Sigfactory::Declarations

  DESK = <<~RUBY
    class Desk
      def show(book) = book.title.to_s
      def list(book, count) = [book.title, count].inspect
      def mark(page) = [page.number].inspect
    end
  RUBY
  # One line takes the parameter that shares its interface with another, and
  # one the only parameter that has it.
  COPIED = <<~RBS
    class Desk
      def list: (::Sigfactory::_Needs_title book, ::Integer count) -> ::String
      def mark: (::Sigfactory::_Needs_number page) -> ::String
    end
  RBS

  def test_a_copied_name_takes_no_interface_away
    plain(DESK) do |dir|
      before, needs = written(dir)
      assert_equal "(::Sigfactory::_Needs_title book)", before.fetch("show")
      Probe.write(dir, "sig/desk.rbs", COPIED)
      2.times { assert_equal [before.slice("show"), needs], written(dir) }
      status, out, = Shop.sigfactory(dir, "check")
      assert_equal [0, ""], [status, out]
    end
  end

  # A caller that hands the copied line a value with no such method is
  # refused, and the lines of the others stay.
  def test_a_copied_name_still_asks_its_callers
    plain("#{DESK}class Clerk\n  def go = Desk.new.list(1, 2)\nend\n") do |dir|
      written(dir)
      Probe.write(dir, "sig/desk.rbs", COPIED)
      assert_equal "(::Sigfactory::_Needs_title book)", written(dir).first.fetch("show")
      status, out, = Shop.sigfactory(dir, "check")
      assert_equal 1, status
      assert_match(/title/, out)
    end
  end

  def test_a_held_interface_keeps_its_name_and_its_number
    held = { ["valid_p"] => "_Needs_valid_p", ["gone"] => "_Needs_gone_2" }
    decisions = [["valid?"], ["valid_p"], ["gone"], ["name"]].map { decision(_1) }
    assert_equal held.merge(["valid?"] => "_Needs_valid_p_2", ["name"] => "_Needs_name"), Interfaces.names(decisions, held)
    assert_equal held, Interfaces.names([], held)
  end

  def test_the_interfaces_that_the_files_name
    needs = Interfaces.declarations({ %w[[] self?] => "_Needs_index_and_self_p", ["name"] => "_Needs_name", ["size"] => "_Needs_size", ["to_s"] => "_Needs_to_s" }, opened: true)
    own = "class Desk\n  def a: (Sigfactory::_Needs_index_and_self_p, ::Sigfactory::_Needs_size, ::Sigfactory::_Needs_lost) -> void\nend\nmodule Sigfactory\n  interface _Needs_size\n  end\nend\n"
    held = lambda do |text|
      Dir.mktmpdir do |dir|
        Probe.write(dir, "sig/desk.rbs", own)
        Probe.write(dir, "sig/sigfactory/_needs.rbs", text) if text
        Declarations.held_interfaces(dir)
      end
    end
    assert_equal({ %w[[] self?] => "_Needs_index_and_self_p" }, held.call(needs), "neither one that the app declares nor one that no file has")
    assert_empty held.call(nil)
    assert_empty held.call("<<<<<<< ours\n")
  end

  private

  def decision(asks)
    Interfaces::Decision.new(owner: "::Desk", method: "show", parameter: "book", asks:, passes: [], body: "interface", given: [], block: false, path: "lib/desk.rb", line: 2, reason: nil, kept: false)
  end

  def plain(ruby)
    Dir.mktmpdir do |dir|
      Probe.write(dir, "desk.gemspec", "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"0\"; s.summary = \"d\"; s.authors = [\"d\"] }\n")
      Probe.write(dir, "Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      Probe.write(dir, "config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      Probe.write(dir, "lib/desk.rb", ruby)
      yield dir
    end
  end

  # What each method takes, and the file of the interfaces.
  def written(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    taken = File.read(File.join(dir, "sig/sigfactory/desk.rbs"))[/^class ::Desk$.*?^end/m].to_s.scan(/def (\w+): (\(.*?\))/).to_h
    [taken, File.read(File.join(dir, "sig/sigfactory/_needs.rbs"))]
  end
end
