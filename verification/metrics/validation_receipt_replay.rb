# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:effects) do |t|
  t.string :kind, null: false
end

class Effect < ActiveRecord::Base
  attr_accessor :allowed
  validates :allowed, inclusion: {in: [true]}
end

lines = ["import ReceiptFlow", "open Sigfactory.ReceiptClaim.Validation Sigfactory.SavePredicate"]
counts = Hash.new(0)
[false, true].repeated_permutation(5) do |bang, inside, data_first, first_ok, second_ok|
  Effect.delete_all
  order = data_first ? %w[data marker] : %w[marker data]
  caught = false
  begin
    Effect.transaction do
      begin
        order.zip([first_ok, second_ok]).each do |kind, ok|
          row = Effect.new(kind: kind, allowed: ok)
          bang ? row.save! : row.save
        end
      rescue ActiveRecord::RecordInvalid
        raise unless inside
        caught = true
      end
    end
  rescue ActiveRecord::RecordInvalid
    caught = true
  end
  raise "unexpected exception outcome" unless caught == (bang && !(first_ok && second_ok))
  written = Effect.exists?(kind: "data")
  recorded = Effect.exists?(kind: "marker")
  args = [bang, inside, data_first, first_ok, second_ok].join(" ")
  lines << "#guard observed #{args} == (#{written}, #{recorded})"
  Effect.transaction do
    next if Effect.exists?(kind: "marker")
    %w[data marker].each { |kind| Effect.create!(kind: kind, allowed: true) }
  end
  n = Effect.where(kind: "data").count
  counts[[bang, inside, n]] += 1
  lines << "#guard (recover Nat.succ id 0 #{written} #{recorded}).applications == #{n}"
end
SelectorReplay.verify(lines)
p counts
