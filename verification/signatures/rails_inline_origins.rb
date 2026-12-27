# frozen_string_literal: true

# Keep the source of a reviewed result outside the shipped premises. Each
# entry identifies one whole contract that can be left out of a comparison.
require_relative "rails_inline"

module RailsInlineOrigins
  ORIGINS = {
    "activesupport/made_texts: String#pluralize" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "String#pluralize", member: "String#pluralize", part: "result"
    }.freeze,
    "activesupport/made_texts: String#remove!" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "String#remove!", member: "String#remove!", part: "result"
    }.freeze,
    "actionpack/request_and_response: ActionDispatch::Request#xml_http_request?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActionDispatch::Request#xml_http_request?", member: "ActionDispatch::Request#xml_http_request?", part: "result"
    }.freeze,
    "actionpack/request_and_response: ActionDispatch::Request#xhr?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActionDispatch::Request#xml_http_request?", member: "ActionDispatch::Request#xhr?", part: "result"
    }.freeze,
    "actionpack/strong_parameters: ActionController::Parameters#permit!" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActionController::Parameters#permit!", member: "ActionController::Parameters#permit!", part: "result"
    }.freeze,
    "activerecord/record_finders: %{model}::ActiveRecord_Relation#third" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActiveRecord::FinderMethods#third", member: "%{model}::ActiveRecord_Relation#third", part: "result"
    }.freeze,
    "activerecord/record_finders: %{model}::ActiveRecord_Relation#fourth" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActiveRecord::FinderMethods#fourth", member: "%{model}::ActiveRecord_Relation#fourth", part: "result"
    }.freeze,
    "activerecord/record_finders: %{model}::ActiveRecord_AssociationRelation#third" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActiveRecord::FinderMethods#third", member: "%{model}::ActiveRecord_AssociationRelation#third", part: "result"
    }.freeze,
    "activerecord/record_finders: %{model}::ActiveRecord_AssociationRelation#fourth" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActiveRecord::FinderMethods#fourth", member: "%{model}::ActiveRecord_AssociationRelation#fourth", part: "result"
    }.freeze,
    "activerecord/record_persistence: %{model}#delete" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActiveRecord::Persistence#delete", member: "%{model}#delete", part: "result"
    }.freeze,
    "activesupport/made_texts: String#humanize" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "String#humanize", member: "String#humanize", part: "result"
    }.freeze
  }.freeze

  def self.selected(contracts)
    by_name = contracts.group_by(&:name)
    ORIGINS.map do |name, origin|
      matches = by_name.fetch(name)
      raise ArgumentError, "Expected one contract for #{name}" unless matches.one?

      contract = matches.first
      unless contract.typed.map(&:method_name) == [origin.fetch(:member)]
        raise ArgumentError, "Review the members of #{name} before excluding it"
      end
      contract
    end
  end

  def self.without(contracts)
    selected(contracts)
    contracts.reject { ORIGINS.key?(_1.name) }
  end

  def self.report(contracts)
    selected(contracts).map do |contract|
      origin = ORIGINS.fetch(contract.name)
      origin.merge(contract: contract.name, shipped: contract.typed.first.type)
    end
  end

  def self.locate(rows, snapshot)
    index = snapshot.inventory.group_by { _1[:key] }
    rows.map do |row|
      next row unless row.fetch(:commit) == snapshot.sha

      matches = index.fetch(row.fetch(:source))
      entry = matches.first
      unless matches.one? && entry[:visibility] == :public && entry.fetch(:invalid).empty?
        raise ArgumentError, "Review the Rails source for #{row.fetch(:source)}"
      end
      row.merge(entry.slice(:path, :line, :types))
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby rails_inline_origins.rb [RAILS_REPO]" if ARGV.size > 1
  require_relative "../../lib/sigfactory"
  rows = RailsInlineOrigins.report(Sigfactory::Contracts.shipped)
  if ARGV.first
    rows.map { _1.fetch(:commit) }.uniq.each do |sha|
      snapshot = RailsInline::Snapshot.new(ARGV.first, sha)
      raise "Wrong Rails commit" unless snapshot.sha == sha

      rows = RailsInlineOrigins.locate(rows, snapshot)
    end
  end
  puts JSON.pretty_generate(rows)
end
