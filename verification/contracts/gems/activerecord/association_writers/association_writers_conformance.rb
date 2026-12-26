# frozen_string_literal: true

# Hands values of several classes to the writer of a belongs_to, by the
# writer itself and by each call that assigns a hash of attributes, on the
# bundle's own Active Record and on tables of its own in memory, and says
# which calls came back. It runs in the bundle that the conformances
# share, whose application gives Active Record.

require "delegate"
require_relative "../../../conformance"

# The associations find their classes by name.
module SigfactoryAssociationWriters; end

Contracts::Conformance.run("association_writers", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_association_writers_keepers) { |t| t.string :name }
  check.table(:sigfactory_association_writers_parcels) do |t|
    t.integer :keeper_id
    t.string :label
  end
  scope = "SigfactoryAssociationWriters"
  keeper = SigfactoryAssociationWriters.const_set(:Keeper, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_association_writers_keepers"
  end)
  below = SigfactoryAssociationWriters.const_set(:HeadKeeper, Class.new(keeper))
  parcel = SigfactoryAssociationWriters.const_set(:Parcel, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_association_writers_parcels"
    belongs_to :keeper, class_name: "#{scope}::Keeper", optional: true
  end)

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  check.holds("raise_on_type_mismatch! is the one of the locked file") do
    ActiveRecord::Associations::Association.instance_method(:raise_on_type_mismatch!).source_location&.first == File.join(root, "lib/active_record/associations/association.rb")
  end

  seen = check.observing do
    target = keeper.create!(name: "a")
    values = {
      "target" => target, "below" => below.create!(name: "b"), "empty" => nil,
      "other" => parcel.create!(label: "c"), "yes" => true, "key" => target.id, "hash" => { "name" => "a" },
      "wrapped" => SimpleDelegator.new(target)
    }
    calls = {
      "writer" => ->(value) { parcel.new.keeper = value },
      "new" => ->(value) { parcel.new(label: "d", keeper: value) },
      "create" => ->(value) { parcel.create(label: "d", keeper: value) },
      "create!" => ->(value) { parcel.create!(label: "d", keeper: value) },
      "assign_attributes" => ->(value) { parcel.new.assign_attributes(label: "d", keeper: value) },
      "update" => ->(value) { parcel.create!(label: "d").update(keeper: value) },
      "update!" => ->(value) { parcel.create!(label: "d").update!(keeper: value) }
    }
    calls.flat_map do |call, run|
      values.map do |name, value|
        run.call(value)
        ["#{call} #{name}", true]
      rescue ActiveRecord::AssociationTypeMismatch
        ["#{call} #{name}", false]
      end
    end.to_h
  end
  check.holds("each call raises for a value of another class, and for no object of the class and not for nil") do
    seen.all? { |name, back| back == %w[target below empty].include?(name.split.last) }
  end
  check.saw(**seen)
end
