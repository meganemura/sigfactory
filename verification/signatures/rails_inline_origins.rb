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
    "activesupport/date_markers: Date#acts_like_date?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "Date#acts_like_date?", member: "Date#acts_like_date?", part: "result"
    }.freeze,
    "activesupport/date_markers: DateTime#acts_like_date?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "DateTime#acts_like_date?", member: "DateTime#acts_like_date?", part: "result"
    }.freeze,
    "activesupport/date_markers: DateTime#acts_like_time?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "DateTime#acts_like_time?", member: "DateTime#acts_like_time?", part: "result"
    }.freeze,
    "activesupport/date_markers: Time#acts_like_time?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "Time#acts_like_time?", member: "Time#acts_like_time?", part: "result"
    }.freeze,
    "activesupport/date_markers: ActiveSupport::TimeWithZone#acts_like_time?" => {
      commit: "ae2b7b9d31db2833648537b149ad41aeefc6089d",
      source: "ActiveSupport::TimeWithZone#acts_like_time?", member: "ActiveSupport::TimeWithZone#acts_like_time?", part: "result"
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
