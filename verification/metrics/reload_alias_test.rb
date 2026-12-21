# frozen_string_literal: true

require "minitest/autorun"
require_relative "reload_alias"
require_relative "relation_first"

class ReloadAliasTest < Minitest::Test
  module Caller
    def observe(scope, held)
      record = held
      reader = scope
      answer = view(scope, held)
      [answer, [record.marker, reader.first&.marker]]
    end
  end

  class Before
    include Caller
    def view(scope, held)
      result = begin
        scope.reset.first!
      rescue ActiveRecord::RecordNotFound
        nil
      end
      [result&.marker]
    end
  end

  class After
    include Caller
    def view(scope, held)
      result = begin
        held.reload
      rescue ActiveRecord::RecordNotFound
        nil
      end
      [result&.marker]
    end
  end

  def test_dispatch
    nodes = Prism.parse_file(__FILE__).value.statements.body.last.body.body
    caller_source, before, after = nodes.take(3).map { _1.body.body.last.slice.freeze }
    old = ReloadAlias::Pin.new(Before.instance_method(:observe), Before.instance_method(:view), before, caller_source)
    new_pin = ReloadAlias::Pin.new(After.instance_method(:observe), After.instance_method(:view), after, caller_source)
    a, b = Before.new, After.new
    assert_equal :changed_pair, ReloadAlias.checked(a, b, old, new_pin)[:status]
    b.singleton_class.prepend(Module.new { def view(*) = [] })
    assert_equal :unverified, ReloadAlias.checked(a, b, old, new_pin)[:status]
    assert_equal :unverified, ReloadAlias.checked(a, After.new, old, nil)[:status]
    a.define_singleton_method(:observe) { |*| [] }
    assert_equal :unverified, ReloadAlias.checked(a, After.new, old, new_pin)[:status]
  end

  def test_held_aliases
    nodes = Prism.parse_file(__FILE__).value.statements.body.last.body.body
    caller_source, before, after = nodes.take(3).map { _1.body.body.last.slice }
    report = ReloadAlias.compare(before, after, caller_source)
    assert_equal :changed_pair, report[:status]
    unused = caller_source.sub("[record.marker, reader.first&.marker]", "[]")
    assert_equal :preserved_pair, ReloadAlias.compare(before, after, unused)[:status]
    ["reader = scope.dup", "reader = scope; sink(record)"].each do |change|
      assert_equal :unverified, ReloadAlias.compare(before, after, caller_source.sub("reader = scope", change))[:status]
    end
    FirstTrial.establish_connection(adapter: "sqlite3", database: ":memory:")
    FirstTrial.connection.create_table(:first_trials) { |t| t.integer :marker, null: false }
    report.fetch(:cases).each do |kind, diff|
      db = {missing: nil, same_marker: 5, different_marker: 6}.fetch(kind)
      left, right = [Before, After].map do |klass|
        FirstTrial.delete_all
        FirstTrial.create!(marker: db) if db
        scope = FirstTrial.order(:id)
        held = nil
        FirstTrial.transaction do
          db ? scope.update_all(marker: 5) : scope.insert_all([{marker: 5}])
          held = scope.first!
          raise ActiveRecord::Rollback
        end
        klass.new.observe(scope, held)
      end
      assert_equal left.first, right.first
      assert_empty diff[:returned]
      changes = %w[retained nextRead].each_with_index.filter_map { |k,i| k if left.last[i] != right.last[i] }
      assert_equal changes, diff[:aliases]
    end
  ensure
    FirstTrial.connection_pool.disconnect!
  end
end
