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

def attempt(order, bang, inside, first_ok, second_ok, separate)
  caught = false
  begin
    Effect.transaction(requires_new: separate) do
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
end

def read_pair
  %w[data marker].map { |kind| Effect.exists?(kind: kind) }
end

def retry_count(lines, written, recorded, counts, scope)
  Effect.transaction do
    next if Effect.exists?(kind: "marker")
    %w[data marker].each { |kind| Effect.create!(kind: kind, allowed: true) }
  end
  n = Effect.where(kind: "data").count
  counts[[scope, n]] += 1
  lines << "#guard (recover Nat.succ id 0 #{written} #{recorded}).applications == #{n}"
end

lines = ["import ReceiptFlow", "open Sigfactory.ReceiptClaim.Validation Sigfactory.SavePredicate"]
counts = Hash.new(0)
views = {}
[false, true].repeated_permutation(5) do |bang, inside, data_first, first_ok, second_ok|
  Effect.delete_all
  order = data_first ? %w[data marker] : %w[marker data]
  base = [bang, inside, data_first, first_ok, second_ok]
  args = base.join(" ")
  attempt(order, bang, inside, first_ok, second_ok, false)
  written, recorded = read_pair
  lines << "#guard observed #{args} == (#{written}, #{recorded})"
  retry_count(lines, written, recorded, counts, :top)
  counts[:top_split] += 1 if written != recorded
  [false, true].repeated_permutation(2) do |commit, separate|
    Effect.delete_all
    Effect.transaction do
      Effect.create!(kind: "outer", allowed: true)
      attempt(order, bang, inside, first_ok, second_ok, separate)
      w, r = read_pair
      views[[base, commit, separate]] = [w, r, w || r, w && r]
      lines << "#guard visible #{separate} #{args} == (#{w}, #{r})"
      counts[:visible_split] += 1 if w != r
      raise ActiveRecord::Rollback unless commit
    end
    raise "outer mismatch" unless Effect.exists?(kind: "outer") == commit
    w, r = read_pair
    lines << "#guard durable #{commit} #{separate} #{args} == (#{w}, #{r})"
    counts[:durable_split] += 1 if w != r
    retry_count(lines, w, r, counts, :nested)
  end
end
changes = Array.new(4, 0)
views.each do |(base, commit, separate), view|
  next if separate
  other = views.fetch([base, commit, true])
  view.each_index { |i| changes[i] += 1 if view[i] != other[i] }
end
raise "unexpected caller changes" unless changes == [2, 2, 4, 0]
SelectorReplay.verify(lines)
p counts
