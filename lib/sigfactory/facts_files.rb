# frozen_string_literal: true
# rbs_inline: enabled

require "json"

module Sigfactory
  # How the facts lie on disk: facts.json holds what the app itself gives,
  # and facts/<gem>.json, beside it, what one gem gives. Most of the facts
  # are about gems, so a reader of facts.json reads about the app, and an
  # update of a gem changes the file of that gem. Pure: JSON values and
  # texts in and out. It knows neither the disk nor what a fact means but
  # for the sections a gem fills.
  module FactsFiles
    # The sections whose rows come from a gem, with the key that names it.
    # A row that names none, such as a method Ruby itself defines, stays
    # with the app.
    SECTIONS = { "outside" => "library", "typed_methods" => "gem", "bodies" => "gem", "patches" => "library" }.freeze #: Hash[String, String]

    # The key of facts.json that lists the gems with a file, so that a
    # checkout that lacks one is refused, never read as a gem that gives
    # nothing.
    GEMS = "gems" #: String

    # A gem's name is part of a path here, so one RubyGems would refuse
    # keeps its rows with the app.
    NAME = /\A[A-Za-z0-9][A-Za-z0-9._-]*\z/ #: Regexp

    # A value whose JSON is longer than this takes a line per member. One
    # row a line would be simpler, and would put a class of Active Record
    # on a line of 50,000 characters, where no diff shows what changed.
    WIDTH = 160 #: Integer

    # The folder of the gems' files that belong to a facts file.
    # @rbs path: String
    #: (String) -> String
    def self.folder(path) = path.delete_suffix(".json")

    # The app's part of the facts, and each gem's part by the gem's name.
    # A gem's version is written once, at the head of its part, so an
    # update that leaves a method as it was leaves its row as it was.
    # @rbs document: Hash[String, untyped]
    #: (Hash[String, untyped]) -> [Hash[String, untyped], Hash[String, Hash[String, untyped]]]
    def self.split(document)
      app = document.dup
      gems = {} #: Hash[String, Hash[String, untyped]]
      SECTIONS.each do |section, key|
        rows = document[section] or next
        app[section] = rows.reject do |row|
          gem = row[key]
          next false unless gem.is_a?(String) && gem.match?(NAME)

          part = gems[gem] ||= { "gem" => gem, "version" => nil }
          part["version"] ||= row["version"]
          (part[section] ||= []) << row
        end
      end
      gems.each_value do |part|
        SECTIONS.each do |section, key|
          part[section] = part[section].map { |row| row.reject { |name, value| name == key || (name == "version" && value == part["version"]) } } if part[section]
        end
      end
      app[GEMS] = gems.keys.sort
      [app, gems.sort.to_h]
    end

    # The facts the parts were made from, with the rows of each section in
    # the order of what they are about, whatever gem gives them: the order
    # does not depend on how the rows lie in files.
    # @rbs app: Hash[String, untyped]
    # @rbs gems: Array[Hash[String, untyped]]
    #: (Hash[String, untyped], ?Array[Hash[String, untyped]]) -> Hash[String, untyped]
    def self.join(app, gems = [])
      document = app.except(GEMS)
      SECTIONS.each do |section, key|
        rows = document[section]
        # Rows of another shape are the reader's to refuse, with the place.
        next unless rows.is_a?(Array) && rows.all?(Hash)

        added = gems.flat_map do |part|
          (part[section] || []).map do |row|
            versioned = section == "bodies" ? { "version" => part["version"] } : {} #: Hash[String, untyped]
            { key => part["gem"] }.merge(versioned, row)
          end
        end
        document[section] = [*rows, *added].sort_by.with_index { |row, index| [*identity(section, row), index] }
      end
      document
    end

    # What a row of a section is about.
    # @rbs section: String
    # @rbs row: Hash[String, untyped]
    #: (String, Hash[String, untyped]) -> Array[String]
    def self.identity(section, row)
      case section
      when "outside" then [(row["namespace"].is_a?(Hash) ? row["namespace"]["name"] : nil).to_s]
      when "typed_methods" then [row["owner"].to_s, row["name"].to_s]
      when "bodies" then [row["gem"].to_s, row["path"].to_s, row["key"].to_s]
      else [row["name"].to_s]
      end
    end

    # The text of a facts file.
    # @rbs value: untyped
    #: (untyped) -> String
    def self.text(value) = "#{lines(value, "")}\n"

    # @rbs value: untyped
    # @rbs indent: String
    #: (untyped, String) -> String
    def self.lines(value, indent)
      short = JSON.generate(value)
      return short if short.size <= WIDTH && !indent.empty?

      deeper = "#{indent} "
      case value
      when Hash
        return short if value.empty?

        "{\n#{value.map { |key, member| "#{deeper}#{JSON.generate(key.to_s)}: #{lines(member, deeper)}" }.join(",\n")}\n#{indent}}"
      when Array
        return short if value.empty?

        "[\n#{value.map { |member| "#{deeper}#{lines(member, deeper)}" }.join(",\n")}\n#{indent}]"
      else short
      end
    end
  end
end
