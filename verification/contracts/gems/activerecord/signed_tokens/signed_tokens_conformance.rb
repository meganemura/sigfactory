# frozen_string_literal: true

# Signs records on the bundle's own Active Record, on a table of its own
# in memory, with verifiers of its own secret: a signed id with no
# option, with a purpose, and with a time, and a token with a payload and
# without one. It hands the contract the class each call gave, and reads
# each text back to the record. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("signed_tokens", application: false, plan: :required) do |check|
  require "active_record"

  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define { create_table(:sigfactory_signed_rows) { |t| t.string :label } }
  ActiveRecord::Base.generated_token_verifier = ActiveSupport::MessageVerifier.new("sigfactory", digest: "SHA256", serializer: JSON)
  ActiveRecord::Base.signed_id_verifier = ActiveSupport::MessageVerifier.new("sigfactory", digest: "SHA256", serializer: JSON, url_safe: true)
  # Rails 8.0 and older keep a verifier for each class and make it from the secret.
  ActiveRecord::Base.signed_id_verifier_secret = "sigfactory" unless ActiveRecord.respond_to?(:message_verifiers)
  row = Class.new(ActiveRecord::Base) do
    def self.name = "SigfactorySignedRow"
    self.table_name = "sigfactory_signed_rows"
    generates_token_for :visit
    generates_token_for(:label, expires_in: 60) { label }
  end

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  { signed_id: "signed_id", generate_token_for: "token_for" }.each do |name, file|
    check.holds("a record answers #{name} with the def of the locked file") do
      row.instance_method(name).source_location&.first == File.join(root, "lib/active_record/#{file}.rb")
    end
  end

  check.observing do
    held = row.create!(label: "a")
    texts = { "signed_id" => held.signed_id, "signed_id_with_purpose" => held.signed_id(purpose: :share), "signed_id_that_ends" => held.signed_id(expires_in: 60),
              "generate_token_for" => held.generate_token_for(:visit), "generate_token_for_with_payload" => held.generate_token_for(:label) }
    check.saw(classes: texts.transform_values { _1.class.name })
    check.holds("each text finds its record") do
      row.find_signed(texts.fetch("signed_id")) == held && row.find_signed(texts.fetch("signed_id_with_purpose"), purpose: :share) == held &&
        row.find_by_token_for(:visit, texts.fetch("generate_token_for")) == held && row.find_by_token_for(:label, texts.fetch("generate_token_for_with_payload")) == held
    end
    check.holds("find_by_token_for gives nil for a text no verifier made") { row.find_by_token_for(:visit, "none").nil? }
    check.holds("find_by_token_for gives nil for a token that holds a list of ids, or raises") do
      definition = row.token_definitions.fetch(:visit)
      token = row.generated_token_verifier.generate([[held.id]], purpose: definition.full_purpose)
      row.find_by_token_for(:visit, token).nil?
    end
    check.holds("a relation answers find_by_token_for as the class does") { row.where(label: "a").find_by_token_for(:visit, texts.fetch("generate_token_for")) == held }
    check.holds("a relation without the row gives nil") { row.where(label: "b").find_by_token_for(:visit, texts.fetch("generate_token_for")).nil? }
  end
end
