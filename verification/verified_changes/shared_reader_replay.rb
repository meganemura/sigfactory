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

ActiveRecord::Base.connection.create_table(:samples) do |t|
  t.text :body
  t.integer :amount
  t.bigint :total
  t.boolean :flag
  t.datetime :instant
end

Time.zone = "UTC"
counts = 0
classes = [false, true].map do |aware|
  model = Class.new(ActiveRecord::Base) do
    self.table_name = "samples"
    def direct = [body, amount, total, flag, instant]
    def explicit = [self.body, self.amount, self.total, self.flag, self.instant]
  end
  model.time_zone_aware_attributes = aware
  [nil, false, true].map do |flag|
    values = flag.nil? ? [nil] * 5 : [" ", -1, 2**40, flag, Time.utc(2026)]
    row = model.create!(%i[body amount total flag instant].zip(values).to_h).reload
    raise "scalar disagreement" unless row.direct == values && row.explicit == row.direct
    counts += values.size
    row.instant.class
  end
end
raise "expected mode difference" unless classes.map(&:last) == [Time, ActiveSupport::TimeWithZone]
puts "#{counts} projections agree. Changing awareness changes the non-null time class."
