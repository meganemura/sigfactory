# frozen_string_literal: true

# Asks the bundle's own Active Record for a record's state at each step
# that writes it: a record that is new, saved, updated, read, a dup,
# reloaded, changed to another class, rolled back, marked for destruction,
# readonly, deleted, destroyed, and built from YAML. It hands the contract
# the answers, one letter a question.

require_relative "../../../conformance"

Contracts::Conformance.run("record_states", database: :memory, plan: :required) do |check|
  check.table(:parcels_for_states) { |t| t.string :label }
  parcel = Class.new(ActiveRecord::Base) do
    self.table_name = "parcels_for_states"
    def self.name = "ParcelForStates"
  end
  other = Class.new(parcel) { def self.name = "OtherForStates" }
  questions = %i[new_record? destroyed? previously_new_record? readonly? marked_for_destruction? persisted? previously_persisted?]
  owners = questions.map { parcel.instance_method(_1).owner.name }
  check.holds("Active Record's own modules answer each question") do
    owners == %w[ActiveRecord::Persistence ActiveRecord::Persistence ActiveRecord::Persistence ActiveRecord::Core ActiveRecord::AutosaveAssociation ActiveRecord::Persistence
      ActiveRecord::Persistence]
  end
  ask = lambda do |record|
    questions.map { |question| record.public_send(question).then { _1.equal?(true) ? "t" : _1.equal?(false) ? "f" : "?" } }.join
  end

  steps = check.observing do
    fresh = parcel.new(label: "A")
    seen = { "new" => ask.(fresh) }
    fresh.save!
    seen["saved"] = ask.(fresh)
    fresh.update!(label: "B")
    seen["updated"] = ask.(fresh)
    seen["read"] = ask.(parcel.find(fresh.id))
    seen["dup"] = ask.(fresh.dup)
    seen["reloaded"] = ask.(fresh.reload)
    seen["becomes"] = ask.(fresh.becomes(other))
    undone = parcel.new(label: "C")
    parcel.transaction do
      undone.save!
      raise ActiveRecord::Rollback
    end
    seen["rolled back"] = ask.(undone)
    marked = parcel.find(fresh.id)
    marked.mark_for_destruction
    seen["marked"] = ask.(marked)
    kept = parcel.find(fresh.id)
    kept.readonly!
    seen["readonly"] = ask.(kept)
    seen["deleted"] = ask.(parcel.create!(label: "D").tap(&:delete))
    seen["destroyed"] = ask.(parcel.create!(label: "E").tap(&:destroy))
    coder = {}
    parcel.new(label: "F").encode_with(coder)
    seen["from yaml"] = ask.(parcel.allocate.init_with(coder))
    seen
  end
  check.saw(steps:)
end
