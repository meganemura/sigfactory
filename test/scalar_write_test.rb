# frozen_string_literal: true

require "test_helper"

class ScalarWriteTest < Minitest::Test
  def test_only_independent_writes_survive_a_changed_collection
    Dir.mktmpdir do |root|
      Probe.write(root, "sample.gemspec", 'Gem::Specification.new { |s| s.name = "sample" }')
      Probe.write(root, "lib/box.rb", <<~'SOURCE')
        class Box
          def initialize
            @items = [1]
            @label = "ready"
            @description = "first #{@items.first}"
            @mixed = "value #{@other = @items.last}"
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
          def description = @description
          def mixed = @mixed
          def other = @other
          def element = @element
          def from_block = @block
          def shared = @shared
          def copied = @alias
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      switch = "SIGFACTORY_SCALAR_WRITES"
      strings = "SIGFACTORY_STRING_WRITES"
      previous = ENV[strings]
      prior = ENV[switch]
      begin
        %w[00 10 11 00].each do |mode|
          ENV[switch] = mode[0]
          ENV[strings] = mode[1]
          status, out, err = Shop.sigfactory(root, "rbs")
          assert_equal 0, status, out + err
          text = File.read(File.join(root, "sig/sigfactory/box.rbs"))
          assert_equal mode[0] == "1", text.include?("@label: ::String"), text
          assert_equal mode == "11", text.include?("@description: ::String"), text
          refute_match(/@(items|alias|element|block|shared|mixed|other): (?!untyped)/, text)
          status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, status, out + err
        end
      ensure
        ENV[switch] = prior
        ENV[strings] = previous
      end
    end
  end
end
