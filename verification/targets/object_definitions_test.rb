# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "object_definitions"

class ObjectDefinitionsTest < Minitest::Test
  def test_same_name_on_one_line_and_nested_definitions
    rows = ObjectDefinitions.scan(<<~RUBY)
      def self.x = true
      def x = false
      def @a.x = 1; def @b.x = nil
      def Thing.y(*args)
        def @c.z(*); end
        false
      end
    RUBY
    assert_equal [[3, 0], [3, 14], [4, 0], [5, 2]], rows.map { _1.values_at(:line, :column) }
    assert_equal %i[literal literal other empty], rows.map { _1[:result] }
    assert_equal [[], [], [:rest_parameter_node], [:rest_parameter_node]], rows.map { _1[:parameters] }
  end

  def test_counts_syntax_without_loading_the_project
    Dir.mktmpdir do |root|
      assert_raises(ArgumentError) { ObjectDefinitions.report(root) }
      %w[app lib test spec vendor].each do |folder|
        Dir.mkdir(File.join(root, folder))
        File.write(File.join(root, folder, "sample.rb"), "raise; def @client.secret(key, **nil) = read(key)")
      end
      assert_equal({ files: 4, definitions: 4, bodies: { call: 4 }, parameter_forms: { required_parameter_node: 4 } },
                   ObjectDefinitions.report(root))
    end
  end

  def test_invalid_ruby_does_not_count_as_zero
    assert_raises(ArgumentError) { ObjectDefinitions.scan("def @a.x(") }
  end
end
