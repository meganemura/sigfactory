# frozen_string_literal: true

require "minitest/autorun"
require "active_record"
require_relative "result_relay"

class RelayDatabase < ActiveRecord::Base
  self.abstract_class = true
end

class RelayParent < RelayDatabase
  has_many :relay_items do
    def add_rows
      insert_all([{id: 1}, {id: 2}], returning: [:id])
    end
  end
end

class RelayItem < RelayDatabase
end

class ResultRelayTest < Minitest::Test
  def snapshot(proxy, original)
    owner = proxy.method(:add_rows).owner
    chain = proxy.singleton_class.ancestors
    index = chain.index(owner)
    chain.take(index).each do |mod|
      refute_includes mod.instance_methods(false) + mod.private_instance_methods(false), :add_rows
    end
    id = owner.equal?(original) ? 1 : 2
    slots = Array.new(index, ".miss") + [".body #{id}"]
    [index, "[#{slots.join(",")}]"]
  end

  def test_proxy
    RelayDatabase.establish_connection(adapter: "sqlite3", database: ":memory:")
    db = RelayDatabase.connection
    db.create_table(:relay_parents)
    db.create_table(:relay_items) { |t| t.integer :relay_parent_id }
    proxy = RelayParent.create!.relay_items
    original = proxy.method(:add_rows).owner
    i, before = snapshot(proxy, original)
    assert_equal [1,2], proxy.add_rows.rows.flatten.sort
    RelayItem.delete_all
    proxy.singleton_class.prepend(Module.new do
      def add_rows
        super
        :replacement
      end
    end)
    j, after = snapshot(proxy, original)
    assert_equal :replacement, proxy.add_rows
    assert_equal [1,2], RelayItem.order(:id).pluck(:id)
    SelectorReplay.verify([
      "import ResultRelay", "open Lookup Sigfactory.ResultRelay",
      "#guard accepts #{before} #{i} 1",
      "#guard !accepts #{after} #{i} 1",
      "#guard accepts #{after} #{j} 2",
      *%w[tail followed].map do |frame|
        # Abstract the two observed completions by distinct tags.
        "#guard (observe #{before} id [.tail] [.#{frame}] (fun _ => .normal 0) (fun _ => .normal 0) == " \
          "observe #{after} id [.tail] [.#{frame}] (fun _ => .normal 0) (fun _ => .normal 0)) == #{frame == 'followed'}"
      end
    ])
  ensure
    RelayDatabase.connection_pool.disconnect!
  end
end
