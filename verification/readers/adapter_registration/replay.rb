# frozen_string_literal: true

# Run from each checkout with bundle exec ruby -Itest /path/to/replay.rb.
# The extension models a per-connection registration, not a specific gem.
require "test_helper"
require "open3"

class AdapterRegistration < Minitest::Test
  EXTENSION = <<~'SRC'
    require "active_record/connection_adapters/sqlite3_adapter"
    module LateMap
      private

      def configure_connection
        super
        @late_map = ActiveRecord::Type::TypeMap.new
        self.class.send(:initialize_type_map, @late_map)
        @late_map.register_type(/varchar/i, ActiveRecord::Type::Integer.new)
      end

      def type_map = @late_map || super
    end
    ActiveRecord::ConnectionAdapters::SQLite3Adapter.prepend(LateMap)
  SRC

  # An adapter borrowed from the pool can differ from a fresh adapter
  # even though the class and its instance method owners are unchanged.
  CHECKOUT = <<~'SRC'
    require "active_record/connection_adapters/sqlite3_adapter"
    ActiveRecord::ConnectionAdapters::SQLite3Adapter.set_callback(:checkout, :after) do |adapter|
      late = ActiveRecord::Type::TypeMap.new
      adapter.class.send(:initialize_type_map, late)
      late.register_type(/varchar/i, ActiveRecord::Type::Integer.new)
      adapter.define_singleton_method(:type_map) { late }
    end
  SRC

  # A memory-only setup cannot observe a registration for file-backed databases.
  FILE_ONLY = <<~'SRC'
    require "active_record/connection_adapters/sqlite3_adapter"
    module LateMap
      private

      def configure_connection
        super
        return if @config[:database] == ":memory:"
        late = ActiveRecord::Type::TypeMap.new
        self.class.send(:initialize_type_map, late)
        late.register_type(/varchar/i, ActiveRecord::Type::Integer.new)
        define_singleton_method(:type_map) { late }
      end
    end
    ActiveRecord::ConnectionAdapters::SQLite3Adapter.prepend(LateMap)
  SRC

  OBSERVE = <<~'SRC'
    require_relative "config/environment"
    Rails.application.eager_load!
    ActiveRecord::Base.with_connection do |c|
      c.select_value("SELECT 1")
      column = c.columns(:customers).find { |x| x.name == "name" }
      record = Customer.create!(name: "42").reload
      p [column.type, Customer.type_for_attribute("name").type, record.name]
    end
  SRC

  def test_file_only = compare(FILE_ONLY)
  def test_standard = compare(nil)
  def test_connection_registration = compare(EXTENSION)
  def test_pool_checkout = compare(CHECKOUT)

  def compare(custom)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      Probe.write(root, "config/initializers/map.rb", custom) if custom
      out, err, ok = Bundler.with_unbundled_env do
        Open3.capture3(RbConfig.ruby, "-e", OBSERVE, chdir: root)
      end
      assert ok.success?, err
      expected = custom ? [:integer, :integer, 42] : [:string, :string, "42"]
      assert_equal expected.inspect, out.lines.last.strip

      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      rows = File.readlines(File.join(root, "sig/sigfactory/customer.rbs"))
      getter = rows.grep(/^  def name:/).map(&:strip)
      p [expected, getter]
      assert_equal ["def name: () -> ::#{expected.last.class}"], getter
    end
  end
end
