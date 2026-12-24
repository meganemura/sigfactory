# frozen_string_literal: true

require "test_helper"

# The name that a test gives a stand-in runs no method, so a method that the
# class alone calls still starts with the variable written.
class StubbedNamesTest < Minitest::Test
  CRATE = <<~RUBY
    class Crate
      def run
        @label = "large"
        pack
      end

      def pack
        weigh
        @label.upcase
      end

      def clear
        @label = nil
      end

      private

      def weigh = @label.size
    end
  RUBY

  def test_a_name_that_a_stub_takes
    held = { "a stub" => "Crate.any_instance.expects(:pack)", "a spy" => "Crate.any_instance.stubs(:pack).returns(1)" }
    open = { "a send" => "Crate.new.public_send(:pack)", "a name kept" => "NAME = :pack", "a call" => "Crate.new.pack",
             "a stand-in of its own" => "class Object\n  def expects(name) = send(name)\nend\nCrate.new.expects(:pack)" }
    refused = held.merge(open).map { |name, line| Thread.new { [name, refusals(line)] } }.to_h(&:value)
    assert_equal held.transform_values { [] }, refused.slice(*held.keys)
    open.each_key { assert_equal [9, 18], refused.fetch(_1), _1 }
  end

  private

  def refusals(line)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "crates.gemspec" => "Gem::Specification.new { |s| s.name = %(crates) }",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/crate.rb" => CRATE, "lib/crate_stub.rb" => "class CrateStub\n  def call = Crate.new.run\nend\n#{line}\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      Shop.sigfactory(root, "check", "--no-baseline")[1].lines.grep(%r{\Alib/crate\.rb.*\[error\]}).map { |row| row[/:(\d+):/, 1].to_i }.uniq
    end
  end
end
