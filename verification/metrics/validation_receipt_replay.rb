# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:effects) do |t|
  t.string :kind, null: false
end

class Effect < ActiveRecord::Base
  EVENTS = []
  after_create_commit { EVENTS << kind if kind == "2" }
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

lines = ["import ReceiptFlow", "open Sigfactory.ReceiptClaim.Boundary Sigfactory.ReceiptClaim.Validation Sigfactory.SavePredicate"]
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
  [false, true].repeated_permutation(3) do |commit, separate, parent|
    boundary = "(opens #{parent} ⟨0, #{separate}, true⟩)"
    Effect.delete_all
    Effect.transaction(joinable: parent) do
      Effect.create!(kind: "outer", allowed: true)
      attempt(order, bang, inside, first_ok, second_ok, separate)
      w, r = read_pair
      views[[base, commit, parent, separate]] = [w, r, w || r, w && r]
      lines << "#guard visible #{boundary} #{args} == (#{w}, #{r})"
      counts[[:visible_split, parent]] += 1 if w != r
      raise ActiveRecord::Rollback unless commit
    end
    raise "outer mismatch" unless Effect.exists?(kind: "outer") == commit
    w, r = read_pair
    lines << "#guard durable #{commit} #{boundary} #{args} == (#{w}, #{r})"
    counts[[:durable_split, parent]] += 1 if w != r
    retry_count(lines, w, r, counts, :nested)
  end
end
changes = [true, false].to_h { |parent| [parent, Array.new(4, 0)] }
views.each do |(base, commit, parent, separate), view|
  next if separate
  other = views.fetch([base, commit, parent, true])
  view.each_index { |i| changes[parent][i] += 1 if view[i] != other[i] }
end
raise "unexpected caller changes" unless changes == {true => [2, 2, 4, 0], false => [0, 0, 0, 0]}
paired = {}
sites = (0..4).flat_map { |n| (0..3).to_a.combination(n).to_a }
lines << "def sites : List (List Nat) := #{sites}"
# Force each parent to materialize before entering its child.
[false, true].repeated_permutation(8) do |bits|
  Effect.delete_all
  fresh = [false, *bits.take(2)]
  joinable = bits[2, 3]
  rollback = bits.last(3)
  blocks = 3.times.map { |i| "⟨#{i}, #{fresh[i]}, #{joinable[i]}⟩" }
  samples = []
  visit = lambda do |i|
    Effect.transaction(requires_new: fresh[i], joinable: joinable[i]) do
      Effect.create!(kind: i.to_s, allowed: true)
      samples << Effect::EVENTS.any? if i == 2
      visit.call(i + 1) if i < 2
      raise ActiveRecord::Rollback if rollback[i]
    end
    samples << Effect::EVENTS.any?
  end
  Effect::EVENTS.clear
  visit.call(0)
  raise "duplicate event" if Effect::EVENTS.size > 1
  fired = Effect::EVENTS.any?
  kept = Effect.exists?(kind: "2")
  schema = %((labels "create" toString [#{blocks.join(",")}]))
  key = [fresh, joinable.take(2), rollback]
  if joinable.last
    prior_row, prior_event, prior_samples, prior_schema = paired.fetch(key)
    raise "row changed" unless prior_row == kept
    if prior_event && fired
      counts[:both] += 1
      counts[:timing_only] += 1 if prior_samples != samples
    end
    flags = sites.map { |indexes| prior_samples.values_at(*indexes) != samples.values_at(*indexes) }
    counts[:read_diffs] += flags.count(true)
    lines << "#guard sites.map (fun s => reads #{prior_samples} s != reads #{samples} s) == #{flags}"
    lines << "#guard sites.map (fun s => labeled #{prior_samples} #{samples} #{prior_schema} #{schema} " \
             "(some s) (some s)) == (#{flags} : List Bool).map some"
    counts[:first_changed] += 1 if prior_samples.first != samples.first
    counts[:callback_only] += 1 if prior_event != fired
  else
    paired[key] = [kept, fired, samples, schema]
  end
  counts[:leaf_kept] += 1 if kept
  counts[:fired] += 1 if fired
  counts[:fired_then_lost] += 1 if fired && !kept
  rb = "(fun i => (#{rollback} : List Bool)[i]?.getD false)"
  path = "[#{blocks.join(",")}]"
  lines << "#guard samples #{rb} false #{path} == #{samples}"
  lines << "#guard unwind #{rb} false #{path} == #{kept}"
  lines << "#guard event #{rb} false #{path} == .#{fired ? 'fired' : 'cancelled'}"
  lines << "#guard (early #{rb} false #{path} && !unwind #{rb} false #{path}) == #{fired && !kept}"
end
SelectorReplay.verify(lines)
p counts
