# frozen_string_literal: true

# Calls build_card, create_card, and create_card! of a has_one on tables of
# its own in memory: on a saved owner and on a new one, with an attribute
# that the target has, that only the owner has, that both have, and that
# neither has, and with a value that fails a validation. It hands the
# contract what each call gave.

require_relative "../../../conformance"

# The association finds its class by name.
module SigfactoryHasOneBuilders; end

Contracts::Conformance.run("has_one_builders", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_built_owners) do |t|
    t.string :nickname
    t.string :label
  end
  check.table(:sigfactory_built_cards) do |t|
    t.integer :owner_id
    t.string :street
    t.string :label
  end
  card = SigfactoryHasOneBuilders.const_set(:Card, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_built_cards"
    validates :street, exclusion: { in: ["nowhere"] }
  end)
  owner = SigfactoryHasOneBuilders.const_set(:Owner, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_built_owners"
    has_one :card, class_name: "SigfactoryHasOneBuilders::Card", foreign_key: :owner_id
  end)

  given = { "target" => { street: "Elm" }, "owner" => { nickname: "Ann" }, "both" => { label: "blue" }, "neither" => { colour: "blue" }, "invalid" => { street: "nowhere" } }
  results = check.observing do
    check.holds("only the owner has the nickname, and only the target the street") do
      [owner, card].map { |model| %w[nickname street label] & model.column_names } == [%w[nickname label], %w[street label]]
    end
    check.holds("the label goes to the target and leaves the owner's alone") do
      kept = owner.create!(label: "red")
      made = kept.create_card(label: "blue")
      [made.label, kept.label, made.owner_id] == ["blue", "red", kept.id]
    end
    check.holds("the reader gives the record that was built, and the one before it loses its key") do
      kept = owner.create!
      first = kept.create_card!(street: "Elm")
      built = kept.build_card(street: "Oak")
      kept.card.equal?(built) && first.reload.owner_id.nil?
    end
    { "build" => :build_card, "create" => :create_card, "create!" => :create_card! }.to_h do |method, name|
      rows = %w[saved new].product(given.to_a).to_h do |owned, (label, attributes)|
        value = begin
          made = (owned == "saved" ? owner.create! : owner.new).public_send(name, **attributes)
          next ["#{owned} #{label}", made.class.name] unless made.instance_of?(card)

          made.persisted? ? "saved" : "built"
        rescue ActiveModel::UnknownAttributeError => error
          error.record.instance_of?(card) ? "unknown" : "unknown on #{error.record.class}"
        rescue ActiveRecord::RecordInvalid
          "invalid"
        rescue ActiveRecord::RecordNotSaved
          "notSaved"
        end
        ["#{owned} #{label}", value]
      end
      [method, rows]
    end
  end
  check.saw(results:)
end
