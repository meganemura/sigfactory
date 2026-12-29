# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "incoming"

class IncomingTest < Minitest::Test
  def test_parameter_sources
    source = <<~RUBY
      class Shop
        def title(item) = item.name
        def show(x)
          title(x)
          y = find
          title(y)
          items.each { |entry| title(entry) }
          title(*items)
          title(x) || title(y)
        end
      end
    RUBY
    scan = Chain::Requirements.new
    scan.scan(Prism.parse(source).value)
    scan.build
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb", source)
      incoming = Chain::Incoming.new(scan, root)
      resolve = ->(line) { incoming.resolve("p:::Shop#title(item)", "app/shop.rb", line) }
      assert_equal :method_input, incoming.local(resolve.call(4))
      assert_equal :assignment, incoming.local(resolve.call(6))
      assert_equal :block_input, incoming.local(resolve.call(7))
      assert_equal :forwarded, resolve.call(8)
      assert_equal :ambiguous, resolve.call(9)
      assert_equal :file, incoming.resolve("p:::Shop#title(item)", "app/../other.rb", 1)
    end
  end
end
