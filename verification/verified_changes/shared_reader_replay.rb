# frozen_string_literal: true

require "active_record"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.string :title }

class Item < ActiveRecord::Base
  def direct = title

  def explicit
    return self.title
  end

  def before_change
    return false if title.blank?
    true
  end

  def after_change = title.present?
end

values = [nil, "", " ", "\u00a0", "x", " x "]
values.each do |value|
  item = Item.find(Item.create!(title: value).id)
  raise "loaded value mismatch" unless item.title == value && !item.changed?
  raise "direct mismatch" unless item.direct == value && item.explicit == value
  raise "return mismatch" unless item.before_change == item.after_change
end
item = Item.find(Item.create!(title: "text").id)
old = item.before_change
def item.title = nil
raise "override counterexample missing" if old == item.after_change
puts "#{values.size} loaded values agree. A changed reader breaks agreement."
