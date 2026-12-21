# frozen_string_literal: true

require "active_record"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:notes) do |t|
  t.text :body
  t.text :title, null: false
end
class Note < ActiveRecord::Base
  def original = body.to_s
  def removed = body
  def fallback = body || ""
end

[nil, "", " ", "雪"].each do |value|
  row = Note.create!(body: value, title: value || "").reload
  raise unless row.original == row.fallback && row.title.to_s == row.title
  raise unless (row.original.nil? != row.removed.nil?) == value.nil?
  raise unless row.original.blank? == row.removed.blank?
  raise unless (row.original == row.removed) == !value.nil?
end
raise unless Note.new.title.nil?
raise unless false.to_s != (false || "")
puts "Four loaded rows agree. Unsaved state and false require separate contracts."
