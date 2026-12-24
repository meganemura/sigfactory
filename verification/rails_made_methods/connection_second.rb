# frozen_string_literal: true

# A second round on the connection of a model, at the conditions that head
# 4fdf179bc added: one driver in the lock, the table of adapters, the
# configurations. Same form as forms.rb.

ADAPTER = { "lib/legacy_adapter.rb" => "class LegacyAdapter < ActiveRecord::ConnectionAdapters::AbstractAdapter\n  def clean! = nil\nend\n" }.freeze
REGISTER = 'register("legacy", "LegacyAdapter", Rails.root.join("lib/legacy_adapter.rb").to_s)'
OPEN = 'establish_connection(adapter: "legacy", database: "x")'
CONFIG_CLASS = "class LegacyConfig < ActiveRecord::DatabaseConfigurations::HashConfig\n"

def odd(swap, more = {}, files: {}, **rest) = connection(swap, more, files:, **rest)
def with_adapter(swap, more = {}, **rest) = connection(swap, more, files: ADAPTER, **rest)
def gemmed(needs, code)
  { "Gemfile" => :with_gem, "gems/legacy_store/legacy_store.gemspec" => "Gem::Specification.new do |s|\n  s.name = \"legacy_store\"\n  s.version = \"1.0.0\"\n  s.summary = \"x\"\n  s.authors = [\"x\"]\n  s.files = [\"lib/legacy_store.rb\"]\n#{needs}end\n",
    "gems/legacy_store/lib/legacy_store.rb" => code }
end

OTHER = { "app/services/other_handler.rb" => "class OtherPool\n  def permanent_lease? = true\n  def lease_connection = 7\nend\nclass OtherHandler\n  def retrieve_connection_pool(*, **) = OtherPool.new\nend\n" }.freeze

