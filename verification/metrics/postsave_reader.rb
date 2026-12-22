# frozen_string_literal: true

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:parents) { |t| t.boolean :visible, default: true, null: false }
  create_table(:children) { |t| t.references :parent, null: false, foreign_key: true }
end

class Parent < ActiveRecord::Base
  default_scope { where(visible: true) }
end

class Child < ActiveRecord::Base
  belongs_to :parent, optional: false
  attr_accessor :effect
  after_save do
    case effect
    when :clear then self.parent = nil
    when :hide, :hide_reset
      parent.update!(visible: false)
      association(:parent).reset if effect == :hide_reset
    when :reset then association(:parent).reset
    end
  end
end

db = ActiveRecord::Base.connection
raise unless db.select_value("PRAGMA foreign_keys") == 1
raise unless db.foreign_keys("children").any? { |fk| fk.to_table == "parents" }
raise if db.columns("children").find { |col| col.name == "parent_id" }.null
{ keep: true, reset: true, clear: false, hide: true, hide_reset: false }.each do |effect, expected|
  parent = Parent.create!
  child = Child.new(parent: parent, effect: effect)
  raise unless child.save && child.persisted?
  raise unless Child.find(child.id).parent_id == parent.id && Parent.unscoped.exists?(parent.id)
  cached = child.association(:parent).loaded?
  present = !child.parent.nil?
  raise unless present == expected
  puts "#{effect}: loaded=#{cached} present=#{present}"
end
