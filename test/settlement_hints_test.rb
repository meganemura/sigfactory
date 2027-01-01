# frozen_string_literal: true

require "test_helper"

class SettlementHintsTest < Minitest::Test
  def test_returning_to_earlier_signatures_needs_the_same_notes_and_join_rules
    skip "scarp is not installed" unless Sigfactory::ScarpProject.available?

    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "Steepfile"), "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
      Dir.mkdir(File.join(dir, "sig"))
      Dir.mkdir(File.join(dir, "app"))
      File.write(File.join(dir, "app/box.rb"), "class Box\n  def label\n    @name.upcase\n  end\nend\n")
      signature = File.join(dir, "sig/box.rbs")
      write = ->(type) { File.write(signature, "class Box\n  @name: #{type}\n  def label: () -> untyped\nend\n") }
      write.call("Integer")
      project = Sigfactory::ScarpProject.new(dir)
      kept = {}
      read = lambda do
        project.reread
        project.settlement_hints(kept, every: false)
      end

      first = read.call
      assert_includes first.map(&:id), "Ruby::NoMethod"
      write.call("String")
      refute_includes read.call.map(&:id), "Ruby::NoMethod"
      write.call("Integer")
      assert_same first, read.call
      project.held_at("app/box.rb" => { 2 => ["@name", "String"] })
      refute_includes read.call.map(&:id), "Ruby::NoMethod"
      project.held_at({})
      assert_same first, read.call
      project.exact_joins(true)
      refute_same first, read.call
    end
  end
end
