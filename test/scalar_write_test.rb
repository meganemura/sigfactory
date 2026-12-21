# frozen_string_literal: true

require "test_helper"

class ScalarWriteTest < Minitest::Test
  def test_only_independent_writes_survive_a_changed_collection
    Dir.mktmpdir do |root|
      Probe.write(root, "sample.gemspec", 'Gem::Specification.new { |s| s.name = "sample" }')
      Probe.write(root, "lib/box.rb", <<~SOURCE)
        class Box
          def initialize
            @items = [1]
            @label = "ready"
          end
          def push(value)
            @items << value
            copy = @items
            @alias = copy
            @element = @items.last
            @items.each { |item| @block = item }
            @shared = "first"; @shared = copy.last
          end
          def label = @label
          def element = @element
          def from_block = @block
          def shared = @shared
          def copied = @alias
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      switch = "SIGFACTORY_SCALAR_WRITES"
      prior = ENV[switch]
      begin
        %w[0 1 0].each do |mode|
          ENV[switch] = mode
          status, out, err = Shop.sigfactory(root, "rbs")
          assert_equal 0, status, out + err
          text = File.read(File.join(root, "sig/sigfactory/box.rbs"))
          assert_equal mode == "1", text.include?("@label: ::String"), text
          refute_match(/@(items|alias|element|block|shared): (?!untyped)/, text)
          status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, status, out + err
        end
      ensure
        ENV[switch] = prior
      end
    end
  end
end
