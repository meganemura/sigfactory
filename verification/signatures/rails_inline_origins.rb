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

  # Search all definitions, including files where the last annotation
  # disappeared. An unchanged comment and an unchanged body are separate facts.
  def self.compare(rows, source, target)
    before = RailsInline::Snapshot.index(source.rows)
    after = RailsInline::Snapshot.index(target.rows)
    rows.map do |row|
      next row unless row.fetch(:commit) == source.sha

      id = [row.fetch(:path), row.fetch(:source)]
      definitions = before.fetch(id)
      entry = definitions.first
      matches = after.fetch(id, [])
      body = definitions.one? ? RailsInline::Snapshot.compare(entry, after) : :ambiguous
      result = {commit: target.sha, body:, annotation: annotation(row.fetch(:types), matches)}
      result.merge!(matches.first.slice(:line, :types)) if matches.one?
      if body == :same
        result[:local_calls] = RailsInline.local_calls(entry, before, after)
        result[:local_constants] = RailsInline.local_constants(entry, source.constants, target.constants)
      end
      row.merge(comparison: result)
    end
  end

  def self.annotation(types, matches)
    return :absent if matches.empty?
    return :ambiguous unless matches.one?

    other = matches.first
    return :unannotated if other.fetch(:types).empty?
    return :invalid unless other.fetch(:invalid).empty?

    other[:types] == types ? :same : :changed
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby rails_inline_origins.rb [RAILS_REPO [TARGET]]" if ARGV.size > 2
  require_relative "../../lib/sigfactory"
  rows = RailsInlineOrigins.report(Sigfactory::Contracts.shipped)
  repo, ref = ARGV
  if repo
    sources = rows.map { _1.fetch(:commit) }.uniq.map do |sha|
      snapshot = RailsInline::Snapshot.new(repo, sha, local_calls: !!ref, local_constants: !!ref)
      raise "Wrong Rails commit" unless snapshot.sha == sha

      rows = RailsInlineOrigins.locate(rows, snapshot)
      snapshot
    end
    if ref
      paths = rows.map { _1.fetch(:path) }.to_set
      target = RailsInline::Snapshot.new(repo, ref, paths:, local_constants: true)
      sources.each { |source| rows = RailsInlineOrigins.compare(rows, source, target) }
    end
  end
  puts JSON.pretty_generate(rows)
end
