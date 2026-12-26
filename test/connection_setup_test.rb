# frozen_string_literal: true

# What an app's configure_connection may hold and still leave the types of
# the columns to the schema file. test/schema_file_test.rb boots an app with
# one of each.

require "minitest/autorun"
require "sigfactory/booted/connection_setup"

class ConnectionSetupTest < Minitest::Test
  SHOWN = [
    "",
    "execute(\"PRAGMA cache_size = 100\")",
    "raw_connection.execute(\"PRAGMA busy_timeout = \#{Integer === 1 ? 1 : 2}\")".sub("Integer === 1", "@config[:slow]"),
    "@raw_connection.busy_timeout(ENV.fetch(\"WAIT\", 5).to_i) if @config[:wait]",
    "@raw_connection.define_function_with_flags(\"fold\", FLAGS) { |text| text&.downcase(:fold) }",
    "raw_connection.create_function(\"price\", 1) { |fn, id| fn.result = Item.price_for(id:).to_f }",
    "raw_connection.create_aggregate(\"total\", 1) { step { |fn, n| fn[:n] = (fn[:n] || 0) + n }; finalize { |fn| fn.result = fn[:n] } }",
    "wait = self.class.type_cast_config_to_integer(@config[:wait]); raw_connection.busy_handler { |n| sleep(0.1) if n < wait }"
  ].freeze

  UNSHOWN = [
    "return if @config[:database] == \":memory:\"",
    "@late = 1",
    "prepare_types",
    "send(:prepare_types)",
    "self.prepare_types",
    "define_singleton_method(:type_map) { TYPES }",
    "def self.type_map = TYPES",
    "type_map.register_type(/varchar/i, TYPES)",
    "Types.fetch(:late)",
    "late = Types",
    "connection = raw_connection",
    "execute(\"CREATE TEMP TABLE items (name integer)\")",
    "execute(STATEMENT)",
    "execute(\"PRAGMA cache_size = 100\") { type_map }",
    "raw_connection.execute_batch(\"PRAGMA a = 1; CREATE TEMP TABLE items (name integer)\")",
    "raw_connection.instance_exec(1) { 1 }",
    "raw_connection.create_function(\"late\", 0, &method(:late))",
    "raw_connection.create_function(\"late\", 0) { |fn| extend(Late) }",
    "raw_connection.create_function(\"late\", 0) { |fn| self.class.prepend(Late) }",
    "raw_connection.create_function(\"late\", 0) { |fn| @type_map = nil }",
    "raw_connection.create_function(\"late\", 0) { |fn| fn.result = binding }",
    "raw_connection.create_function(\"late\", 0) { |fn = type_map| 1 }",
    "raw_connection.create_function(\"late\", 0) { |fn| def type_map = 1 }",
    "raw_connection.create_function(\"late\", 0) { |fn| ActiveRecord::Base.lease_connection.extend(Late) }",
    "raw_connection.create_function(@late = 1, 0) { 1 }",
    "if @config[:late] then prepare_types end",
    "begin; prepare_types; end"
  ].freeze

  def test_a_set_up_of_the_list_is_shown
    SHOWN.each { |body| assert_nil reason("super\n#{body}"), body }
  end

  def test_anything_else_is_named
    UNSHOWN.each { |body| assert_match(/\Aline 3 holds /, reason("super\n#{body}").to_s, body) }
  end

  def test_super_comes_first
    ["execute(\"PRAGMA a = 1\")", "execute(\"PRAGMA a = 1\")\nsuper", "super { type_map }", "super()"].each do |body|
      assert_equal "it does not call super first", reason(body), body
    end
    assert_equal "it calls super nowhere", reason("")
  end

  # A def made from a string, or by define_method, is not on the line.
  def test_a_def_that_the_line_does_not_hold_is_not_read
    assert_equal "no def of it stands there", Sigfactory::ConnectionSetup.reason("define_method(:configure_connection) { super() }\n", 1, :configure_connection)
  end

  private

  def reason(body) = Sigfactory::ConnectionSetup.reason("def configure_connection\n#{body}\nend\n", 1, :configure_connection)
end