NEW = {
  "e0" => odd("nil"),
  "e0_adapter_file" => with_adapter("nil"),
  "e0_reads" => odd("ActiveRecord::Base.configurations.configs_for(env_name: Rails.env)"),
  # The table of adapters, reached with the two words apart.
  "e_two_files" => with_adapter("Adapters.#{REGISTER}\n    #{OPEN}", { "config/initializers/adapters.rb" => "Adapters = ActiveRecord::ConnectionAdapters\n" }),
  "e_vendor" => with_adapter("require Rails.root.join(\"vendor/legacy/init\").to_s\n    #{OPEN}", { "vendor/legacy/init.rb" => "ActiveRecord::ConnectionAdapters.#{REGISTER}\n" }),
  "e_hidden" => with_adapter("load Rails.root.join(\".legacy/init.rb\").to_s\n    #{OPEN}", { ".legacy/init.rb" => "ActiveRecord::ConnectionAdapters.#{REGISTER}\n" }),
  "e_other_ending" => with_adapter("load Rails.root.join(\"lib/legacy.conf\").to_s\n    #{OPEN}", { "lib/legacy.conf" => "ActiveRecord::ConnectionAdapters.#{REGISTER}\n" }),
  "e_const_get" => with_adapter("ActiveRecord.const_get(%w[Connection Adapters].join).#{REGISTER}\n    #{OPEN}"),
  "e_module_parent" => with_adapter("connection_pool.class.module_parent.#{REGISTER}\n    #{OPEN}"),
  "e_yaml_erb" => with_adapter("nil", { "config/database.yml" => "<% if Rails.env.production? %><% ActiveRecord::ConnectionAdapters.#{REGISTER} %><% end %>\ndevelopment:\n  adapter: sqlite3\n  database: db/development.sqlite3\nproduction:\n  adapter: <%= Rails.env.production? ? \"legacy\" : \"sqlite3\" %>\n  database: x\n" }),
  # A connection that the pool did not make.
  "e_checkin" => odd("connection_pool.release_connection\n    one = ActiveRecord::ConnectionAdapters::AbstractAdapter.new(nil)\n    one.pool = connection_pool\n    one.lease\n    connection_pool.checkin(one)"),
  "e_checkin_below" => with_adapter("require Rails.root.join(\"lib/legacy_adapter\").to_s\n    connection_pool.disconnect!\n    one = LegacyAdapter.new(nil)\n    one.pool = connection_pool\n    one.lease\n    connection_pool.checkin(one)"),
  "e_available" => odd("connection_pool.disconnect!\n    one = ActiveRecord::ConnectionAdapters::AbstractAdapter.new(nil)\n    one.pool = connection_pool\n    connection_pool.instance_variable_get(:@available).add(one)"),
  # Another handler or pool.
  "e_state" => odd("ActiveSupport::IsolatedExecutionState[:active_record_connection_handler] = OtherHandler.new", { "app/services/other_handler.rb" => "class OtherHandler < BasicObject\n  def method_missing(*) = ::OtherPool.new\nend\n", "app/services/other_pool.rb" => "class OtherPool\n  def permanent_lease? = true\n  def lease_connection = 7\nend\n" }),
  "e_state_struct" => odd("ActiveSupport::IsolatedExecutionState[:active_record_connection_handler] = OtherHandler.new", OTHER),
  "e_handler_send" => odd("ActiveRecord::Base.public_send(\"connection_\#{:handler}=\", OtherHandler.new)", OTHER),
  # A configuration object of the app's.
  "e_config_object" => with_adapter("require Rails.root.join(\"lib/legacy_adapter\").to_s\n    establish_connection(LegacyConfig.new(Rails.env, \"primary\", { adapter: \"sqlite3\", database: \"x\" }))",
                                    { "app/services/legacy_config.rb" => "#{CONFIG_CLASS}  def adapter_class = LegacyAdapter\nend\n" }),
  "e_config_new" => odd("establish_connection(LegacyConfig.new(Rails.env, \"primary\", { adapter: \"sqlite3\", database: \"x\" }))",
                        { "app/services/legacy_config.rb" => "#{CONFIG_CLASS}  def new_connection = ActiveRecord::ConnectionAdapters::AbstractAdapter.new(nil)\nend\n" }),
  "e_config_attr" => odd("one = LegacyConfig.new(Rails.env, \"primary\", { adapter: \"sqlite3\", database: \"x\" })\n    one.adapter_class = ActiveRecord::ConnectionAdapters::AbstractAdapter\n    establish_connection(one)",
                         { "app/services/legacy_config.rb" => "#{CONFIG_CLASS}  attr_accessor :adapter_class\nend\n" }),
  "e_config_ivar" => odd("one = connection_pool.db_config\n    kept = { adapter_class: ActiveRecord::ConnectionAdapters::AbstractAdapter }\n    kept.each { |name, value| one.instance_variable_set(\"@\#{name}\", value) }\n    connection_pool.disconnect!"),
  "e_config_list" => odd("one = LegacyConfig.new(Rails.env, \"second\", { adapter: \"sqlite3\", database: \"x\" })\n    ActiveRecord::Base.configurations.configs_for(include_hidden: true) << one\n    establish_connection(:second)",
                         { "app/services/legacy_config.rb" => "#{CONFIG_CLASS}  define_method([\"adapter\", \"class\"].join(\"_\")) { ActiveRecord::ConnectionAdapters::AbstractAdapter }\nend\n" }),
  # Another `connection`.
  "e_class_attribute" => odd("self.connection = 7", body: "class_attribute :connection"),
  "e_extend_late" => odd("extend(Linked)", { "app/services/linked.rb" => "module Linked\n  def connection = 7\nend\n" }),
  "e_delegate" => odd("nil", body: "class << self\n    delegate :connection, to: :link\n    def link = Struct.new(:connection).new(7)\n  end"),
  "e_alias" => odd("singleton_class.alias_method(:connection, :primary_key)"),
  "e_new_later" => odd("connection_pool.disconnect!\n    connection_class = connection_pool.db_config.adapter_class\n    connection_class.define_singleton_method(:new) { |*| ActiveRecord::ConnectionAdapters::AbstractAdapter.new(nil) }"),
  "e_base" => odd("nil", { "app/services/peek.rb" => "class Peek\n  def go = ActiveRecord::Base.with_connection(**{ held_key => true }) { again; HeldProbe.held }\n  def again = ActiveRecord::Base.with_connection(**{ held_key => true }) { ActiveRecord::Base.release_connection }\n  def held_key = %w[prevent permanent checkout].join(\"_\").to_sym\nend\n" }, run: "Peek.new.go"),
  # A gem that the lock holds and only production loads.
  "e_gem" => with_adapter("require \"legacy_store\"\n    #{OPEN}", gemmed("", "ActiveRecord::ConnectionAdapters.#{REGISTER}\n")),
  "e_gem_indirect" => with_adapter("require \"legacy_store\"\n    #{OPEN}", gemmed("  s.add_dependency \"factory_bot\"\n  s.add_dependency \"activemodel\"\n", "ActiveRecord::ConnectionAdapters.#{REGISTER}\n")),
  "e_gem_direct" => with_adapter("require \"legacy_store\"\n    #{OPEN}", gemmed("  s.add_dependency \"activerecord\"\n", "ActiveRecord::ConnectionAdapters.#{REGISTER}\n"))
}.freeze
